# DeployR AppFetchR

**WinGet application importer and content cleanup for 2Pint DeployR.** On the **Import** tab, search the winget catalog, tick the apps you need, and AppFetchR downloads them, verifies them, builds a silent install command and creates ready-to-deploy DeployR Application content items. On the **Clean up** tab, see what your content uses on disk and safely remove what nothing references any more. It's a PowerShell 7 GUI with a dark theme.

> [!IMPORTANT]
> Community tool. Not an official 2Pint Software product and not supported by 2Pint. Use at your own risk, and test on a non-production DeployR server first.

> [!WARNING]
> **Tested on Windows Server 2025.** On other Windows versions, winget support varies; see [Compatibility](#compatibility). On Windows Server 2022, winget is **experimental** (not officially supported by Microsoft), and AppFetchR's automatic winget setup there changes the server for all users.

![Import tab: search WinGet and add apps to DeployR](images/appfetchr-v2.0.0-import.png)

| Clean up | Delete confirmation | Restore |
|---|---|---|
| [![Clean up tab](images/appfetchr-v2.0.0-cleanup.png)](images/appfetchr-v2.0.0-cleanup.png) | [![Delete confirmation](images/appfetchr-v2.0.0-delete.png)](images/appfetchr-v2.0.0-delete.png) | [![Restore tab](images/appfetchr-v2.0.0-restore.png)](images/appfetchr-v2.0.0-restore.png) |
<sub>Illustration of the v1.5.0 main window with example data: 7-Zip added, 7-Zip ZS pending, two MSIX apps hidden, installer types still loading for some results.</sub>

## Features
### Import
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
- **Never overwrites** DeployR content; the Import tab never deletes anything.
- **Validated, remembered setup**:
  - the DeployR.Utility path is found automatically
  - the application source root is checked strictly (drive, permissions, system folders, path length)
- **Connect button** checks the passcode before the import starts.
- Progress bar, activity log and per-app status.

### Clean up (new in 2.0)
- **Disk usage:** size per content item version, and a summary line with all content, your content, DeployR's own content, and what could be freed.
- **Where is it used?** Every version is checked against task sequence versions (any status), boot images (certificate, drivers, StifleR client, WinRE, extra files) and step definitions. The details panel lists them.
- **Findings**
  | Finding | Meaning |
  |---|---|
  | Unused | The item isn't referenced anywhere. |
  | Old version | Not referenced, and older than the newest 1, 2 or 3 versions of the item (you choose). |
  | Duplicate | An unused item with the same name plus a number or "copy" (e.g. `QEMU Guest Agent 2`), or the same content hash as another item. |
  | In use | Referenced; can't be ticked. |
  | Kept | One of the newest versions of an item that is in use; can't be ticked. |
  | Protected | DeployR's own content (`readOnly`, or a DeployR system ID). Can never be ticked. |
- **Deleting safely**
  1. Tick rows one by one (click the box, double-click a row or press Space). There is no "select all".
  2. **Delete N selected** reads DeployR again and re-checks every tick. Rows that are now in use, protected or gone are unticked.
  3. A confirmation lists what will be deleted, the total size and the source folder of each version.
  4. Each item is **exported first** (`Export-DeployRContentItem`) to `<backup folder>\<dd.MM.yyyy-HH.mm.ss>\<name> (<id>)\` (one folder per delete run, server time). If there isn't enough free space, or the export fails or is empty, that item is **not** deleted. Tick **Skip backup** to delete without the export (off by default, not remembered). Each export also gets a `backup.json` that records which versions were deleted from it.
  5. Every export, delete and source-folder action is written to `<backup folder>\AppFetchR-DeleteLog.csv` (time, user, computer, item, ID, version, size, backup path or `Skipped`, result). The log is written also when the backup is skipped.
  6. If every version of an item is ticked, the whole content item is removed; otherwise only the ticked versions.
- **Source folders** (tick **Also clean up N matching source folder(s)**, off by default): a folder inside the application source root is cleaned up only if it holds **exactly** the files DeployR has for that version (relative paths and sizes) and it's the only match. Imports from 1.5.0 on record the folder in the version description; older ones are found by searching the source root. The folder is moved into the backup run folder, or deleted permanently if you also skipped the backup.

> [!CAUTION]
> **"Unused" means "not referenced in DeployR's configuration", not "safe to delete".** Content chosen at runtime can't be seen, for example apps a script adds to a list variable (`$tsenvlist:Applications`) or content a PowerShell step requests by ID. Deleting can't be undone in DeployR; bring an export back on the **Restore** tab (below).

- **Restore tab**: reads the backup folder and lists only versions that are in an AppFetchR export but **not** in DeployR now; a version exported several times is listed once, from the newest run. Tick what you want back and click **Restore N selected**.
  - **Restore item**: the item is gone from DeployR. It is imported with `Import-DeployRContentItem` (only the ticked versions) and keeps its original ID and version numbers.
  - **Add version**: the item still exists. The version is added with its backed-up settings and files, and DeployR gives it the **next free version number** (it won't be the old number again). A `restored.json` in the export folder stops it being offered twice. If the upload fails, the empty new version is removed again.
  - Nothing in DeployR is overwritten (`-Force` is never used) or deleted.
  - Source folders that the delete moved into the backup are put back automatically after a successful restore: only to their original place, only inside the current source root, and only if nothing exists there now. Otherwise they stay in the backup and the log says why. Folders deleted with **Skip backup** can't come back.
  - Folder items are packed into a WIM during the restore (DISM), so run AppFetchR **as administrator**. The export needs this too.
  - Every restore is written to `AppFetchR-DeleteLog.csv` as well.

## Requirements
- Windows with **PowerShell 7+**
- **winget 1.8+** (needed for `winget download`); the tool offers to install or update it
- **DeployR.Utility** module (installed with the DeployR client)
- PowerShell modules **Microsoft.WinGet.Client** and **powershell-yaml**; the tool offers to install them for the current user
- Internet access to winget sources and vendor download sites
- The DeployR passcode (set on the DeployR server under *Configure DeployR > Security Settings*)
- For Clean up: a backup folder with enough free space for the exports (default `D:\DeployR Backup\AppFetchR`). Set it in **Edit setup**; a local folder or a share (`\\server\share\...`) works, but it must be outside the application source root.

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
- the backup folder and the number of versions to keep (Clean up)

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
