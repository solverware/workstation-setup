# PATH policy - usage

Files:
- `path-policy.json` - source of truth for System PATH and User PATH, by category.
- `scoop-apps.json` - list of apps that should be Scoop-managed.
- `Find-PathIssues.ps1` - read-only scan of your *current* live PATH (dupes, blanks, missing dirs).
- `Build-CleanPath.ps1` - builds PATH from `path-policy.json`, diffs against live PATH, applies with `-Apply`.
- `Compare-ScoopApps.ps1` - diffs `scoop-apps.json` against what's actually installed under `scoop\apps`.

## Workflow

1. `.\Find-PathIssues.ps1` - see what's actually wrong today.
2. Edit `path-policy.json` so every real entry you want is represented (`enabled: true`), using the category groups already there. Anything not in the file simply won't be on the rebuilt PATH.
3. `.\Build-CleanPath.ps1` - dry run. Check the "ADDED" and "ORPHANS" sections. Orphans are things currently on your PATH that the policy doesn't know about yet - either add them to the JSON or decide they were cruft.
4. `.\Build-CleanPath.ps1 -Apply` - backs up current System/User PATH to `path-backups\*.txt`, then writes the new values. System PATH requires an elevated PowerShell.
5. Open a new terminal to pick up the change.

`Find-PathIssues.ps1` only reports duplicates and missing directories - it doesn't print the full entry list, so `path-policy.json` starts out only covering what got flagged plus what was already known. Before your first `-Apply`, get the complete current lists and eyeball them against the JSON so nothing healthy gets silently dropped:

```powershell
([Environment]::GetEnvironmentVariable('Path','Machine')) -split ';'
([Environment]::GetEnvironmentVariable('Path','User'))    -split ';'
```

The dry run's "ORPHANS" section (step 3) will also catch anything you missed - that's its main job.

Re-run steps 3-5 any time you install something new - add the entry to the JSON first, don't hand-edit PATH in System Properties again.

## Scoop apps

`scoop-apps.json` is a declaration of what should be Scoop-managed, not an automatic record - keep it current by hand as you install things: add a `{ "name": ..., "bucket": ..., "installed": true }` entry whenever `scoop install` something new.

Run `.\Compare-ScoopApps.ps1` any time to check that reality matches: it flags apps declared but not actually installed (`MISSING`), apps installed but still marked `false` in the JSON (`NOW HERE`), and apps installed via Scoop that were never declared at all (`Untracked`). Add `-UpdateJson` to have it fix up the `installed` flags for apps already in the file - it won't auto-add untracked apps, since deciding whether those belong in the policy is your call.

## Multiple JDKs

Don't put every JDK's `bin` on PATH - `java`/`javac` resolution becomes order-dependent and confusing. The policy sets `JAVA_HOME` once (in `envVars.system`) and only `%JAVA_HOME%\bin` goes on PATH. To switch active JDK, change the `JAVA_HOME` value in the JSON (or `setx JAVA_HOME "C:\Java\jdk-17"` for a quick manual switch) and open a new terminal.

## IDEs (.NET / Delphi)

Most IDE functionality doesn't need PATH entries at all - Visual Studio, RAD Studio, etc. locate their own tools internally. Only add an entry if you specifically want a CLI tool (like `dcc32` or `msbuild`) available in every shell. The Delphi row in the policy is included disabled, as a template.

## On `%PF86%` / `%PF%`

Recommendation: drop the custom aliases in favor of the standard Windows variables:

- `%ProgramFiles%` → `C:\Program Files`
- `%ProgramFiles(x86)%` → `C:\Program Files (x86)`
- `%ProgramW6432%` → always the 64-bit Program Files, even from a 32-bit process

Reasoning:

- The standard vars are already short enough for scripting and are guaranteed correct on every Windows machine - no setup step, nothing to go stale, nothing to re-create when you image a new box.
- Installers, MSI packages, and other vendor tools write paths using the *standard* names. A custom `%PF86%` only helps in places *you* type it by hand; it does nothing for anything else that touches the registry, shortcuts, or installers.
- Custom env vars are one more thing to back up, document, and recreate per machine - which cuts against the "reproducible" goal here. The standard vars need zero maintenance.
- The parenthesis in `%ProgramFiles(x86)%` is admittedly annoying to type, but tab-completion in PowerShell and most shells handles it fine, and you'd only be typing it interactively anyway - not in the PATH itself (see below).

One nuance: none of this really needs to touch your actual PATH. Program Files paths belong in individual tool entries (each app's install dir), not as `%PF%`/`%PF86%` sitting on PATH by themselves - having the bare Program Files root on PATH doesn't do anything useful since nothing executable lives directly in it. If you want the shorthand for interactive typing at a prompt, PowerShell profile aliases (`Set-Alias` or a couple of `$env:` convenience functions) are a fine place for that - just don't build the reproducible PATH policy around them.
