# Workstation Baseline

Reproducible workstation configuration standards, treated like code: versioned, PR-reviewed, and machine-readable rather than living in a wiki page or someone's memory. This is company policy, not product source - but it gets the same discipline, because policy drift is exactly how you end up with an undefined `%PF86%` alias and six stacked versions of SQL Server tooling silently rotting on PATH.

## What's here

- `windows/` - Windows machine baseline: System vs User PATH policy, the list of Scoop-managed apps, and the PowerShell scripts that diagnose and apply it. Start with `windows/README.md`.
- Future: `macos/`, `linux/` folders as needed, following the same pattern.

## How to use on a machine

1. Clone this repo.
2. `cd` into the relevant OS folder and follow its README.
3. Re-run the apply script any time the policy file changes, or any time you install something new (add it to the policy file first - don't hand-edit PATH/env vars directly anymore).

## Philosophy

- Source of truth is a machine-readable file (JSON), not a document describing what to do.
- Every non-obvious entry carries a `notes` field explaining why it's there - future-you (or a teammate) shouldn't have to reverse-engineer intent.
- Prefer OS-standard conventions (`%ProgramFiles(x86)%`) over custom aliases. Fewer things to keep in sync across machines, and vendor installers already use the standard names regardless of what you alias.
- Changes go through review like any other repo. Tag stable baselines (e.g. `v2026.07`) so a machine's state can be traced back to a specific policy version.

## Changelog

See `CHANGELOG.md`.
