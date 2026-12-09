# DeployR community tools

PowerShell tools that make day-to-day work with **[2Pint DeployR](https://documentation.2pintsoftware.com/deployr)** faster: getting applications into DeployR, keeping the content library tidy, and bringing content back when it's needed again.

> [!IMPORTANT]
> Community tools. Not official 2Pint Software products and not supported by 2Pint. Use at your own risk, and test on a non-production DeployR server first.

[![Latest release](https://img.shields.io/github/v/release/d11n/DeployR?label=release)](https://github.com/d11n/DeployR/releases/latest)
[![License: GPL-3.0](https://img.shields.io/github/license/d11n/DeployR)](LICENSE)
![PowerShell 7+](https://img.shields.io/badge/PowerShell-7%2B-3D7EBF)

## Tools

| Tool | What it does | Docs |
|---|---|---|
| **[AppFetchR](AppFetchR/)** | Import WinGet apps into DeployR, find content that's unused, old or duplicated, delete it safely with a backup, and restore it later. One GUI, three tabs. | [README](AppFetchR/README.md) · [Changelog](AppFetchR/CHANGELOG.md) |

---

## AppFetchR

<a href="AppFetchR/"><img src="AppFetchR/images/appfetchr-v2.0.0-cleanup.png" alt="DeployR AppFetchR - Clean up tab" width="760"></a>

A PowerShell 7 GUI that runs on the DeployR server (or an admin machine with the DeployR client) and talks to DeployR through the **DeployR.Utility** module.

### Import
<img src="AppFetchR/images/appfetchr-v2.0.0-import.png" alt="Import tab" width="420" align="right">

- Search the **WinGet** catalog and tick the apps you want, for **x64**, **x86** or **arm64**.
- AppFetchR downloads the installer, **checks its SHA256**, builds the **silent install command** (msi, wix, inno, nullsoft, burn, exe with a silent switch) and creates a ready-to-deploy **Application** content item.
- Shows which apps are already in DeployR, and keeps a tidy source folder per app and version.

<br clear="right">

### Clean up
<img src="AppFetchR/images/appfetchr-v2.0.0-delete.png" alt="Delete confirmation" width="420" align="right">

- Disk usage per content item version, and **where each version is used**: task sequences (any status), boot images and step definitions.
- Findings: **Unused**, **Old version** (keep newest 1/2/3) and **Duplicate**. DeployR's own content is **protected** and can't be ticked.
- **Safe delete**: you tick rows one by one, AppFetchR re-checks them against DeployR, asks for confirmation and **exports each item to a backup folder first**. Optionally removes the matching source folder, but only on an exact file match.

<br clear="right">

### Restore
<img src="AppFetchR/images/appfetchr-v2.0.0-restore.png" alt="Restore tab" width="420" align="right">

- Lists every backed-up version that's no longer in DeployR.
- A deleted item comes back with its **original ID and version numbers**, so task sequence references work again. A version of an item that still exists is added as a new version.
- Nothing in DeployR is overwritten. Moved source folders are put back automatically.
- Every export, delete and restore is written to **`AppFetchR-DeleteLog.csv`**.

<br clear="right">

### Get started

1. Download `DeployR-AppFetchR.ps1` from the [latest release](https://github.com/d11n/DeployR/releases/latest) (or from [AppFetchR/](AppFetchR/)).
2. Run it on the DeployR server in PowerShell 7:
   ```powershell
   Unblock-File .\DeployR-AppFetchR.ps1
   pwsh -ExecutionPolicy Bypass -File .\DeployR-AppFetchR.ps1
   ```
3. Confirm the DeployR.Utility module and the application source root, enter the DeployR passcode and click **Connect**.

**Requirements:** PowerShell 7+, the DeployR.Utility module (installed with DeployR), winget 1.8+ for importing. AppFetchR offers to install the missing PowerShell modules and winget itself. Export and restore of folder items need administrator rights. Tested on **Windows Server 2025**; see the [compatibility notes](AppFetchR/README.md#compatibility) for other versions.

> [!CAUTION]
> **"Unused" means not referenced in DeployR's configuration, not "safe to delete".** Content picked at runtime (for example apps a script adds to a list variable, or content a PowerShell step requests by ID) can't be seen. Keep the backup on unless you're sure.

---

## Feedback

Found a bug or have an idea? Open an [issue](https://github.com/d11n/DeployR/issues). Please include the AppFetchR version, your Windows and DeployR versions, and the relevant lines from the activity log.

## License
[GPL-3.0](LICENSE)
