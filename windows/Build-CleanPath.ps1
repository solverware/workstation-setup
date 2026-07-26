<#
.SYNOPSIS
    Builds clean System/User PATH strings from path-policy.json, reports issues,
    and (optionally) applies them.

.DESCRIPTION
    Reproducible PATH management:
      1. Reads path-policy.json (source of truth).
      2. Expands env vars, drops disabled entries, de-dupes case-insensitively.
      3. Flags policy entries whose directory doesn't exist.
      4. Diffs the built PATH against what's live now, so you see:
           - entries in policy but not live yet (will be added)
           - entries live now but not in policy (orphans - review and either
             add to policy or clean up manually)
      5. With -Apply: backs up current System/User PATH to a timestamped file,
         then writes the new values.

.PARAMETER PolicyPath
    Path to path-policy.json. Defaults to the file next to this script.

.PARAMETER Apply
    Actually write the new PATH values. Without this switch, the script only
    reports (dry run) - safe to run any time.

.PARAMETER BackupDir
    Where backups get written when -Apply is used. Defaults to .\path-backups
    next to this script.

.EXAMPLE
    .\Build-CleanPath.ps1
        Dry run: show what the clean PATH would look like and what would change.

.EXAMPLE
    .\Build-CleanPath.ps1 -Apply
        Back up current PATH, then apply the policy-built PATH.
        (System scope requires an elevated/admin PowerShell session.)
#>

[CmdletBinding()]
param(
    [string]$PolicyPath = (Join-Path $PSScriptRoot "path-policy.json"),
    [switch]$Apply,
    [string]$BackupDir = (Join-Path $PSScriptRoot "path-backups")
)

function Expand-EnvString {
    param([string]$Value)
    if ([string]::IsNullOrWhiteSpace($Value)) { return $Value }
    [Environment]::ExpandEnvironmentVariables($Value)
}

function Normalize-PathEntry {
    param([string]$Value)
    $v = $Value.TrimEnd('\')
    if ($v.Length -eq 2 -and $v[1] -eq ':') { $v += '\' }  # keep "C:\" for drive roots
    return $v
}

function Set-SessionEnvVars {
    param($PolicyEnvVars)
    if ($PolicyEnvVars.system) {
        foreach ($prop in $PolicyEnvVars.system.PSObject.Properties) {
            if ($prop.Name.StartsWith('_comment')) { continue }
            [Environment]::SetEnvironmentVariable($prop.Name, $prop.Value, 'Process')
        }
    }
    if ($PolicyEnvVars.user) {
        foreach ($prop in $PolicyEnvVars.user.PSObject.Properties) {
            if ($prop.Name.StartsWith('_comment')) { continue }
            [Environment]::SetEnvironmentVariable($prop.Name, $prop.Value, 'Process')
        }
    }
}

function Build-ScopePath {
    param(
        [Parameter(Mandatory)] [array]$Entries,
        [Parameter(Mandatory)] [string]$ScopeLabel
    )

    $built = New-Object System.Collections.Generic.List[string]
    $seen  = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
    $missing = @()

    foreach ($e in $Entries) {
        if (-not $e.enabled) { continue }
        if ([string]::IsNullOrWhiteSpace($e.path)) { continue }

        $expanded  = Expand-EnvString $e.path
        $normalized = Normalize-PathEntry $expanded

        if (-not $seen.Add($normalized)) {
            Write-Warning "[$ScopeLabel] Duplicate skipped: '$($e.name)' -> $normalized"
            continue
        }

        if (-not (Test-Path -LiteralPath $normalized -PathType Container)) {
            $missing += [PSCustomObject]@{ Name = $e.name; Path = $normalized }
        }

        $built.Add($normalized)
    }

    [PSCustomObject]@{
        PathString = ($built -join ';')
        Entries    = $built
        Missing    = $missing
    }
}

function Get-LiveEntries {
    param([string]$Scope)  # 'User' or 'Machine'
    $raw = [Environment]::GetEnvironmentVariable('Path', $Scope)
    if ([string]::IsNullOrWhiteSpace($raw)) { return @() }
    $raw -split ';' | Where-Object { $_ -ne '' } | ForEach-Object { Normalize-PathEntry $_ }
}

function Show-Diff {
    param([string]$ScopeLabel, [string[]]$Built, [string[]]$Live)

    $builtSet = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
    $Built | ForEach-Object { [void]$builtSet.Add($_) }
    $liveSet = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
    $Live | ForEach-Object { [void]$liveSet.Add($_) }

    $toAdd   = $Built | Where-Object { -not $liveSet.Contains($_) }
    $orphans = $Live  | Where-Object { -not $builtSet.Contains($_) }

    Write-Host "`n--- $ScopeLabel : will be ADDED (in policy, not live) ---" -ForegroundColor Green
    if ($toAdd) { $toAdd | ForEach-Object { Write-Host "  + $_" -ForegroundColor Green } }
    else { Write-Host "  (none)" }

    Write-Host "--- $ScopeLabel : ORPHANS (live now, not in policy - review) ---" -ForegroundColor Yellow
    if ($orphans) { $orphans | ForEach-Object { Write-Host "  ? $_" -ForegroundColor Yellow } }
    else { Write-Host "  (none)" }
}

# ---- main ----

if (-not (Test-Path -LiteralPath $PolicyPath)) {
    throw "Policy file not found: $PolicyPath"
}

$policy = Get-Content -LiteralPath $PolicyPath -Raw | ConvertFrom-Json

Set-SessionEnvVars -PolicyEnvVars $policy.envVars

$sysResult  = Build-ScopePath -Entries $policy.systemPath.entries -ScopeLabel 'System'
$userResult = Build-ScopePath -Entries $policy.userPath.entries   -ScopeLabel 'User'

Write-Host "`n=== SYSTEM PATH (built from policy) ===" -ForegroundColor Cyan
$sysResult.Entries | ForEach-Object { Write-Host "  $_" }
if ($sysResult.Missing) {
    Write-Host "`n  ! Missing directories (won't block anything, but check these):" -ForegroundColor Red
    $sysResult.Missing | ForEach-Object { Write-Host "    - $($_.Name): $($_.Path)" -ForegroundColor Red }
}

Write-Host "`n=== USER PATH (built from policy) ===" -ForegroundColor Cyan
$userResult.Entries | ForEach-Object { Write-Host "  $_" }
if ($userResult.Missing) {
    Write-Host "`n  ! Missing directories (won't block anything, but check these):" -ForegroundColor Red
    $userResult.Missing | ForEach-Object { Write-Host "    - $($_.Name): $($_.Path)" -ForegroundColor Red }
}

$liveSystem = Get-LiveEntries -Scope 'Machine'
$liveUser   = Get-LiveEntries -Scope 'User'

Show-Diff -ScopeLabel 'SYSTEM' -Built $sysResult.Entries -Live $liveSystem
Show-Diff -ScopeLabel 'USER'   -Built $userResult.Entries -Live $liveUser

if (-not $Apply) {
    Write-Host "`nDry run only. Re-run with -Apply to write these values (backups are made automatically)." -ForegroundColor Magenta
    return
}

# ---- apply ----

if (-not (Test-Path -LiteralPath $BackupDir)) {
    New-Item -ItemType Directory -Path $BackupDir | Out-Null
}
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'

[Environment]::GetEnvironmentVariable('Path', 'User')    | Set-Content -LiteralPath (Join-Path $BackupDir "user-path-$stamp.txt")
[Environment]::GetEnvironmentVariable('Path', 'Machine')  | Set-Content -LiteralPath (Join-Path $BackupDir "system-path-$stamp.txt")
Write-Host "`nBacked up current PATH values to $BackupDir" -ForegroundColor Cyan

[Environment]::SetEnvironmentVariable('Path', $userResult.PathString, 'User')
Write-Host "User PATH updated." -ForegroundColor Green

try {
    [Environment]::SetEnvironmentVariable('Path', $sysResult.PathString, 'Machine')
    Write-Host "System PATH updated." -ForegroundColor Green
} catch {
    Write-Warning "Could not update System PATH - re-run this script from an elevated (Run as Administrator) PowerShell. User PATH was still updated."
}

Write-Host "`nOpen a new terminal for changes to take effect." -ForegroundColor Cyan
