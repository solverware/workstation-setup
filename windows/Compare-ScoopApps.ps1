<#
.SYNOPSIS
    Diffs scoop-apps.json (declared) against what Scoop actually has installed
    (reality), the same way Find-PathIssues.ps1 / Build-CleanPath.ps1 diff the
    PATH policy against the live PATH.

.DESCRIPTION
    Reads app folders directly off disk (scoop\apps\*, scoop\buckets\*) rather
    than parsing 'scoop list' output, so it doesn't depend on Scoop's table
    formatting or even having scoop.exe on PATH at the moment you run this.

    Reports, per app:
      - OK              declared installed:true, and it's actually there
      - MISSING         declared installed:true, but not actually installed
      - PENDING         declared installed:false (a to-do, not a problem)
      - UNTRACKED       actually installed, but not in scoop-apps.json at all

    Also checks that every bucket referenced by a declared app is actually
    added.

.PARAMETER PolicyPath
    Path to scoop-apps.json. Defaults to the file next to this script.

.PARAMETER UpdateJson
    Rewrite the "installed" flag for apps already declared in the JSON so it
    matches reality. Does NOT add untracked apps automatically - those are a
    judgment call (add them with a bucket/notes, or leave them unmanaged) so
    they're only reported, never auto-merged.

.EXAMPLE
    .\Compare-ScoopApps.ps1
        Report only, no changes.

.EXAMPLE
    .\Compare-ScoopApps.ps1 -UpdateJson
        Report, then fix up "installed" flags for apps already in the policy.
#>

[CmdletBinding()]
param(
    [string]$PolicyPath = (Join-Path $PSScriptRoot "scoop-apps.json"),
    [switch]$UpdateJson
)

if (-not (Test-Path -LiteralPath $PolicyPath)) {
    throw "Policy file not found: $PolicyPath"
}

$policy = Get-Content -LiteralPath $PolicyPath -Raw | ConvertFrom-Json

$scoopRoot = if ($env:SCOOP) { $env:SCOOP } else { Join-Path $env:USERPROFILE "scoop" }
$appsDir    = Join-Path $scoopRoot "apps"
$bucketsDir = Join-Path $scoopRoot "buckets"

if (-not (Test-Path -LiteralPath $appsDir)) {
    throw "Scoop apps folder not found at '$appsDir'. Is Scoop installed, or is `$env:SCOOP` set to a nonstandard location?"
}

# ---- gather reality ----

$actualApps = Get-ChildItem -LiteralPath $appsDir -Directory |
    Where-Object { $_.Name -ne 'scoop' } |
    ForEach-Object { $_.Name }
$actualSet = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
$actualApps | ForEach-Object { [void]$actualSet.Add($_) }

$actualBuckets = if (Test-Path -LiteralPath $bucketsDir) {
    Get-ChildItem -LiteralPath $bucketsDir -Directory | ForEach-Object { $_.Name }
} else { @() }
$actualBucketSet = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
$actualBuckets | ForEach-Object { [void]$actualBucketSet.Add($_) }

# ---- diff declared apps against reality ----

$declaredSet = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
$changed = $false

Write-Host "=== Declared apps (scoop-apps.json) ===" -ForegroundColor Cyan
foreach ($app in $policy.apps) {
    [void]$declaredSet.Add($app.name)
    $isActuallyInstalled = $actualSet.Contains($app.name)

    if ($app.installed -and $isActuallyInstalled) {
        Write-Host "  OK        $($app.name) ($($app.bucket))" -ForegroundColor Green
    }
    elseif ($app.installed -and -not $isActuallyInstalled) {
        Write-Host "  MISSING   $($app.name) ($($app.bucket)) - declared installed, but not found. Run: scoop install $($app.name)" -ForegroundColor Red
        if ($UpdateJson) { $app.installed = $false; $changed = $true }
    }
    elseif (-not $app.installed -and $isActuallyInstalled) {
        Write-Host "  NOW HERE  $($app.name) ($($app.bucket)) - declared not-installed, but it IS installed. JSON is stale." -ForegroundColor Yellow
        if ($UpdateJson) { $app.installed = $true; $changed = $true }
    }
    else {
        Write-Host "  PENDING   $($app.name) ($($app.bucket)) - not installed yet. Run: scoop install $($app.name)" -ForegroundColor DarkYellow
    }

    if (-not $actualBucketSet.Contains($app.bucket)) {
        Write-Host "            ! bucket '$($app.bucket)' isn't added. Run: scoop bucket add $($app.bucket)" -ForegroundColor Red
    }
}

# ---- untracked: actually installed, not declared anywhere ----

$untracked = $actualApps | Where-Object { -not $declaredSet.Contains($_) }

Write-Host "`n=== Untracked (installed via Scoop, not in scoop-apps.json) ===" -ForegroundColor Cyan
if ($untracked) {
    $untracked | Sort-Object | ForEach-Object { Write-Host "  ? $_" -ForegroundColor Yellow }
    Write-Host "`n  Add these to scoop-apps.json if they're intentional, or leave them out if you don't want them policy-tracked." -ForegroundColor Yellow
} else {
    Write-Host "  (none)"
}

# ---- buckets declared but never added ----

Write-Host "`n=== Declared buckets not yet added ===" -ForegroundColor Cyan
$missingBuckets = $policy.buckets | Where-Object { -not $actualBucketSet.Contains($_) }
if ($missingBuckets) {
    $missingBuckets | ForEach-Object { Write-Host "  ? $_  ->  scoop bucket add $_" -ForegroundColor Red }
} else {
    Write-Host "  (none)"
}

# ---- write back ----

if ($UpdateJson -and $changed) {
    $policy | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $PolicyPath
    Write-Host "`nscoop-apps.json updated to match reality (declared apps only - untracked apps above were NOT auto-added)." -ForegroundColor Green
}
elseif ($UpdateJson) {
    Write-Host "`nNo changes needed - declared 'installed' flags already match reality." -ForegroundColor Green
}
