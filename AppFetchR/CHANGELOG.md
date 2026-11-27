# Changelog

All notable changes to **DeployR AppFetchR**.

## 1.2.3 — 2026-11-27
- Action bar alignment: the status text, progress bar and the **Remove selected** / **Add to DeployR** buttons now share one vertical centre line. During an import the status text sits on the left and a slimmer 6 px progress bar to its right, instead of text above a bar.

## 1.2.2 — 2026-11-27
- The architecture selector is three separate rounded buttons again (x64 / x86 / arm64), spanning the width of the details panel. The selected one is filled blue.

## 1.2.1 — 2026-11-27
- The collapsed setup shows two separate bars (**DEPLOYR.UTILITY** version | **SOURCE ROOT** path), each with its own status dot. An invalid one gets a red border and "Not set - click to fix". Hovering highlights a bar, and clicking either bar opens the setup.

## 1.2.0 — 2026-11-27
### Layout
- The passcode, show/hide toggle, **Connect** button and connection status moved to the top-right of the header (previously a separate row).
- The architecture selector moved next to the search box, aligned with the details panel. The search box now spans the width of the results.
- The window is 76 px shorter, with the same table sizes.

### Fixes
- **Done** (expanded setup) no longer overlaps the source-root **Browse** button.
- The empty-state hint in the results no longer appears twice after the setup collapses (grids now repaint fully on resize).

## 1.1.0 — 2026-11-27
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

## 1.0.0 — 2026-11-27 — Initial release
- winget search with a vendor column and an app details panel (publisher, description, licence, homepage, installer type, silent-install prediction).
- Multi-select with custom rounded checkboxes. Space or double-click toggles a row.
- Download, SHA256 verification and silent command generation per app.
- DeployR content items named `<Name> <arch> <version>`, with descriptions taken from the manifest.
- Never overwrites existing DeployR items.
- Validated, remembered DeployR.Utility path (auto-discovered) and application source root.
- Startup checks for the required modules and winget 1.8+, with optional install.
- Dark UniFi-style theme: rounded buttons, fields and panels, slim scrollbars, progress bar and activity log.
