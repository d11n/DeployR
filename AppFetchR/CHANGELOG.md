# Changelog

All notable changes to **DeployR AppFetchR**.

Versions below 1.0.0 were internal development builds and were not published.

## 2.0.0
- New **Clean up** tab next to **Import** (tabs in the header). It shows disk usage per content item version and where each version is used (task sequence versions, boot images, step definitions), and flags Unused items, Old versions (keep newest 1/2/3) and Duplicates. DeployR's own content is protected.
- Safe deletion: tick rows one by one, re-check against DeployR, confirmation, export of each item to a backup folder first (optional **Skip backup**), then removal of the whole item or only the ticked versions.
- Delete log: `AppFetchR-DeleteLog.csv` in the backup folder records every export, delete and source-folder action, including skipped backups and failures.
- `backup.json` next to each export lists the deleted versions.
- New **Restore** tab: lists the exported versions that are not in DeployR and restores the ticked ones. A deleted item comes back with its original ID and version numbers; a version of an item that still exists is added as a new version. Nothing is overwritten. Source folders moved during the delete are put back automatically when their original place is free.
- New export folder names no longer contain `[ ] * ?` (DeployR's import cmdlets treat them as wildcards). Older exports with such names are handled during the restore.
- Fixed: **Refresh** on the Clean up tab did nothing.
- Optional cleanup of the matching source folder under the application source root, only when its files match DeployR exactly (moved into the backup, or deleted permanently when the backup is skipped).
- New settings: backup folder and number of versions to keep. The subtitle reads "Import and clean up DeployR content".

## 1.5.0
- The content version description now ends with `Source: <folder>` (the version folder under the source root), so cleanup tools can find and verify the source folder when a version is deleted.

## 1.4.1
- Fixed: msi/wix install commands could end in `/norestart /norestart` when the winget Silent switch already contains `/norestart`. It is now added only once.

## 1.4.0
### Search
- winget search runs in the background. The window stays responsive, and a spinner shows in the results while it searches.
- New **TYPE** column: the installer type AppFetchR would download for the selected architecture, language and machine scope. Green = automatic silent install, amber = exe (only with a Silent switch). Details for all results load in the background, with the selected row first.
- **Unsupported installers are hidden:** msix, appx, zip, portable and Microsoft Store apps drop out of the results once their type is known, and are removed from Selected apps if they were already ticked. The count is shown next to SEARCH WINGET (hover for details). Changing the architecture re-runs the search.

### Language
- New **LANGUAGE** dropdown next to Search: rounded, dark, with a search box (`latv`, `de-DE`, …), all Windows languages (BCP47), mouse wheel, slim scrollbar and keyboard support (↑/↓, PageUp/PageDown, Enter, Esc).
- The selected language is passed to winget (`--locale`) for details and download. Apps without an installer in that language automatically use their default installer.
- Language-specific installers get the language in the DeployR item name (`App x64 de-DE 1.0`) and in the version folder (`<Version>_<language>`). The **In DeployR** column takes the language into account.
- With a language selected, separate per-language packages for other languages are hidden (e.g. `Mozilla.Firefox.de` when `en-US` is selected).
- The language always starts at **Default** and is not saved between runs. Changing it re-runs the current search.

### Activity log and status
- **Clearer activity log**, colour-coded: grey = info, green = success, amber = attention, red = error.
  - Search: one start line and one summary line (installable / hidden / unknown, plus which apps use their default installer when a language is selected).
  - Import: one line per app with its outcome, and a final summary.
- Shorter status messages that fit the status line. Hover over it to see the full text.

### Layout
- Search row: search box, Search, Language. Architecture keeps the full width above the details panel.
- Table headers always stay on one line; the **IN DEPLOYR** column is wider.

## 1.3.0
- **Automatic winget setup on Windows Server** (e.g. Server 2022, where winget fails with "No applicable app licenses found"). AppFetchR now:
  - reads the latest release from github.com/microsoft/winget-cli
  - downloads App Installer, its licence and dependencies, and verifies them against GitHub's SHA256 digests
  - provisions them machine-wide with `Add-AppxProvisionedPackage` and registers them for the current user
- When not running as administrator, it offers to restart itself elevated.
- If anything fails, the manual steps are still shown.

## 1.2.4
- Fix: AppFetchR no longer crashes when the `winget.exe` alias exists but Windows refuses to start it (e.g. "No applicable app licenses found" on Windows Server or new user profiles). This is now detected as **winget cannot start**, with an offer to repair it via `Repair-WinGetPackageManager` (for all users when running as administrator). If the repair doesn't help, manual fix steps are shown. On Windows Server they are Server-specific (provisioning App Installer with its licence and dependencies via `Add-AppxProvisionedPackage`).

## 1.2.3
- Action bar alignment: the status text, progress bar and the **Remove selected** / **Add to DeployR** buttons now share one vertical centre line. During an import the status text sits on the left and a slimmer 6 px progress bar to its right, instead of text above a bar.

## 1.2.2
- The architecture selector is three separate rounded buttons again (x64 / x86 / arm64), spanning the width of the details panel. The selected one is filled blue.

## 1.2.1
- The collapsed setup shows two separate bars (**DEPLOYR.UTILITY** version | **SOURCE ROOT** path), each with its own status dot. An invalid one gets a red border and "Not set - click to fix". Hovering highlights a bar, and clicking either bar opens the setup.

## 1.2.0
### Layout
- The passcode, show/hide toggle, **Connect** button and connection status moved to the top-right of the header (previously a separate row).
- The architecture selector moved next to the search box, aligned with the details panel. The search box now spans the width of the results.
- The window is 76 px shorter, with the same table sizes.

### Fixes
- **Done** (expanded setup) no longer overlaps the source-root **Browse** button.
- The empty-state hint in the results no longer appears twice after the setup collapses (grids now repaint fully on resize).

## 1.1.0
### Design
- The setup (DeployR.Utility path + source root) collapses into a one-line summary with status dots once both are valid. **Edit setup** / **Done** toggles it.
- Empty-state hints in the results, selected apps and activity log.
- The progress bar is hidden until an import starts.
- Shorter field status lines with coloured dots. The folder-layout hint moved under the source-root field.
- The Status column in Selected apps is shown as coloured pills.
- The architecture selector became a single joined segmented control (replaced by separate buttons in 1.2.2).
- The passcode field has a show/hide (eye) toggle.

### Behaviour
- **Add N to DeployR** shows how many apps will be processed and is disabled when there is nothing to do. **Remove selected** is disabled when no row is selected.
- New **Connect** button: checks the passcode and loads existing content items up front.
- New **In DeployR** column in the results (Yes / Older version / -), refreshed after each import.
- Ctrl+F focuses the search box.
- Selected apps cannot be removed while an import is running.

## 1.0.0 — Initial release
First stable release. It brings the 0.x development work together:
- winget search with a vendor column and an app details panel (publisher, description, licence, homepage, installer type, silent-install prediction).
- Multi-select with custom rounded checkboxes. Space or double-click toggles a row.
- Download, SHA256 verification and silent command generation per app.
- DeployR content items named `<Name> <arch> <version>`, with descriptions taken from the manifest.
- Never overwrites existing DeployR items.
- Validated, remembered DeployR.Utility path (auto-discovered) and application source root.
- Startup checks for the required modules and winget 1.8+, with optional install.
- Dark UniFi-style theme: rounded buttons, fields and panels, slim scrollbars, progress bar and activity log.

## 0.9.0 — Naming, descriptions and documentation
- DeployR content items are named `<Name> <arch> <version>` (e.g. `7-Zip x64 26.06`). The architecture comes from the installer that was actually downloaded.
- Item descriptions are built from the winget manifest (short description, publisher, licence, homepage, winget Id) instead of just the winget Id.
- Version descriptions show the installer type and that the item was imported from winget.
- A guard stops an x86 download from being reused when x64 is selected (and vice versa).
- Full comment-based help (`Get-Help`): synopsis, description, example and notes.

## 0.8.0 — Import progress
- Progress bar that fills per app and per step (download, verify, upload).
- Per-app counter in the status line (`[2/4] Downloading ...`) and a summary at the end (`Finished: 3 of 4 added, 1 failed`).
- The progress bar turns green, amber or red depending on the result.

## 0.7.0 — Layout clean-up
- All buttons share the same 34 px height as the input fields.
- Action bar: status on the left, **Remove selected** and **Add to DeployR** on the right.
- Consistent upper-case section labels, a counter on **SELECTED APPS**, and an **ACTIVITY LOG** label.

## 0.6.0 — Custom checkboxes
- Larger rounded checkboxes in the theme colours, with a white tick and hover effect.
- The whole checkbox cell is clickable; double-click a row or press Space to toggle.

## 0.5.0 — Details, validation and scrollbars
- Vendor column in the search results and an app details panel (publisher, description, licence, homepage, installer type, silent-install prediction), loaded in the background so the UI does not freeze.
- Custom slim scrollbars for all tables. The activity log became a table, so it uses the same scrollbar.
- The DeployR.Utility module path is set in the UI, found automatically, checked (the module loads and has the required cmdlets) and remembered.
- Strict application source root checks: full path, available drive or share, no system folders, no reserved names, path length limit, write test.

## 0.4.0 — Rounded design
- Owner-drawn rounded buttons, input fields and panels with smooth edges.
- Architecture chosen with toggle buttons instead of a dropdown.
- Main button renamed to **Add to DeployR**.

## 0.3.0 — AppFetchR identity and dark theme
- Project named **DeployR AppFetchR**.
- Dark, UniFi-style theme with muted accents, dark dialogs and a dark title bar.
- Application source root setting; downloads go to `<root>\<App name>\<Version>`.
- Source root and architecture are remembered between runs; the passcode never is.

## 0.2.0 — Dependency checks
- At startup, checks the Microsoft.WinGet.Client and powershell-yaml modules and offers to install missing ones (current user scope).
- Checks winget itself (1.8 or later is needed for `winget download`) and offers to install or update it with `Repair-WinGetPackageManager`.
- Clear error dialogs instead of console errors when a requirement is missing.

## 0.1.0 — First working prototype
- PowerShell 7 Windows Forms GUI: search the winget catalog (`Find-WinGetPackage`), tick apps, and collect them in a **Selected apps** list that survives new searches.
- For each selected app:
  - `winget download` of the installer and manifest
  - SHA256 check against the manifest
  - a silent install command built from the installer type (msi, wix, inno, nullsoft, burn, exe with a Silent switch)
  - creation of a DeployR Application content item with an active version through the DeployR.Utility module
- Existing DeployR items are never overwritten; a new version can be added instead.
- Installers without a predictable silent install are marked **Manual** and skipped.

