# Changelog

All notable changes to **DeployR AppFetchR**.

Versions below 1.0.0 were internal development builds and were not published.

## 1.5.7
- The language list in the dropdown is now drawn entirely by AppFetchR instead of using a table control. There are no separator lines or other leftovers, and the selected and hovered entries are smooth rounded highlights. It supports the mouse wheel, its own slim scrollbar (drag or click), and ↑/↓/PageUp/PageDown/Enter/Esc.

## 1.5.6
- Fix: no separator lines between the entries in the language dropdown. They used to appear and then disappear on hover.

## 1.5.5
- The language dropdown is now rounded on every system, including VMs and RDP sessions where Windows' own rounding is off. It has a visible 1 px border, so it stands out from the table behind it.
- The selected and hovered rows in the language list are drawn as rounded highlights instead of square bars.

## 1.5.4
- The language dropdown has rounded corners like the rest of the app. On Windows 11 / Server 2025 it uses native rounding (smooth edges, shadow, themed border); on older Windows the corners are clipped to a rounded shape.

## 1.5.3
- The language dropdown highlights the row under the mouse pointer and shows a hand cursor.

## 1.5.2
- Fix: table headers never wrap onto two lines. The **IN DEPLOYR** column in the search results is a little wider.

## 1.5.1
- **LANGUAGE** moved directly after the Search button. Architecture is back to full width above the details panel.
- The language dropdown now closes when you click its button again, click anywhere else in the window, or press Esc.
- Fix: the "unsupported hidden" note next to SEARCH WINGET no longer wraps behind the search box. It is shorter, and the full explanation is in its tooltip.

## 1.5.0
- New **LANGUAGE** selector next to Architecture: a dark dropdown with a search box (type `latv`, `de-DE`, …) listing all languages Windows knows (BCP47 codes). It is remembered between runs.
- The selected language is passed to winget (`--locale`) for the app details and the download. Apps without an installer in that language automatically fall back to their default (usually multilingual) installer, and the activity log says so.
- If a language-specific installer was used, the language is part of the DeployR item name (e.g. `App x64 de-DE 1.0`), and the version folder becomes `<Version>_<language>` so language variants don't clash.
- The **In DeployR** column takes the language into account.

## 1.4.2
- Apps that can't be installed silently (msix, appx, zip, portable, Microsoft Store) are now **removed from the search results** once their type is known, instead of being greyed out. The count is shown next to **SEARCH WINGET**.
- If such an app was ticked before its type was known, it is removed from Selected apps, with a note in the activity log.
- Changing the architecture re-runs the search when apps were hidden, because they may be installable on the other architecture.

## 1.4.1
- Shorter status messages that fit the status line. For example, `100 result(s) - click a row for details, tick to select.` and `Not selectable: <app> (msix - no silent install)`.
- Hovering over the status line shows the full text.
- The full explanation for a non-selectable app is also written to the activity log.

## 1.4.0
- New **TYPE** column in the search results: the installer type AppFetchR would download, for the selected architecture and machine scope. Green = automatic silent install, amber = exe (works only if the manifest has a Silent switch), red = manual only.
- Details for all results are now loaded in the background, one at a time, with the selected row first. Vendor and type fill in while you browse.
- Apps whose installer can't be installed silently (msix, appx, zip, portable, Microsoft Store) are greyed out, their checkbox shows a dash, and they can't be ticked. The status line explains why.
- If such an app was already selected before its type was known, it is set to **Manual** in Selected apps. If changing the architecture makes it installable, it goes back to **Pending**.
- `winget show` now uses the same architecture and scope as the download, so the details panel matches what would be imported.

## 1.3.1
- winget search runs in the background. The window stays responsive (no more frozen or disappearing mouse pointer), and an animated spinner with "Searching winget for '…'" is shown in the results while it runs. The Search button is disabled until the search finishes.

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

