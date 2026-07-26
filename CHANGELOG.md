# Changelog

## v2026.07 - Initial Windows baseline

### Added
- `windows/path-policy.json` - canonical System vs User PATH policy, organized by category: Windows core, PowerShell 7, .NET, Node.js, Git, Go, SQL Server 170, RAD Studio 37 (Delphi), Raize CS5, Ruby, Strawberry Perl, Acronis, Tailscale, TortoiseSVN, Scoop shims, `C:\Local\bin`, active JDK.
- `windows/scoop-apps.json` - tracked list of Scoop-managed apps.
- `windows/Build-CleanPath.ps1` - builds PATH from the policy, dry-run diffs against the live PATH, backs up and applies with `-Apply`.
- `windows/Find-PathIssues.ps1` - read-only scan of the live PATH for duplicates and missing directories.

### Fixed
- Removed the undefined `%PF86%` alias everywhere it appeared; replaced with the standard `%ProgramFiles(x86)%`. The real (but inconsistently used) aliases on the source machine were `PF` and `PFX`.
- `JAVA_HOME` corrected to point at a real installed JDK (Eclipse Adoptium 21.0.7.6) instead of a placeholder path that never existed.
- Consolidated SQL Server tooling from six versions found stacked on PATH (110/120/130/140/150/170) down to 170 only; older versions kept as disabled reference entries rather than deleted outright.
- Removed cross-scope duplication - entries present in both System and User PATH (Windows core dirs, dotnet, nodejs, SQL 150 tools) are now defined once, in System PATH only.

### Open items
- Confirm whether Scoop-installed Python's `apps\python\current` and `\Scripts` folders need to be on User PATH directly, or whether `scoop\shims` already covers normal usage. Currently disabled in the policy pending confirmation.
- Periodically review the `legacy` category (disabled entries) and delete anything confirmed permanently gone, rather than leaving it as a placeholder indefinitely.
