<#
.SYNOPSIS
    Diagnostic pass over the CURRENT live System/User PATH - no policy file needed.

.DESCRIPTION
    Run this first, before you build path-policy.json, to see what you're
    actually dealing with: duplicates, empty/blank entries, and directories
    that no longer exist. Read-only - makes no changes.

.EXAMPLE
    .\Find-PathIssues.ps1
#>

[CmdletBinding()]
param()

function Analyze-Scope {
    param([string]$Scope)  # 'User' or 'Machine'

    $raw = [Environment]::GetEnvironmentVariable('Path', $Scope)
    Write-Host "`n=== $Scope PATH ===" -ForegroundColor Cyan

    if ([string]::IsNullOrWhiteSpace($raw)) {
        Write-Host "  (empty)"
        return
    }

    $rawEntries = $raw -split ';'
    $seen = @{}
    $dupes = @()
    $blank = 0
    $missing = @()

    foreach ($entry in $rawEntries) {
        if ([string]::IsNullOrWhiteSpace($entry)) { $blank++; continue }

        $expanded = [Environment]::ExpandEnvironmentVariables($entry)
        $norm = $expanded.TrimEnd('\')
        if ($norm.Length -eq 2 -and $norm[1] -eq ':') { $norm += '\' }
        $key = $norm.ToLowerInvariant()

        if ($seen.ContainsKey($key)) {
            $dupes += $entry
        } else {
            $seen[$key] = $true
        }

        if (-not (Test-Path -LiteralPath $norm -PathType Container)) {
            $missing += $entry
        }
    }

    Write-Host "  Total entries: $($rawEntries.Count)"
    Write-Host "  Blank entries: $blank" -ForegroundColor $(if ($blank -gt 0) {'Yellow'} else {'Gray'})

    Write-Host "  Duplicates:" -ForegroundColor $(if ($dupes.Count -gt 0) {'Yellow'} else {'Gray'})
    if ($dupes.Count -gt 0) { $dupes | ForEach-Object { Write-Host "    - $_" -ForegroundColor Yellow } }
    else { Write-Host "    (none)" }

    Write-Host "  Nonexistent directories:" -ForegroundColor $(if ($missing.Count -gt 0) {'Red'} else {'Gray'})
    if ($missing.Count -gt 0) { $missing | ForEach-Object { Write-Host "    - $_" -ForegroundColor Red } }
    else { Write-Host "    (none)" }
}

Analyze-Scope -Scope 'Machine'
Analyze-Scope -Scope 'User'

Write-Host "`nUse this output to decide what belongs in path-policy.json, then run Build-CleanPath.ps1." -ForegroundColor Magenta
