# DeployR AppFetchR

**WinGet application importer for 2Pint DeployR.** Search the winget catalog, tick the apps you need, and AppFetchR downloads them, verifies them, builds a silent install command and creates ready-to-deploy DeployR Application content items. It's a PowerShell 7 GUI with a dark theme.

> [!IMPORTANT]
> Community tool. Not an official 2Pint Software product and not supported by 2Pint. Use at your own risk, and test on a non-production DeployR server first.

> [!WARNING]
> **Tested on Windows Server 2025.** On other Windows versions, winget support varies; see [Compatibility](#compatibility). On Windows Server 2022, winget is **experimental** (not officially supported by Microsoft), and AppFetchR's automatic winget setup there changes the server for all users.

![DeployR AppFetchR main window](images/appfetchr-v1.5.0.png)
<sub>Illustration of the v1.5.0 main window with example data: 7-Zip added, 7-Zip ZS pending, two MSIX apps hidden, installer types still loading for some results.</sub>

## Features
- **winget search** that runs in the background (the window stays responsive), with **Vendor**, **TYPE** (installer type: green = automatic, amber = exe, red = manual only) and **In DeployR** (Yes / Older version / -) columns.
- **Unsupported installers are hidden:** msix, appx, zip, portable and Microsoft Store apps can't be installed silently, so they drop out of the results once their type is known (counted next to SEARCH WINGET).
- **Language selection:** a searchable dropdown of all Windows languages (BCP47). It is passed to winget as `--locale`, and apps without that language fall back to their default installer. Language-specific installers get the language in the item name and folder. Many apps (e.g. Firefox) also exist as separate per-language winget packages, e.g. `Mozilla.Firefox.lv`.
- **App details panel**: publisher, description, licence, homepage, installer type, and whether a silent install can be generated.
- **Architecture** x64 / x86 / arm64.
- **Multi-select**: click the checkbox, double-click a row, or press Space.
- **Per app**:
  - downloads the installer and manifest into `<source root>\<App name>\<Version>`
  - verifies the **SHA256** hash against the manifest (if it doesn't match, nothing is uploaded)
  - builds the **silent install command** (msi, wix, inno, nullsoft, burn, and exe installers with a Silent switch)
  - creates a DeployR content item named `<Name> <arch> <version>` (e.g. `7-Zip x64 26.06`), with a description taken from the manifest
  - records the source folder in the content version description (`... Source: <folder>`), so cleanup tools can find it later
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

## Recommended setup
> [!TIP]
> **Best experience: run AppFetchR on the DeployR server itself**, ideally Windows Server 2025, which is the tested setup.
> - The DeployR.Utility module is already installed there and found automatically.
> - `Connect-DeployR` reaches the local DeployR service without extra configuration.
> - The application source root can be a local disk (e.g. `D:\DeployR Source Files\Applications`), so there are no share permissions, drive mappings or extra network copies.
> - winget is available out of the box on Server 2025.
>
> On a Server 2022 DeployR server, winget needs the one-time setup described below. Running AppFetchR on another machine is possible, but not yet tested.

## Compatibility

| Operating system | winget status (Microsoft) | AppFetchR status |
|---|---|---|
| **Windows Server 2025** (Desktop Experience) | ✅ Supported, included and updated via Windows Update | ✅ **Tested** |
| Windows 11 | ✅ Supported (App Installer from the Microsoft Store) | ⏳ Expected to work, not yet tested |
| Windows 10 1809 or later | ✅ Supported (App Installer from the Microsoft Store) | ⏳ Expected to work, not yet tested |
| **Windows Server 2022** (Desktop Experience) | ⚠️ **Experimental**, not officially supported; needs manual licence provisioning | 🧪 Automatic winget setup included, **not yet verified** |
| Windows Server 2019 and older | ❌ Not supported | ❌ Not supported |
| Windows Server Core (any version) | ❌ Not supported | ❌ Not supported |

<sub>✅ supported / tested &nbsp;·&nbsp; ⏳ not yet tested &nbsp;·&nbsp; 🧪 experimental, not yet verified &nbsp;·&nbsp; ⚠️ experimental &nbsp;·&nbsp; ❌ not supported</sub>

> [!CAUTION]
> **Windows Server 2022:** out of the box, winget fails with *"No applicable app licenses found"*, because there is no Microsoft Store to license App Installer. AppFetchR detects this and can set winget up automatically. With administrator rights (it offers to restart itself elevated), it:
> - downloads App Installer, its licence and its dependencies from the official [winget-cli GitHub release](https://github.com/microsoft/winget-cli/releases)
> - verifies their SHA256 hashes
> - provisions them **machine-wide for all users** (`Add-AppxProvisionedPackage`)
>
> This changes the server and can only be undone by an administrator (`Remove-AppxProvisionedPackage`). Do it deliberately, and preferably not first on a production DeployR server. If the automatic setup fails, AppFetchR shows the manual steps.

> [!NOTE]
> **Alternative:** if you can't set up winget on your DeployR server, running AppFetchR on a Windows 10/11 or Server 2025 admin machine may avoid it. This needs the DeployR client (DeployR.Utility module) on that machine, able to reach your DeployR server. Running AppFetchR remotely like this has not been tested yet. For the source folder on a file share, see [Network shares](#network-shares).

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

## Network shares
The application source root can be on a network share:
- **Use a UNC path with a subfolder**, e.g. `\\fileserver\DeployR\Applications`. The root of a share (`\\fileserver\DeployR`) is rejected, just like `D:\`.
- **Prefer UNC over mapped drives.** Mapped drive letters (e.g. `Z:`) usually don't exist in an elevated (Run as administrator) session, so a saved `Z:\...` path can show as *not available* after AppFetchR restarts itself as administrator.
- **Permissions:** the account running AppFetchR needs read and write access on the share and in NTFS. AppFetchR tests this with a small temporary file.
- **Speed:** installers are written to the share and read back for the hash check and the DeployR upload. For large apps over slow links, a local folder is faster.

> [!NOTE]
> Downloading to and uploading from a UNC path is expected to work but has not been tested yet.

## Settings
`%APPDATA%\DeployR-AppFetchR\settings.json` stores:
- the DeployR.Utility path
- the source root
- the architecture

The **language** is not saved: every start begins with *Default*.

Only validated values are saved. **The passcode is never stored.**

## Good to know
- **Imported items are created as Active** on the DeployR server you connect to. Test with a non-critical app, or on a test server, first.
- **Installing or updating winget from the tool** (`Repair-WinGetPackageManager` on Windows 10/11, licence provisioning on Windows Server) changes winget for the whole machine.
- **winget packages** come from the community-moderated winget-pkgs repository. The hash check proves the file matches its manifest, not that the vendor's installer is safe. Import only applications approved in your organisation.
- **Apps without a predictable silent install** (zip, portable, msix/appx, exe without a Silent switch) are marked **Manual** and skipped. Their files stay in the version folder.
- **The details panel and the TYPE column** read `winget show`, which uses the Windows display language. On non-English systems they may show "Details unavailable" / `?`, and unsupported apps aren't hidden; search and import are not affected.
- **"In DeployR"** matches items by name (`<Name> <arch> <version>`).

## Changelog
See [CHANGELOG.md](CHANGELOG.md) and the repository's **Releases** page.

## Credits
- Author: **d11n**
- Co-author: **Claude (Anthropic)**, AI pair programming assistant

## License
[GNU General Public License v3.0](../LICENSE). You may use, change and share the script; redistributed modified versions must stay under GPL-3.0 and keep the copyright notice.
