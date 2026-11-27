# DeployR AppFetchR

**WinGet application importer for 2Pint DeployR.** Search the winget catalog, tick the apps you need, and AppFetchR downloads them, verifies them, builds a silent install command and creates ready-to-deploy DeployR Application content items. It's a PowerShell 7 GUI with a dark theme.

> Community tool. Not an official 2Pint Software product and not supported by 2Pint.

![DeployR AppFetchR main window](images/appfetchr.png)
<sub>Illustration of the v1.3.0 main window with example data: 7-Zip added, NanaZip (MSIX) marked Manual, 7-Zip ZS pending.</sub>

## Features
- **winget search** with vendor and an **In DeployR** column (Yes / Older version / -).
- **App details panel**: publisher, description, licence, homepage, installer type, and whether a silent install can be generated.
- **Multi-select**: click the checkbox, double-click a row, or press Space.
- **Per app**:
  - downloads the installer and manifest into `<source root>\<App name>\<Version>`
  - verifies the **SHA256** hash against the manifest (if it doesn't match, nothing is uploaded)
  - builds the **silent install command** (msi, wix, inno, nullsoft, burn, and exe installers with a Silent switch)
  - creates a DeployR content item named `<Name> <arch> <version>` (e.g. `7-Zip x64 26.06`), with a description taken from the manifest
- **Never overwrites** DeployR content and **never deletes** files.
- **Validated, remembered setup**:
  - the DeployR.Utility path is found automatically
  - the application source root is checked strictly (drive, permissions, system folders, path length)
- **Connect button** checks the passcode before the import starts.
- Progress bar, activity log and per-app status.

## Requirements
- Windows with **PowerShell 7+**
- **winget 1.8+** (needed for `winget download`); the tool offers to install or update it
- **DeployR.Utility** module (installed with the DeployR client)
- PowerShell modules **Microsoft.WinGet.Client** and **powershell-yaml**; the tool offers to install them for the current user
- Internet access to winget sources and vendor download sites
- The DeployR passcode (set on the DeployR server under *Configure DeployR > Security Settings*)

### Windows Server
winget is officially available on Windows 10/11 and Windows Server 2025. On **Windows Server 2022** it works only after App Installer is provisioned manually with its licence; Microsoft treats this as experimental. **Server Core is not supported.** Without that step, winget fails with *"No applicable app licenses found"*. **AppFetchR can do the setup automatically:** with administrator rights (it offers to restart itself elevated), it downloads App Installer, its licence and dependencies from the official winget-cli GitHub release, verifies their hashes and provisions them for all users. This changes the server, so do it deliberately on production systems.

## Quick start
```powershell
Unblock-File .\DeployR-AppFetchR.ps1
pwsh -ExecutionPolicy Bypass -File .\DeployR-AppFetchR.ps1
```
`-ExecutionPolicy Bypass` applies only to this PowerShell process.

1. **First run:** check the DeployR.Utility path and choose an application source root (e.g. `D:\DeployR Source Files\Applications`), then click **Done**.
2. Enter the DeployR passcode and click **Connect**.
3. Search (Ctrl+F) and tick the apps you want.
4. Pick the architecture and click **Add N to DeployR**.

## Settings
`%APPDATA%\DeployR-AppFetchR\settings.json` stores:
- the DeployR.Utility path
- the source root
- the architecture

Only validated values are saved. **The passcode is never stored.**

## Good to know
- **Imported items are created as Active** on the DeployR server you connect to. Test with a non-critical app, or on a test server, first.
- **Updating winget from the tool** (`Repair-WinGetPackageManager`) changes winget for the whole machine.
- **winget packages** come from the community-moderated winget-pkgs repository. The hash check proves the file matches its manifest, not that the vendor's installer is safe. Import only applications approved in your organisation.
- **Apps without a predictable silent install** (zip, portable, msix/appx, exe without a Silent switch) are marked **Manual** and skipped. Their files stay in the version folder.
- **The details panel** reads `winget show`, which uses the Windows display language. On non-English systems the panel may show "Details unavailable"; search and import are not affected.
- **"In DeployR"** matches items by name (`<Name> <arch> <version>`).

## Changelog
See [CHANGELOG.md](CHANGELOG.md) and the repository's **Releases** page.

## Credits
- Author: **d11n**
- Co-author: **Claude (Anthropic)**, AI pair programming assistant

## License
[GNU General Public License v3.0](../LICENSE). You may use, change and share the script; redistributed modified versions must stay under GPL-3.0 and keep the copyright notice.
