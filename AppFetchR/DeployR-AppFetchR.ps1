<#
.SYNOPSIS
    DeployR AppFetchR - search the winget catalog and add applications to DeployR in a few clicks.

.DESCRIPTION
    DeployR AppFetchR is a PowerShell 7 GUI (Windows Forms, dark theme) that turns winget
    packages into ready-to-deploy DeployR Application content items.

    Workflow
      1. First run: point the tool at the DeployR.Utility module and an application source
         root. Both are validated and remembered; DeployR.Utility is found automatically when
         installed in the default location. Once valid, the setup collapses into a one-line
         summary ("Edit setup" opens it again).
      2. Enter the DeployR passcode and click Connect. The tool confirms the connection and
         loads the existing content items.
      3. Search winget (Ctrl+F jumps to the search box). Click a result to see publisher,
         description, licence, homepage, installer type and whether a silent install can be
         generated automatically. The "In DeployR" column shows Yes / Older version / -.
      4. Tick the apps you need (click, double-click a row or press Space).
      5. Click "Add N to DeployR". For each selected app the tool:
           - creates   <source root>\<App name>\<Version>
           - downloads the installer and its manifest with `winget download`
           - verifies the installer SHA256 hash against the manifest (mismatch = not uploaded)
           - builds a silent install command from the manifest (InstallerType / InstallerSwitches)
           - creates a DeployR Content Item named "<Name> <arch> <version>" (e.g. "7-Zip x64 26.06")
             with a description taken from the manifest, and an active content version
             pointing at the version folder

    Supported automatically: msi, wix, inno, nullsoft, burn, and exe installers whose manifest
    defines a Silent switch. Everything else (zip, portable, msix/appx, exe without a Silent
    switch) is marked "Manual" and skipped - the downloaded files stay in the version folder.

.EXAMPLE
    PS> Unblock-File .\DeployR-AppFetchR.ps1
    PS> pwsh -ExecutionPolicy Bypass -File .\DeployR-AppFetchR.ps1

    Starts the GUI. -ExecutionPolicy Bypass applies to this process only.

.NOTES
    Name        : DeployR-AppFetchR.ps1
    Version     : 1.5.0
    Date        : 2026-11-30
    Author      : d11n
    Co-author   : Claude (Anthropic) - AI pair programming assistant
    License     : GNU General Public License v3.0 (GPL-3.0) - see LICENSE in the repository
    Repository  : https://github.com/d11n/deployr

    Requirements
      - Windows, PowerShell 7.0 or later
      - winget 1.8 or later (needed for `winget download`) - offered to install/update if missing
      - DeployR.Utility PowerShell module (installed with the DeployR client)
      - PowerShell modules Microsoft.WinGet.Client and powershell-yaml - offered to install
        from PSGallery (current user scope) if missing
      - Internet access to winget sources and vendor download sites
      - The DeployR passcode (Configure DeployR > Security Settings on the DeployR server)

    Settings
      %APPDATA%\DeployR-AppFetchR\settings.json stores the DeployR.Utility path, the
      application source root and the selected architecture. Only validated values are
      written. The DeployR passcode is never stored.

    Safety and behaviour
      - Never overwrites or deletes DeployR content. If an item with the same name exists,
        you are asked to Skip or upload it again as an additional content version.
      - Never deletes files. Old version folders under the source root must be cleaned up manually.
      - Imported items are created with status Active on the DeployR server you connect to.
        Test with a non-critical app (or a test server) first.
      - Updating winget via Repair-WinGetPackageManager changes winget machine-wide.
      - On startup the selected DeployR.Utility module is imported to validate it; point the
        tool only at the genuine 2Pint module.
      - winget packages come from the community-moderated winget-pkgs repository. The hash
        check proves the file matches its manifest, not that the vendor installer is safe -
        import only applications approved in your organisation.

    Known limitations
      - App details (right panel) are read from `winget show`, which is printed in the Windows
        display language; on non-English systems the panel may show "Details unavailable".
        Search and import are not affected (they use the manifest).
      - x86 and x64 of the same version share one version folder; importing the other
        architecture into an existing folder is blocked with a clear message.
      - Always imports the latest winget version of a package; older versions are not selectable.
      - The DeployR content item description is capped at 500 characters.
      - "In DeployR" is matched by item name ("<Name> <arch> <version>"), using the selected
        architecture. Items renamed in DeployR, or imported by other tools, are not recognised.
      - Whether a wrong passcode is reported by Connect-DeployR or only by the next DeployR call
        depends on the DeployR.Utility module; Connect reports success only after content items
        were read successfully.
      - Download progress within a single file is not shown (winget does not expose it).

    Release notes: see CHANGELOG.md in the repository, or the GitHub Releases page.
#>

#Requires -Version 7.0

$AppVersion = '1.5.0'
$AppTitle = 'DeployR AppFetchR'
$AppSubtitle = "WinGet application importer for DeployR  -  v$AppVersion"
$DefaultDeployRModulePath = 'C:\Program Files\2Pint Software\DeployR\Client\PSModules\DeployR.Utility'
$DefaultSourceRoot = if (Test-Path 'D:\') { 'D:\DeployR Source Files\Applications' } else { 'C:\DeployR Source Files\Applications' }
$SettingsPath = Join-Path $env:APPDATA 'DeployR-AppFetchR\settings.json'

$ErrorActionPreference = 'Stop'

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

# ---------------------------------------------------------------------------
# Theme - dark, UniFi-like, muted accents
# ---------------------------------------------------------------------------
function ConvertTo-Color { param([string]$Hex) [System.Drawing.ColorTranslator]::FromHtml($Hex) }
$Theme = @{
    Bg         = ConvertTo-Color '#16181D'   # window
    Panel      = ConvertTo-Color '#1E2128'   # inputs, grids
    PanelAlt   = ConvertTo-Color '#22252D'   # alternating rows
    Header     = ConvertTo-Color '#2A2E37'   # grid headers, secondary buttons
    Border     = ConvertTo-Color '#363B45'
    Text       = ConvertTo-Color '#DADDE3'
    Muted      = ConvertTo-Color '#8A909C'
    Accent     = ConvertTo-Color '#3D7EBF'   # muted UniFi blue
    AccentHov  = ConvertTo-Color '#4A8BCC'
    Selection  = ConvertTo-Color '#2C4A6B'
    Ok         = ConvertTo-Color '#5FA877'
    Warn       = ConvertTo-Color '#C9A24E'
    Err        = ConvertTo-Color '#C96A6A'
}
$FontNormal = New-Object System.Drawing.Font('Segoe UI', 10)
$FontSmall = New-Object System.Drawing.Font('Segoe UI', 9)
$FontLabel = New-Object System.Drawing.Font('Segoe UI Semibold', 9.5)
$FontTitle = New-Object System.Drawing.Font('Segoe UI Semibold', 18)
$FontSection = New-Object System.Drawing.Font('Segoe UI Semibold', 11)
$FontButtonPrimary = New-Object System.Drawing.Font('Segoe UI Semibold', 10)

# Dark title bar (Windows 10 1809+ / Windows 11); silently ignored elsewhere
if (-not ('AppFetchRNative' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class AppFetchRNative {
    [DllImport("dwmapi.dll")]
    public static extern int DwmSetWindowAttribute(IntPtr hwnd, int attr, ref int attrValue, int attrSize);
    [DllImport("uxtheme.dll", CharSet = CharSet.Unicode)]
    public static extern int SetWindowTheme(IntPtr hwnd, string appName, string idList);
}
'@
}
function Set-DarkTitleBar {
    param([System.Windows.Forms.Form]$Window)
    $Window.Add_HandleCreated({
        param($s, $e)
        try { $v = 1; [void][AppFetchRNative]::DwmSetWindowAttribute($s.Handle, 20, [ref]$v, 4) } catch {}
    })
}

function New-RoundedPath {
    param([System.Drawing.RectangleF]$Rect, [float]$Radius)
    $d = [Math]::Min($Radius * 2, [Math]::Min($Rect.Width, $Rect.Height))
    $p = New-Object System.Drawing.Drawing2D.GraphicsPath
    $p.AddArc($Rect.X, $Rect.Y, $d, $d, 180, 90)
    $p.AddArc($Rect.Right - $d, $Rect.Y, $d, $d, 270, 90)
    $p.AddArc($Rect.Right - $d, $Rect.Bottom - $d, $d, $d, 0, 90)
    $p.AddArc($Rect.X, $Rect.Bottom - $d, $d, $d, 90, 90)
    $p.CloseFigure()
    return $p
}

function Invoke-RoundedFill {
    # Paints the control's parent colour, then a smooth rounded box with optional border
    param([System.Drawing.Graphics]$G, [System.Windows.Forms.Control]$Control, $Fill, $Border, [float]$Radius = 8)
    $G.SmoothingMode = 'AntiAlias'
    $G.Clear($Control.Parent.BackColor)
    $rect = New-Object System.Drawing.RectangleF(0.5, 0.5, ($Control.Width - 1.5), ($Control.Height - 1.5))
    $path = New-RoundedPath -Rect $rect -Radius $Radius
    $brush = New-Object System.Drawing.SolidBrush($Fill)
    $G.FillPath($brush, $path)
    if ($Border) {
        $pen = New-Object System.Drawing.Pen($Border, 1)
        $G.DrawPath($pen, $path)
        $pen.Dispose()
    }
    $brush.Dispose(); $path.Dispose()
}

function New-ThemedButton {
    <# Owner-drawn rounded button. -Primary = accent; Tag.Selected = accent too (segmented use). #>
    param([string]$Text, [int]$X, [int]$Y, [int]$W, [int]$H = 34, [switch]$Primary)
    $b = New-Object System.Windows.Forms.Button
    $b.Text = $Text
    $b.Location = New-Object System.Drawing.Point($X, $Y)
    $b.Size = New-Object System.Drawing.Size($W, $H)
    $b.FlatStyle = 'Flat'
    $b.FlatAppearance.BorderSize = 0
    $b.FlatAppearance.MouseOverBackColor = $Theme.Bg
    $b.FlatAppearance.MouseDownBackColor = $Theme.Bg
    $b.BackColor = $Theme.Bg
    $b.Cursor = [System.Windows.Forms.Cursors]::Hand
    if ($Primary) { $b.Font = $FontButtonPrimary }
    $b.Tag = @{ Primary = [bool]$Primary; Selected = $false; Hover = $false; Down = $false }

    $b.Add_MouseEnter({ $this.Tag.Hover = $true; $this.Invalidate() })
    $b.Add_MouseLeave({ $this.Tag.Hover = $false; $this.Tag.Down = $false; $this.Invalidate() })
    $b.Add_MouseDown({ $this.Tag.Down = $true; $this.Invalidate() })
    $b.Add_MouseUp({ $this.Tag.Down = $false; $this.Invalidate() })
    $b.Add_EnabledChanged({ $this.Invalidate() })
    $b.Add_Paint({
        param($s, $e)
        $t = $s.Tag
        $accent = $t.Primary -or $t.Selected
        if (-not $s.Enabled) {
            $fill = $Theme.Header; $border = $Theme.Header; $fore = $Theme.Muted
        }
        elseif ($accent) {
            $fill = if ($t.Down) { $Theme.Accent } elseif ($t.Hover) { $Theme.AccentHov } else { $Theme.Accent }
            $border = $fill; $fore = [System.Drawing.Color]::White
        }
        else {
            $fill = if ($t.Down) { $Theme.Header } elseif ($t.Hover) { $Theme.Border } else { $Theme.Header }
            $border = $Theme.Border; $fore = $Theme.Text
        }
        Invoke-RoundedFill -G $e.Graphics -Control $s -Fill $fill -Border $border -Radius 8
        [System.Windows.Forms.TextRenderer]::DrawText($e.Graphics, $s.Text, $s.Font, $s.ClientRectangle, $fore,
            [System.Windows.Forms.TextFormatFlags]'HorizontalCenter, VerticalCenter, SingleLine, EndEllipsis')
    })
    return $b
}

function New-ThemedLabel {
    param([string]$Text, [int]$X, [int]$Y, [int]$W, [int]$H = 22, $Font = $FontLabel, $Color = $Theme.Muted)
    $l = New-Object System.Windows.Forms.Label
    $l.Text = $Text
    $l.Location = New-Object System.Drawing.Point($X, $Y)
    $l.Size = New-Object System.Drawing.Size($W, $H)
    $l.Font = $Font
    $l.ForeColor = $Color
    $l.BackColor = [System.Drawing.Color]::Transparent
    return $l
}

function New-ThemedTextBox {
    <#
      Rounded input: a painted host panel with a borderless TextBox inside.
      The host is added to -Parent; the TextBox is returned (host is in .Tag).
      Border turns accent while the field has focus.
    #>
    param([int]$X, [int]$Y, [int]$W, [int]$H = 34, [System.Windows.Forms.Control]$Parent = $form,
        [System.Windows.Forms.AnchorStyles]$Anchor = 'Top, Left')
    $host_ = New-Object System.Windows.Forms.Panel
    $host_.Location = New-Object System.Drawing.Point($X, $Y)
    $host_.Size = New-Object System.Drawing.Size($W, $H)
    $host_.BackColor = $Theme.Bg
    $host_.Anchor = $Anchor
    $host_.Cursor = [System.Windows.Forms.Cursors]::IBeam
    $host_.Tag = @{ Error = $false }

    $t = New-Object System.Windows.Forms.TextBox
    $t.BorderStyle = 'None'
    $t.BackColor = $Theme.Panel
    $t.ForeColor = $Theme.Text
    $t.Font = $FontNormal
    $t.Location = New-Object System.Drawing.Point(12, [int](($H - $t.Height) / 2))
    $t.Width = $W - 24
    $t.Anchor = 'Left, Right'
    $t.Tag = $host_
    $host_.Controls.Add($t)

    $host_.Add_Paint({
        param($s, $e)
        $box = $s.Controls[0]
        $border = if ($box.Focused) { $Theme.Accent } elseif ($s.Tag.Error) { $Theme.Err } else { $Theme.Border }
        Invoke-RoundedFill -G $e.Graphics -Control $s -Fill $Theme.Panel -Border $border -Radius 8
    })
    $host_.Add_Resize({ $this.Invalidate() })
    $host_.Add_Click({ $this.Controls[0].Focus() })
    $t.Add_GotFocus({ $this.Tag.Invalidate() })
    $t.Add_LostFocus({ $this.Tag.Invalidate() })

    $Parent.Controls.Add($host_)
    return $t
}

function New-RoundedContainer {
    <# Rounded panel that hosts a grid or log (docked inside with padding). #>
    param([System.Windows.Forms.Control]$Child, [int]$X, [int]$Y, [int]$W, [int]$H,
        [System.Windows.Forms.AnchorStyles]$Anchor = 'Top, Left, Right')
    $c = New-Object System.Windows.Forms.Panel
    $c.Location = New-Object System.Drawing.Point($X, $Y)
    $c.Size = New-Object System.Drawing.Size($W, $H)
    $c.BackColor = $Theme.Bg
    $c.Padding = New-Object System.Windows.Forms.Padding(8)
    $c.Anchor = $Anchor
    $Child.Dock = 'Fill'
    $c.Controls.Add($Child)
    $c.Add_Paint({
        param($s, $e)
        Invoke-RoundedFill -G $e.Graphics -Control $s -Fill $Theme.Panel -Border $Theme.Border -Radius 10
    })
    $c.Add_Resize({ $this.Invalidate() })
    return $c
}

function Set-GridTheme {
    param([System.Windows.Forms.DataGridView]$Grid)
    $Grid.BackgroundColor = $Theme.Panel
    $Grid.BorderStyle = 'None'
    $Grid.GridColor = $Theme.Border
    $Grid.EnableHeadersVisualStyles = $false
    $Grid.CellBorderStyle = 'SingleHorizontal'
    $Grid.ColumnHeadersBorderStyle = 'None'
    $Grid.ColumnHeadersHeightSizeMode = 'DisableResizing'
    $Grid.ColumnHeadersHeight = 34
    $Grid.RowTemplate.Height = 28
    $Grid.RowHeadersVisible = $false
    $Grid.AllowUserToAddRows = $false
    $Grid.AllowUserToDeleteRows = $false
    $Grid.AllowUserToResizeRows = $false
    $Grid.SelectionMode = 'FullRowSelect'
    $Grid.AutoSizeColumnsMode = 'Fill'
    $h = $Grid.ColumnHeadersDefaultCellStyle
    $h.BackColor = $Theme.Panel; $h.ForeColor = $Theme.Muted; $h.Font = $FontLabel
    $h.SelectionBackColor = $Theme.Panel; $h.SelectionForeColor = $Theme.Muted
    $h.WrapMode = [System.Windows.Forms.DataGridViewTriState]::False   # headers always on one line
    $c = $Grid.DefaultCellStyle
    $c.BackColor = $Theme.Panel; $c.ForeColor = $Theme.Text; $c.Font = $FontSmall
    $c.SelectionBackColor = $Theme.Selection; $c.SelectionForeColor = $Theme.Text
    $Grid.AlternatingRowsDefaultCellStyle.BackColor = $Theme.PanelAlt
}

function Show-AppFetchRDialog {
    <# Dark replacement for MessageBox. Returns 'Yes', 'No' or 'OK'. #>
    param(
        [string]$Title,
        [string]$Message,
        [ValidateSet('OK', 'YesNo')][string]$Buttons = 'OK',
        [ValidateSet('Info', 'Question', 'Warning', 'Error')][string]$Kind = 'Info',
        [string]$YesText = 'Yes',
        [string]$NoText = 'No'
    )
    $stripe = switch ($Kind) { 'Error' { $Theme.Err } 'Warning' { $Theme.Warn } default { $Theme.Accent } }

    $dlg = New-Object System.Windows.Forms.Form
    $dlg.Text = $AppTitle
    $dlg.FormBorderStyle = 'FixedDialog'
    $dlg.MaximizeBox = $false; $dlg.MinimizeBox = $false
    $dlg.StartPosition = 'CenterScreen'
    $dlg.BackColor = $Theme.Bg
    $dlg.Font = $FontNormal
    $dlg.TopMost = $true
    Set-DarkTitleBar $dlg

    $bar = New-Object System.Windows.Forms.Panel
    $bar.BackColor = $stripe
    $bar.Location = New-Object System.Drawing.Point(24, 22)

    $lblTitle = New-ThemedLabel -Text $Title -X 40 -Y 18 -W 470 -H 30 -Font $FontSection -Color $Theme.Text
    $lblMsg = New-ThemedLabel -Text $Message -X 42 -Y 52 -W 470 -H 20 -Font $FontNormal -Color $Theme.Text
    $msgHeight = $lblMsg.GetPreferredSize((New-Object System.Drawing.Size(470, 0))).Height
    $lblMsg.Size = New-Object System.Drawing.Size(470, $msgHeight)
    $bar.Size = New-Object System.Drawing.Size(4, ($msgHeight + 34))

    $btnY = 52 + $msgHeight + 28
    $dlg.ClientSize = New-Object System.Drawing.Size(540, ($btnY + 56))
    $dlg.Controls.AddRange(@($bar, $lblTitle, $lblMsg))

    if ($Buttons -eq 'YesNo') {
        $no = New-ThemedButton -Text $NoText -X 168 -Y $btnY -W 170 -H 34
        $no.DialogResult = 'No'
        $yes = New-ThemedButton -Text $YesText -X 348 -Y $btnY -W 170 -H 34 -Primary
        $yes.DialogResult = 'Yes'
        $dlg.Controls.AddRange(@($no, $yes))
        $dlg.AcceptButton = $yes; $dlg.CancelButton = $no
    }
    else {
        $ok = New-ThemedButton -Text 'OK' -X 348 -Y $btnY -W 170 -H 34 -Primary
        $ok.DialogResult = 'OK'
        $dlg.Controls.Add($ok)
        $dlg.AcceptButton = $ok; $dlg.CancelButton = $ok
    }
    $result = $dlg.ShowDialog()
    $dlg.Dispose()
    return [string]$result
}

function Stop-AppFetchR {
    param([string]$Message)
    [void](Show-AppFetchRDialog -Title 'Cannot continue' -Message $Message -Kind Error)
    exit 1
}

# ---------------------------------------------------------------------------
# Required modules: check, offer to install if missing, continue if present
# ---------------------------------------------------------------------------
$requiredModules = [ordered]@{
    'Microsoft.WinGet.Client' = 'searches the winget catalog'
    'powershell-yaml'         = 'reads the winget manifests'
}
foreach ($moduleName in $requiredModules.Keys) {
    if (Get-Module -ListAvailable -Name $moduleName) {
        Write-Host "Module $moduleName present." -ForegroundColor Green
    }
    else {
        Write-Host "Module $moduleName not found." -ForegroundColor Yellow
        $answer = Show-AppFetchRDialog -Title 'Module missing' -Kind Question -Buttons YesNo -YesText 'Install' -NoText 'Exit' -Message (
            "PowerShell module '$moduleName' is not installed. It $($requiredModules[$moduleName]).`r`n`r`n" +
            'Install it now from PSGallery for the current user?')
        if ($answer -ne 'Yes') { Stop-AppFetchR "'$moduleName' is required. Exiting without changes." }
        try {
            Write-Host "Installing $moduleName for current user..." -ForegroundColor Yellow
            Install-Module -Name $moduleName -Scope CurrentUser -Force -AllowClobber -Repository PSGallery
        }
        catch { Stop-AppFetchR "Installing '$moduleName' failed:`r`n`r`n$($_.Exception.Message)" }
    }
    Import-Module $moduleName
}

# DeployR.Utility is located and validated in the UI (field + auto-discovery), not here.

# ---------------------------------------------------------------------------
# winget itself: must exist and be 1.8+ (needed for "winget download")
# ---------------------------------------------------------------------------
function Get-WinGetState {
    <#
      Returns @{ State = 'OK' | 'Old' | 'Missing' | 'Broken'; Version; Error }
      'Broken' = the winget.exe alias exists but Windows cannot start it, e.g.
      "No applicable app licenses found" (App Installer not registered/licensed for this user -
      common on Windows Server and new user profiles). Never throws.
    #>
    if (-not (Get-Command winget.exe -ErrorAction SilentlyContinue)) {
        return @{ State = 'Missing'; Version = $null; Error = $null }
    }
    try {
        $raw = (& winget.exe --version 2>$null | Out-String).Trim()     # e.g. "v1.9.25200"
    }
    catch {
        # Drop PowerShell's "At line:..." position suffix - only the Windows reason is useful here
        $msg = ($_.Exception.Message -replace '(?s)\s*At (line:\d+|[A-Za-z]:\\|\\\\).*$', '').Trim()
        return @{ State = 'Broken'; Version = $null; Error = $msg }
    }
    if ($raw -match 'v?(\d+\.\d+(\.\d+)?)') {
        $ver = [version]$Matches[1]
        $state = if ($ver -ge [version]'1.8') { 'OK' } else { 'Old' }
        return @{ State = $state; Version = $ver; Error = $null }
    }
    return @{ State = 'Broken'; Version = $null; Error = "Unexpected output from 'winget --version': $raw" }
}

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
    [Security.Principal.WindowsBuiltInRole]::Administrator)
# Windows Server needs a different fix than Windows 10/11 (no Microsoft Store to license App Installer)
$os = try { Get-CimInstance Win32_OperatingSystem -ErrorAction Stop } catch { $null }
$isServer = $os -and $os.ProductType -ne 1
$osName = if ($os) { "$($os.Caption) (build $($os.BuildNumber))" } else { 'Windows' }
$serverFix = (
    "Windows Server ($osName) has no Microsoft Store, so App Installer must be provisioned with its licence.`r`n" +
    "As administrator, download from github.com/microsoft/winget-cli/releases (latest):`r`n" +
    "  - Microsoft.DesktopAppInstaller_8wekyb3d8bbwe.msixbundle`r`n" +
    "  - <id>_License1.xml`r`n" +
    "  - DesktopAppInstaller_Dependencies.zip (extract; use the x64 .appx files)`r`n" +
    "then run:`r`n" +
    "  Add-AppxProvisionedPackage -Online -PackagePath <msixbundle> -LicensePath <License1.xml> -DependencyPackagePath <x64 .appx files>`r`n" +
    "Sign out and in again afterwards. Note: winget on Server 2022 is not officially supported by Microsoft; " +
    "Server Core is not supported at all. Running AppFetchR on a Windows 10/11 admin machine avoids this.")
$clientFix = (
    "Manual fix (Windows 10/11, as the affected user):`r`n" +
    "  Add-AppxPackage -RegisterByFamilyName -MainPackage Microsoft.DesktopAppInstaller_8wekyb3d8bbwe`r`n" +
    "or update 'App Installer' from the Microsoft Store.")
$manualWinGetFix = if ($isServer) { $serverFix } else { $clientFix }

function Install-WinGetOnServer {
    <#
      Automates the Windows Server procedure (Server 2022 etc., no Microsoft Store):
        1. reads the latest winget release from the GitHub API (microsoft/winget-cli)
        2. downloads the App Installer .msixbundle, its *_License1.xml and DesktopAppInstaller_Dependencies.zip
        3. verifies each download against the SHA256 digest GitHub publishes (when available)
        4. provisions App Installer machine-wide with its licence and the x64/arm64 dependencies
           (Add-AppxProvisionedPackage -Online ... -LicensePath ... -DependencyPackagePath ...)
        5. registers it for the current user so winget works without signing out
      Requires administrator. Throws with a readable message on failure.
    #>
    $headers = @{ 'User-Agent' = 'DeployR-AppFetchR'; 'Accept' = 'application/vnd.github+json' }
    Write-Host 'Reading the latest winget release from GitHub...' -ForegroundColor Yellow
    $release = Invoke-RestMethod -Uri 'https://api.github.com/repos/microsoft/winget-cli/releases/latest' -Headers $headers -ErrorAction Stop

    $pick = {
        param([string]$Pattern, [string]$What)
        $asset = @($release.assets | Where-Object { $_.name -match $Pattern }) | Select-Object -First 1
        if (-not $asset) { throw "The latest winget release ($($release.tag_name)) has no $What file." }
        return $asset
    }
    $bundleAsset = & $pick '^Microsoft\.DesktopAppInstaller_8wekyb3d8bbwe\.msixbundle$' 'App Installer .msixbundle'
    $licenseAsset = & $pick '_License1\.xml$' 'licence (*_License1.xml)'
    $depsAsset = @($release.assets | Where-Object { $_.name -match '^DesktopAppInstaller_Dependencies\.zip$' }) | Select-Object -First 1

    $work = Join-Path $env:TEMP "AppFetchR-winget\$($release.tag_name)"
    New-Item -ItemType Directory -Path $work -Force | Out-Null

    $download = {
        param($Asset)
        $target = Join-Path $work $Asset.name
        Write-Host "  Downloading $($Asset.name)..." -ForegroundColor Gray
        Invoke-WebRequest -Uri $Asset.browser_download_url -OutFile $target -Headers @{ 'User-Agent' = 'DeployR-AppFetchR' } -ErrorAction Stop
        if ($Asset.digest -and $Asset.digest -match '^sha256:(?<h>[0-9a-fA-F]{64})$') {
            $actual = (Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash
            if ($actual -ne $Matches.h) { throw "SHA256 mismatch for $($Asset.name) - download rejected." }
            Write-Host "    SHA256 verified" -ForegroundColor Gray
        }
        return $target
    }
    $bundlePath = & $download $bundleAsset
    $licensePath = & $download $licenseAsset

    $depPaths = @()
    if ($depsAsset) {
        $zip = & $download $depsAsset
        $depDir = Join-Path $work 'dependencies'
        Expand-Archive -LiteralPath $zip -DestinationPath $depDir -Force
        $cpu = if ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64') { 'arm64' } else { 'x64' }
        $depPaths = @(Get-ChildItem -LiteralPath $depDir -Recurse -File |
            Where-Object { $_.Extension -in '.appx', '.msix' -and $_.FullName -match "[\\/]$cpu[\\/]" } |
            Select-Object -ExpandProperty FullName)
        Write-Host "  $($depPaths.Count) dependency package(s) for $cpu" -ForegroundColor Gray
    }
    else {
        Write-Host '  Release has no dependencies zip - provisioning without explicit dependencies.' -ForegroundColor Yellow
    }

    Write-Host "Provisioning App Installer $($release.tag_name) for all users..." -ForegroundColor Yellow
    $provision = @{ Online = $true; PackagePath = $bundlePath; LicensePath = $licensePath; ErrorAction = 'Stop' }
    if ($depPaths.Count) { $provision.DependencyPackagePath = $depPaths }
    Add-AppxProvisionedPackage @provision | Out-Null

    # Make it usable in this session for the current user (otherwise only after the next sign-in)
    try { Add-AppxPackage -RegisterByFamilyName -MainPackage Microsoft.DesktopAppInstaller_8wekyb3d8bbwe -ErrorAction Stop }
    catch { Write-Host "  Registration for the current user deferred to next sign-in: $($_.Exception.Message)" -ForegroundColor Yellow }
}

function Restart-AppFetchRElevated {
    # Relaunch this script in an elevated PowerShell 7 window, then exit this instance
    $pwshPath = (Get-Process -Id $PID).Path
    Start-Process -FilePath $pwshPath -Verb RunAs -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"")
    exit 0
}

$winget = Get-WinGetState
if ($winget.State -eq 'OK') {
    Write-Host "winget $($winget.Version) present." -ForegroundColor Green
}
elseif ($isServer) {
    # --- Windows Server: automated licence provisioning (the manual procedure, scripted) ---
    $reason = switch ($winget.State) {
        'Missing' { 'winget is not installed.' }
        'Old' { "winget $($winget.Version) is installed, but 1.8 or newer is required." }
        default { "winget is installed, but Windows refuses to start it:`r`n$($winget.Error)" }
    }
    Write-Host $reason -ForegroundColor Yellow
    $intro = "$reason`r`n`r`n$osName has no Microsoft Store, so App Installer (winget) must be provisioned with its licence. " +
    "AppFetchR can do this automatically: it downloads the latest App Installer, its licence and dependencies from " +
    "github.com/microsoft/winget-cli/releases, verifies them and provisions them for all users on this server.`r`n`r`n" +
    'Note: Microsoft does not officially support winget on Windows Server 2022. Server Core is not supported.'
    if (-not $isAdmin) {
        $answer = Show-AppFetchRDialog -Title 'winget needs setting up' -Kind Warning -Buttons YesNo `
            -YesText 'Restart as admin' -NoText 'Exit' -Message ($intro + "`r`n`r`nThis needs administrator rights once. Restart AppFetchR as administrator?")
        if ($answer -eq 'Yes') {
            try { Restart-AppFetchRElevated } catch { Stop-AppFetchR "Could not restart as administrator:`r`n$($_.Exception.Message)`r`n`r`n$manualWinGetFix" }
        }
        Stop-AppFetchR "winget 1.8+ is required. Exiting without changes.`r`n`r`n$manualWinGetFix"
    }
    $answer = Show-AppFetchRDialog -Title 'winget needs setting up' -Kind Warning -Buttons YesNo `
        -YesText 'Install winget' -NoText 'Exit' -Message ($intro + "`r`n`r`nThis changes the server (machine-wide app provisioning). Continue?")
    if ($answer -ne 'Yes') { Stop-AppFetchR "winget 1.8+ is required. Exiting without changes.`r`n`r`n$manualWinGetFix" }
    try { Install-WinGetOnServer }
    catch { Stop-AppFetchR "Automatic winget setup failed:`r`n$($_.Exception.Message)`r`n`r`n$manualWinGetFix" }

    $winget = Get-WinGetState
    if ($winget.State -ne 'OK') {
        Stop-AppFetchR ("App Installer was provisioned, but winget does not start in this session yet:`r`n" +
            "$($winget.Error)`r`n`r`nSign out and back in (or restart the server), then start AppFetchR again.")
    }
    Write-Host "winget $($winget.Version) ready." -ForegroundColor Green
}
else {
    # --- Windows 10/11: Repair-WinGetPackageManager ---
    switch ($winget.State) {
        'Missing' { $title = 'winget missing'; $state = 'winget is not installed.' }
        'Old' { $title = 'winget outdated'; $state = "winget $($winget.Version) is installed, but 1.8 or newer is required." }
        'Broken' {
            $title = 'winget cannot start'
            $state = "winget is installed, but Windows refuses to start it:`r`n$($winget.Error)`r`n`r`n" +
            'This usually means App Installer is not registered for this user (common on new user profiles).'
        }
    }
    Write-Host $state -ForegroundColor Yellow
    $scopeNote = if ($isAdmin) { 'for all users (running as administrator).' } else { 'for the current user. Run PowerShell as administrator to repair it for all users.' }
    $answer = Show-AppFetchRDialog -Title $title -Kind Warning -Buttons YesNo -YesText 'Install / repair' -NoText 'Exit' -Message (
        "$state`r`n`r`nTry to install/repair it now with Repair-WinGetPackageManager -Latest?`r`n" +
        "This downloads the latest winget from Microsoft and installs it $scopeNote")
    if ($answer -ne 'Yes') { Stop-AppFetchR "winget 1.8+ is required. Exiting without changes.`r`n`r`n$manualWinGetFix" }
    try {
        Write-Host 'Installing/repairing winget...' -ForegroundColor Yellow
        if ($isAdmin) { Repair-WinGetPackageManager -Latest -Force -AllUsers }
        else { Repair-WinGetPackageManager -Latest -Force }
    }
    catch { Stop-AppFetchR "winget install/repair failed:`r`n$($_.Exception.Message)`r`n`r`n$manualWinGetFix" }

    $winget = Get-WinGetState
    if ($winget.State -ne 'OK') {
        $detail = if ($winget.Error) { $winget.Error } elseif ($winget.Version) { "Version $($winget.Version) is still older than 1.8." } else { 'winget.exe was not found.' }
        Stop-AppFetchR "winget is still not usable after the repair:`r`n$detail`r`n`r`nRestart PowerShell (or sign out and in) and try again.`r`n`r`n$manualWinGetFix"
    }
    Write-Host "winget $($winget.Version) ready." -ForegroundColor Green
}

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------
function Get-ManifestValue {
    # Installer-level value wins over root-level value (winget manifest inheritance)
    param($Installer, $Manifest, [string]$Key)
    if ($Installer -and $Installer.ContainsKey($Key) -and $Installer[$Key]) { return $Installer[$Key] }
    if ($Manifest.ContainsKey($Key) -and $Manifest[$Key]) { return $Manifest[$Key] }
    return $null
}

function Get-SilentInstallCommand {
    <#
      Returns @{ Command = '...'; Reason = '...' }. Command is $null when the installer
      cannot be installed silently in a predictable way.
    #>
    param([string]$InstallerType, $Switches, [string]$FileName)

    $silent = $null
    $custom = $null
    if ($Switches) {
        if ($Switches.ContainsKey('Silent')) { $silent = $Switches['Silent'] }
        if ($Switches.ContainsKey('Custom')) { $custom = $Switches['Custom'] }
    }

    switch ($InstallerType.ToLowerInvariant()) {
        { $_ -in 'msi', 'wix' } {
            $sw = if ($silent) { $silent } else { '/qn' }
            # winget's Silent switch for msi/wix often already contains /norestart - don't add it twice
            $cmd = "msiexec.exe /i `"$FileName`" $sw"
            if ($sw -notmatch '(?i)(^|\s)/norestart(\s|$)') { $cmd += ' /norestart' }
        }
        'inno' {
            $sw = if ($silent) { $silent } else { '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /SP-' }
            $cmd = "`"$FileName`" $sw"
        }
        'nullsoft' {
            $sw = if ($silent) { $silent } else { '/S' }
            $cmd = "`"$FileName`" $sw"
        }
        'burn' {
            $sw = if ($silent) { $silent } else { '/quiet /norestart' }
            $cmd = "`"$FileName`" $sw"
        }
        'exe' {
            if (-not $silent) {
                return @{ Command = $null; Reason = 'EXE without a Silent switch in the manifest' }
            }
            $cmd = "`"$FileName`" $silent"
        }
        default {
            return @{ Command = $null; Reason = "Installer type '$InstallerType' not supported automatically" }
        }
    }

    if ($custom) { $cmd = "$cmd $custom" }
    return @{ Command = $cmd.Trim(); Reason = $null }
}

function Get-DeployRAppInfo {
    <#
      Builds the DeployR display name and descriptions from the downloaded winget manifest
      (language-independent, always available after download).
        DisplayName        : "<Name> <arch> [<locale>] <version>"   e.g. "7-Zip x64 26.06", "Foo x64 de-DE 1.0"
                             (arch omitted when neutral; locale only when a language-specific installer was used)
        ItemDescription    : short description + publisher + licence + homepage + winget Id (max 500 chars)
        VersionDescription : "<DisplayName> - <installer type> installer, imported from winget"
    #>
    param([string]$Name, [string]$Version, [string]$Id, $Manifest, $Installer, [string]$InstallerType, [string]$Locale)
    $clean = { param($t) if ($t) { ([string]$t -replace '\s+', ' ').Trim() } else { '' } }

    $arch = & $clean (Get-ManifestValue -Installer $Installer -Manifest $Manifest -Key 'Architecture')
    $archLabel = if ($arch -and $arch -ne 'neutral') { $arch } else { '' }
    $displayName = (@($Name, $archLabel, $Locale, $Version) | Where-Object { $_ }) -join ' '

    $summary = & $clean (Get-ManifestValue -Installer $null -Manifest $Manifest -Key 'ShortDescription')
    if (-not $summary) { $summary = & $clean (Get-ManifestValue -Installer $null -Manifest $Manifest -Key 'Description') }
    $publisher = & $clean (Get-ManifestValue -Installer $null -Manifest $Manifest -Key 'Publisher')
    $license = & $clean (Get-ManifestValue -Installer $null -Manifest $Manifest -Key 'License')
    $homepage = & $clean (Get-ManifestValue -Installer $null -Manifest $Manifest -Key 'PackageUrl')
    if (-not $homepage) { $homepage = & $clean (Get-ManifestValue -Installer $null -Manifest $Manifest -Key 'PublisherUrl') }

    $parts = @()
    if ($summary) { $parts += $summary.TrimEnd('.') + '.' }
    if ($publisher) { $parts += "Publisher: $publisher." }
    if ($license) { $parts += "License: $license." }
    if ($homepage) { $parts += "Homepage: $homepage" }
    $parts += "Source: winget $Id"
    $itemDescription = $parts -join ' '
    if ($itemDescription.Length -gt 500) { $itemDescription = $itemDescription.Substring(0, 497) + '...' }

    $typeText = if ($InstallerType) { "$InstallerType installer" } else { 'installer' }
    return @{
        Arch               = $arch
        DisplayName        = $displayName
        ItemDescription    = $itemDescription
        VersionDescription = "$displayName - $typeText, imported from winget"
    }
}

function Get-SafeFolderName {
    # Strip characters Windows does not allow in folder names; no trailing dots/spaces
    param([string]$Name)
    $invalid = [System.IO.Path]::GetInvalidFileNameChars()
    $clean = -join ($Name.ToCharArray() | ForEach-Object { if ($invalid -contains $_) { '_' } else { $_ } })
    $clean = $clean.Trim().TrimEnd('.', ' ')
    if (-not $clean) { $clean = 'Unnamed' }
    return $clean
}

function Get-TargetFolder {
    # <root>\<App>\<Version>, or <root>\<App>\<Version>_<locale> when a language is selected
    param([string]$Root, [string]$AppName, [string]$Version, [string]$Locale)
    $leaf = if ($Locale) { "${Version}_$Locale" } else { $Version }
    return Join-Path (Join-Path $Root (Get-SafeFolderName $AppName)) (Get-SafeFolderName $leaf)
}


# ---------------------------------------------------------------------------
# Path validation - DeployR.Utility module and application source root
# ---------------------------------------------------------------------------
function Get-CleanPath {
    # Forgiving input: strips quotes/spaces, expands %VARS%, fixes slashes, drops trailing backslash
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path)) { return '' }
    $p = $Path.Trim().Trim('"', "'").Trim()
    $p = [Environment]::ExpandEnvironmentVariables($p)
    $p = $p -replace '/', '\'
    if ($p.Length -gt 3) { $p = $p.TrimEnd('\') }
    return $p
}

$RequiredDeployRCommands = @('Connect-DeployR', 'Get-DeployRContentItem', 'New-DeployRContentItem', 'New-DeployRContentItemVersion')

function Resolve-DeployRModule {
    <#
      Accepts the module folder, its parent (e.g. PSModules), or the .psd1/.psm1 file.
      Imports it and checks the cmdlets this tool needs exist.
      Returns @{ Ok; Path; Message }
    #>
    param([string]$InputPath)
    $p = Get-CleanPath $InputPath
    if (-not $p) {
        return @{ Ok = $false; Message = 'Point to the DeployR.Utility module folder (usually ...\DeployR\Client\PSModules\DeployR.Utility).' }
    }
    if (-not (Test-Path -LiteralPath $p)) {
        return @{ Ok = $false; Message = "Path not found: $p" }
    }

    $file = $null
    $item = Get-Item -LiteralPath $p
    if (-not $item.PSIsContainer) {
        if ($item.Name -match '^DeployR\.Utility\.ps[dm]1$') { $file = $item }
        else { return @{ Ok = $false; Message = 'That file is not the DeployR.Utility module. Select its folder or DeployR.Utility.psd1.' } }
    }
    else {
        foreach ($name in 'DeployR.Utility.psd1', 'DeployR.Utility.psm1') {
            foreach ($dir in @($p, (Join-Path $p 'DeployR.Utility'))) {
                $candidate = Join-Path $dir $name
                if (-not $file -and (Test-Path -LiteralPath $candidate -PathType Leaf)) { $file = Get-Item -LiteralPath $candidate }
            }
        }
        if (-not $file) {
            $file = Get-ChildItem -LiteralPath $p -Recurse -Depth 4 -File -ErrorAction SilentlyContinue |
                Where-Object { $_.Name -in 'DeployR.Utility.psd1', 'DeployR.Utility.psm1' } |
                Sort-Object { $_.Extension -ne '.psd1' } | Select-Object -First 1
        }
        if (-not $file) {
            return @{ Ok = $false; Message = "No DeployR.Utility module found in $p (searched 4 levels deep)." }
        }
    }

    try {
        $module = Import-Module -Name $file.FullName -Force -PassThru -Global -DisableNameChecking -ErrorAction Stop |
            Select-Object -First 1
    }
    catch {
        return @{ Ok = $false; Message = "Module found but failed to load: $($_.Exception.Message)" }
    }
    $missing = @($RequiredDeployRCommands | Where-Object { -not (Get-Command $_ -ErrorAction SilentlyContinue) })
    if ($missing.Count) {
        return @{ Ok = $false; Message = "Module loaded but is missing: $($missing -join ', '). Wrong or outdated DeployR version?" }
    }
    $ver = if ($module.Version) { [string]$module.Version } else { '' }
    return @{ Ok = $true; Path = $file.Directory.FullName; Version = $ver; Message = ("DeployR.Utility $ver".Trim() + ' - loaded') }
}

function Test-SourceRoot {
    <#
      Strict checks for the application source root.
      Returns @{ Ok; Path; Exists; Message }
    #>
    param([string]$InputPath)
    $p = Get-CleanPath $InputPath
    $fail = { param($m) return @{ Ok = $false; Message = $m } }

    if (-not $p) { return & $fail 'Enter the folder where application sources should be stored.' }
    $isDrive = $p -match '^[A-Za-z]:\\'
    $isUnc = $p -match '^\\\\[^\\]+\\[^\\]+'
    if (-not ($isDrive -or $isUnc)) {
        return & $fail 'Use a full path, e.g. D:\DeployR Source Files\Applications or \\server\share\Applications.'
    }
    if ($p.Substring(2) -match '[<>:"|?*]') {
        return & $fail 'Path contains a character Windows does not allow in folder names: < > : " | ? *'
    }
    try { $full = [System.IO.Path]::GetFullPath($p).TrimEnd('\') } catch { return & $fail "Not a valid path: $($_.Exception.Message)" }

    $root = [System.IO.Path]::GetPathRoot($full)
    if ($full -eq $root.TrimEnd('\')) {
        return & $fail "Don't use the root of a drive or share. Pick or create a subfolder, e.g. $($root.TrimEnd('\'))\DeployR Source Files\Applications"
    }
    foreach ($segment in $full.Substring($root.Length).Split('\', [System.StringSplitOptions]::RemoveEmptyEntries)) {
        if ($segment -match '^(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])(\..*)?$') { return & $fail "'$segment' is a reserved Windows name and cannot be used as a folder." }
        if ($segment -match '[\. ]$') { return & $fail "Folder names cannot end with a dot or space: '$segment'" }
    }
    if (-not (Test-Path -LiteralPath $root)) {
        return & $fail "Drive or share '$root' is not available on this machine."
    }
    foreach ($protected in @($env:windir, $env:ProgramFiles, ${env:ProgramFiles(x86)}, $env:ProgramData)) {
        if (-not $protected) { continue }
        $prot = $protected.TrimEnd('\')
        if ($full -eq $prot -or $full.StartsWith("$prot\", [System.StringComparison]::OrdinalIgnoreCase)) {
            return & $fail "That is inside a system folder ($prot). Use a dedicated folder instead."
        }
    }
    if ($full.Length -gt 150) {
        return & $fail "Path is too long ($($full.Length) characters). Keep it under 150 so <app>\<version>\<installer> stays within Windows path limits."
    }
    if (Test-Path -LiteralPath $full -PathType Leaf) {
        return & $fail 'That is a file, not a folder.'
    }
    if (Test-Path -LiteralPath $full -PathType Container) {
        # Write test: create and remove our own temporary file
        $probe = Join-Path $full ('.appfetchr-write-test-' + [guid]::NewGuid().ToString('N'))
        try {
            [System.IO.File]::WriteAllText($probe, 'test')
            Remove-Item -LiteralPath $probe -Force
        }
        catch { return & $fail "No write permission in this folder: $($_.Exception.Message)" }
        return @{ Ok = $true; Path = $full; Exists = $true; Message = 'Writable' }
    }
    return @{ Ok = $true; Path = $full; Exists = $false; Message = 'Does not exist yet - will be created on first import' }
}

# ---------------------------------------------------------------------------
# winget details (publisher, description, ...) via `winget show`
# ---------------------------------------------------------------------------
function ConvertFrom-WinGetShow {
    param([string]$Text)
    $d = @{ Ok = $false; Publisher = ''; Version = ''; Description = ''; Homepage = ''; License = ''; InstallerType = '' }
    if (-not $Text) { return $d }
    $current = $null
    foreach ($line in ($Text -split "`r?`n")) {
        if ($line -match '^(?<k>[A-Za-z][A-Za-z ]*?):\s*(?<v>.*)$') {
            $current = $Matches.k.Trim()
            $value = $Matches.v.Trim()
            switch ($current) {
                'Publisher' { if (-not $d.Publisher) { $d.Publisher = $value } }
                'Version' { if (-not $d.Version) { $d.Version = $value } }
                'Description' { if (-not $d.Description) { $d.Description = $value } }
                'Homepage' { if (-not $d.Homepage) { $d.Homepage = $value } }
                'License' { if (-not $d.License) { $d.License = $value } }
            }
        }
        elseif ($line -match '^\s+Installer Type:\s*(?<v>.+)$') {
            if (-not $d.InstallerType) { $d.InstallerType = $Matches.v.Trim() }
        }
        elseif ($current -eq 'Description' -and $line -match '^\s+\S') {
            $d.Description = ($d.Description + ' ' + $line.Trim()).Trim()
        }
    }
    $d.Ok = [bool]($d.Publisher -or $d.Version)
    return $d
}

function Get-SilentPrediction {
    param([string]$InstallerType)
    switch ($InstallerType.ToLowerInvariant()) {
        { $_ -in 'msi', 'wix', 'inno', 'nullsoft', 'burn' } { return @('Yes - automatic', $Theme.Ok) }
        'exe' { return @('Only if manifest has a Silent switch', $Theme.Warn) }
        '' { return @('Unknown', $Theme.Muted) }
        default { return @("No - manual ($InstallerType)", $Theme.Err) }
    }
}

# ---------------------------------------------------------------------------
# Slim custom scrollbar for DataGridViews (native scrollbars hidden)
# ---------------------------------------------------------------------------
function Get-ScrollMetrics {
    param([System.Windows.Forms.DataGridView]$Grid, [int]$TrackHeight)
    $total = $Grid.RowCount
    if ($total -eq 0 -or $TrackHeight -le 0) { return $null }
    $visible = [Math]::Max(1, $Grid.DisplayedRowCount($false))
    if ($total -le $visible) { return $null }
    $max = $total - $visible
    $first = [Math]::Min([Math]::Max(0, $Grid.FirstDisplayedScrollingRowIndex), $max)
    $thumbH = [Math]::Max(28, [int]($TrackHeight * $visible / $total))
    $thumbY = [int](($TrackHeight - $thumbH) * $first / $max)
    return @{ Max = $max; ThumbH = $thumbH; ThumbY = $thumbY; Track = $TrackHeight }
}

function Set-GridFirstRow {
    param([System.Windows.Forms.DataGridView]$Grid, [int]$Index)
    if ($Grid.RowCount -eq 0) { return }
    $m = Get-ScrollMetrics -Grid $Grid -TrackHeight $Grid.Tag.Bar.Height
    $max = if ($m) { $m.Max } else { 0 }
    $Index = [Math]::Min([Math]::Max(0, $Index), $max)
    try { $Grid.FirstDisplayedScrollingRowIndex = $Index } catch {}
    $Grid.Tag.Bar.Invalidate()
}

function Add-SlimScrollBar {
    param([System.Windows.Forms.DataGridView]$Grid)
    $Grid.ScrollBars = 'None'
    $bar = New-Object System.Windows.Forms.Panel
    $bar.Dock = 'Right'
    $bar.Width = 12
    $bar.BackColor = $Theme.Panel
    $bar.Tag = @{ Grid = $Grid; Drag = $false; Offset = 0; Hover = $false }
    $Grid.Tag = @{ Bar = $bar }
    $Grid.Parent.Controls.Add($bar)
    $Grid.BringToFront()

    $bar.Add_Paint({
        param($s, $e)
        $g = $e.Graphics
        $g.Clear($Theme.Panel)
        $m = Get-ScrollMetrics -Grid $s.Tag.Grid -TrackHeight $s.Height
        if (-not $m) { return }
        $g.SmoothingMode = 'AntiAlias'
        $color = if ($s.Tag.Drag -or $s.Tag.Hover) { $Theme.Muted } else { $Theme.Border }
        $rect = New-Object System.Drawing.RectangleF(4, ($m.ThumbY + 1), 6, ($m.ThumbH - 2))
        $path = New-RoundedPath -Rect $rect -Radius 3
        $brush = New-Object System.Drawing.SolidBrush($color)
        $g.FillPath($brush, $path)
        $brush.Dispose(); $path.Dispose()
    })
    $bar.Add_MouseEnter({ $this.Tag.Hover = $true; $this.Invalidate() })
    $bar.Add_MouseLeave({ $this.Tag.Hover = $false; $this.Invalidate() })
    $bar.Add_MouseDown({
        param($s, $e)
        $m = Get-ScrollMetrics -Grid $s.Tag.Grid -TrackHeight $s.Height
        if (-not $m) { return }
        if ($e.Y -ge $m.ThumbY -and $e.Y -le ($m.ThumbY + $m.ThumbH)) {
            $s.Tag.Offset = $e.Y - $m.ThumbY
        }
        else {
            # Click on the track: jump there and keep dragging from the thumb centre
            $s.Tag.Offset = [int]($m.ThumbH / 2)
            $ratio = ($e.Y - $s.Tag.Offset) / [Math]::Max(1, ($m.Track - $m.ThumbH))
            Set-GridFirstRow -Grid $s.Tag.Grid -Index ([int][Math]::Round($ratio * $m.Max))
        }
        $s.Tag.Drag = $true
        $s.Invalidate()
    })
    $bar.Add_MouseMove({
        param($s, $e)
        if (-not $s.Tag.Drag) { return }
        $m = Get-ScrollMetrics -Grid $s.Tag.Grid -TrackHeight $s.Height
        if (-not $m) { return }
        $ratio = ($e.Y - $s.Tag.Offset) / [Math]::Max(1, ($m.Track - $m.ThumbH))
        Set-GridFirstRow -Grid $s.Tag.Grid -Index ([int][Math]::Round($ratio * $m.Max))
    })
    $bar.Add_MouseUp({ $this.Tag.Drag = $false; $this.Invalidate() })

    $Grid.Add_MouseWheel({
        param($s, $e)
        if ($e -is [System.Windows.Forms.HandledMouseEventArgs]) { $e.Handled = $true }
        $step = if ($e.Delta -gt 0) { -3 } else { 3 }
        Set-GridFirstRow -Grid $s -Index ($s.FirstDisplayedScrollingRowIndex + $step)
    })
    foreach ($evt in 'Scroll', 'RowsAdded', 'RowsRemoved', 'Resize', 'SelectionChanged') {
        $Grid."Add_$evt"({ $this.Tag.Bar.Invalidate() })
    }
    $bar.Add_Resize({ $this.Invalidate() })
}

# ---------------------------------------------------------------------------
# Settings (only validated values are saved)
# ---------------------------------------------------------------------------
$settings = @{ SourceRoot = ''; DeployRModulePath = ''; Architecture = 'x64' }
if (Test-Path -LiteralPath $SettingsPath) {
    try {
        $saved = Get-Content -LiteralPath $SettingsPath -Raw | ConvertFrom-Json -AsHashtable
        foreach ($k in @($saved.Keys)) { if ($saved[$k]) { $settings[$k] = [string]$saved[$k] } }
    }
    catch { Write-Host 'Settings file unreadable, using defaults.' -ForegroundColor Yellow }
}
$script:ValidModulePath = $null
$script:ValidRoot = $null

function Save-Settings {
    try {
        New-Item -ItemType Directory -Path (Split-Path $SettingsPath) -Force | Out-Null
        $data = @{
            SourceRoot        = if ($script:ValidRoot) { $script:ValidRoot } else { $settings.SourceRoot }
            DeployRModulePath = if ($script:ValidModulePath) { $script:ValidModulePath } else { $settings.DeployRModulePath }
            Architecture      = $script:Arch
        }
        $data | ConvertTo-Json | Set-Content -LiteralPath $SettingsPath -Encoding UTF8
    }
    catch {}
}

# ---------------------------------------------------------------------------
# UI
# ---------------------------------------------------------------------------
$form = New-Object System.Windows.Forms.Form
$form.Text = $AppTitle
$form.ClientSize = New-Object System.Drawing.Size(1100, 850)
$form.MinimumSize = New-Object System.Drawing.Size(1020, 894)
$form.StartPosition = 'CenterScreen'
$form.BackColor = $Theme.Bg
$form.ForeColor = $Theme.Text
$form.Font = $FontNormal
$form.KeyPreview = $true
Set-DarkTitleBar $form

$anchorTLR = [System.Windows.Forms.AnchorStyles]'Top, Left, Right'
$anchorTR = [System.Windows.Forms.AnchorStyles]'Top, Right'
$anchorTL = [System.Windows.Forms.AnchorStyles]'Top, Left'
$anchorAll = [System.Windows.Forms.AnchorStyles]'Top, Bottom, Left, Right'
$Dot = [string][char]0x25CF     # status dot

function Set-FieldState {
    # Short status line under a field: coloured dot + message; red border on the field when invalid
    param([System.Windows.Forms.TextBox]$Box, [System.Windows.Forms.Label]$StatusLabel, [bool]$Ok, [string]$Message, [switch]$Info)
    $Box.Tag.Tag.Error = -not $Ok
    $Box.Tag.Invalidate()
    $StatusLabel.Text = "$Dot  $Message"
    $StatusLabel.ForeColor = if (-not $Ok) { $Theme.Err } elseif ($Info) { $Theme.Warn } else { $Theme.Ok }
}

function Set-GridHint {
    # Empty-state text drawn in the middle of an empty grid
    param([System.Windows.Forms.DataGridView]$Grid, [string]$Text)
    $Grid.Tag.Hint = $Text
    $Grid.Invalidate()
}

function Add-EmptyHint {
    param([System.Windows.Forms.DataGridView]$Grid, [string]$Text)
    $Grid.Tag.Hint = $Text
    $Grid.Add_Paint({
        param($s, $e)
        if ($s.RowCount -gt 0 -or -not $s.Tag.Hint) { return }
        $top = if ($s.ColumnHeadersVisible) { $s.ColumnHeadersHeight } else { 0 }
        $rect = New-Object System.Drawing.Rectangle(0, $top, $s.ClientSize.Width, ($s.ClientSize.Height - $top))
        if ($s.Tag.Loading) {
            # Spinner: grey ring + rotating accent arc, hint text underneath
            $g = $e.Graphics
            $g.SmoothingMode = 'AntiAlias'
            $r = 14
            $cx = $rect.X + $rect.Width / 2
            $cy = $rect.Y + $rect.Height / 2 - 14
            $ring = New-Object System.Drawing.RectangleF(($cx - $r), ($cy - $r), ($r * 2), ($r * 2))
            $pen = New-Object System.Drawing.Pen($Theme.Border, 3)
            $g.DrawEllipse($pen, $ring); $pen.Dispose()
            $pen = New-Object System.Drawing.Pen($Theme.Accent, 3)
            $pen.StartCap = 'Round'; $pen.EndCap = 'Round'
            $g.DrawArc($pen, $ring, [float]$s.Tag.Angle, [float]100); $pen.Dispose()
            $textRect = New-Object System.Drawing.Rectangle(0, [int]($cy + $r + 10), $s.ClientSize.Width, 24)
            [System.Windows.Forms.TextRenderer]::DrawText($g, $s.Tag.Hint, $FontNormal, $textRect, $Theme.Muted,
                [System.Windows.Forms.TextFormatFlags]'HorizontalCenter, Top, SingleLine, EndEllipsis')
            return
        }
        [System.Windows.Forms.TextRenderer]::DrawText($e.Graphics, $s.Tag.Hint, $FontNormal, $rect, $Theme.Muted,
            [System.Windows.Forms.TextFormatFlags]'HorizontalCenter, VerticalCenter, WordBreak')
    })
    $Grid.Add_RowsAdded({ $this.Invalidate() })
    $Grid.Add_RowsRemoved({ $this.Invalidate() })
    $Grid.Add_Resize({ $this.Invalidate() })      # full repaint, otherwise the old hint stays visible
}

# --- Header ---
$accentBar = New-Object System.Windows.Forms.Panel
$accentBar.BackColor = $Theme.Accent
$accentBar.Location = New-Object System.Drawing.Point(28, 22)
$accentBar.Size = New-Object System.Drawing.Size(4, 52)
$form.Controls.Add($accentBar)
$form.Controls.Add((New-ThemedLabel -Text $AppTitle -X 42 -Y 16 -W 600 -H 36 -Font $FontTitle -Color $Theme.Text))
$form.Controls.Add((New-ThemedLabel -Text $AppSubtitle -X 44 -Y 52 -W 600 -H 22 -Font $FontNormal -Color $Theme.Muted))

# --- Header right: passcode (+ show/hide, Connect) ---
$labelPass = New-ThemedLabel -Text 'DEPLOYR PASSCODE' -X 702 -Y 14 -W 250
$labelPass.Anchor = $anchorTR
$form.Controls.Add($labelPass)
$textPass = New-ThemedTextBox -X 702 -Y 36 -W 250 -Anchor $anchorTR
$textPass.UseSystemPasswordChar = $true
$textPass.Width -= 30
$eye = New-Object System.Windows.Forms.Label
$eye.Text = [string][char]0xE890        # Segoe MDL2 Assets "View" (eye)
$eye.Font = New-Object System.Drawing.Font('Segoe MDL2 Assets', 11)
$eye.ForeColor = $Theme.Muted
$eye.BackColor = $Theme.Panel
$eye.TextAlign = 'MiddleCenter'
$eye.Size = New-Object System.Drawing.Size(26, 22)
$eye.Location = New-Object System.Drawing.Point(218, 6)
$eye.Cursor = [System.Windows.Forms.Cursors]::Hand
$textPass.Tag.Controls.Add($eye)
$eye.Add_Click({
    $textPass.UseSystemPasswordChar = -not $textPass.UseSystemPasswordChar
    $eye.ForeColor = if ($textPass.UseSystemPasswordChar) { $Theme.Muted } else { $Theme.Accent }
    $textPass.Focus()
})

$buttonConnect = New-ThemedButton -Text 'Connect' -X 962 -Y 36 -W 110
$buttonConnect.Anchor = $anchorTR
$form.Controls.Add($buttonConnect)
$labelConn = New-ThemedLabel -Text "$Dot  Not connected - enter the passcode and click Connect" -X 704 -Y 74 -W 368 -H 18 -Font $FontSmall -Color $Theme.Muted
$labelConn.Anchor = $anchorTR
$labelConn.AutoEllipsis = $true
$form.Controls.Add($labelConn)

# Architecture: one joined segmented control (custom-drawn)
$labelArch = New-ThemedLabel -Text 'ARCHITECTURE' -X 738 -Y 146 -W 334
$labelArch.Anchor = $anchorTR
$form.Controls.Add($labelArch)
$script:Arch = if ($settings.Architecture -in 'x64', 'x86', 'arm64') { $settings.Architecture } else { 'x64' }
# Three separate rounded buttons inside a transparent row container
# (the container moves with the search row and disables all three during an import)
$archControl = New-Object System.Windows.Forms.Panel
$archControl.Location = New-Object System.Drawing.Point(738, 168)
$archControl.Size = New-Object System.Drawing.Size(334, 34)
$archControl.Anchor = $anchorTR
$archControl.BackColor = $Theme.Bg
$archButtons = @()
$archW = [int]((334 - 16) / 3)      # 3 buttons, 8 px gaps
$archX = 0
foreach ($a in @('x64', 'x86', 'arm64')) {
    $btn = New-ThemedButton -Text $a -X $archX -Y 0 -W $archW
    $btn.Tag.Selected = ($a -eq $script:Arch)
    $btn.Add_Click({
        $script:Arch = $this.Text
        foreach ($ab in $archButtons) { $ab.Tag.Selected = ($ab.Text -eq $script:Arch); $ab.Invalidate() }
        Save-Settings
        Update-InDeployRColumn
        if ($script:HiddenCount -and $textSearch.Text.Trim() -and -not $script:SearchJob) {
            & $doSearch      # apps hidden for the old architecture may be installable on the new one
        }
        else {
            Update-InstallerMarks
            Restart-DetailsPrefetch
        }
    })
    $archControl.Controls.Add($btn)
    $archButtons += $btn
    $archX += $archW + 8
}
$form.Controls.Add($archControl)

# Language: dropdown-style button opening a searchable dark picker (BCP47 codes from Windows' culture list)
$script:Locale = ''      # always starts at Default; the language choice is per session, never saved
$labelLang = New-ThemedLabel -Text 'LANGUAGE' -X 618 -Y 146 -W 110
$labelLang.Anchor = $anchorTR
$form.Controls.Add($labelLang)
$buttonLang = New-ThemedButton -Text '' -X 618 -Y 168 -W 110
$buttonLang.Anchor = $anchorTR
$form.Controls.Add($buttonLang)
function Update-LanguageButton {
    $label = if ($script:Locale) { $script:Locale } else { 'Default' }
    $buttonLang.Text = "$label  $([char]0x25BE)"
    $buttonLang.Invalidate()
}
Update-LanguageButton

# --- Setup: collapsed summary strip  <->  expanded fields ---
# Collapsed summary: two separate bars (module | source root) inside a transparent row
$setupStrip = New-Object System.Windows.Forms.Panel
$setupStrip.Location = New-Object System.Drawing.Point(28, 100)
$setupStrip.Size = New-Object System.Drawing.Size(924, 34)
$setupStrip.Anchor = $anchorTLR
$setupStrip.BackColor = $Theme.Bg

function New-SetupBar {
    param([string]$Kind, [int]$X, [int]$W, [System.Windows.Forms.AnchorStyles]$Anchor)
    $bar = New-Object System.Windows.Forms.Panel
    $bar.Location = New-Object System.Drawing.Point($X, 0)
    $bar.Size = New-Object System.Drawing.Size($W, 34)
    $bar.Anchor = $Anchor
    $bar.BackColor = $Theme.Bg
    $bar.Cursor = [System.Windows.Forms.Cursors]::Hand
    $bar.Tag = @{ Kind = $Kind; Hover = $false }
    $bar.Add_Paint({
        param($s, $e)
        $g = $e.Graphics
        if ($s.Tag.Kind -eq 'Module') {
            $ok = [bool]$script:ValidModulePath
            $caption = 'DEPLOYR.UTILITY'
            $value = if ($ok) { "v$script:ModuleVersion" } else { 'Not set - click to fix' }
        }
        else {
            $ok = [bool]$script:ValidRoot
            $caption = 'SOURCE ROOT'
            $value = if ($ok) { $script:ValidRoot } else { 'Not set - click to fix' }
        }
        $border = if (-not $ok) { $Theme.Err } elseif ($s.Tag.Hover) { $Theme.Muted } else { $Theme.Border }
        Invoke-RoundedFill -G $g -Control $s -Fill $Theme.Panel -Border $border -Radius 8
        $dotColor = if ($ok) { $Theme.Ok } else { $Theme.Err }
        $b = New-Object System.Drawing.SolidBrush($dotColor)
        $g.FillEllipse($b, [float]14, [float](($s.Height - 8) / 2), [float]8, [float]8); $b.Dispose()
        $flags = [System.Windows.Forms.TextFormatFlags]'VerticalCenter, SingleLine, PathEllipsis'
        $capW = [System.Windows.Forms.TextRenderer]::MeasureText($caption, $FontLabel).Width
        [System.Windows.Forms.TextRenderer]::DrawText($g, $caption, $FontLabel,
            (New-Object System.Drawing.Rectangle(30, 0, $capW, $s.Height)), $Theme.Muted, $flags)
        $valX = 30 + $capW + 6
        [System.Windows.Forms.TextRenderer]::DrawText($g, $value, $FontNormal,
            (New-Object System.Drawing.Rectangle($valX, 0, [Math]::Max(0, $s.Width - $valX - 12), $s.Height)),
            $(if ($ok) { $Theme.Text } else { $Theme.Err }), $flags)
    })
    $bar.Add_MouseEnter({ $this.Tag.Hover = $true; $this.Invalidate() })
    $bar.Add_MouseLeave({ $this.Tag.Hover = $false; $this.Invalidate() })
    $bar.Add_Resize({ $this.Invalidate() })
    $bar.Add_Click({ Set-SetupMode $true })
    $setupStrip.Controls.Add($bar)
    return $bar
}
$setupBarModule = New-SetupBar -Kind 'Module' -X 0 -W 300 -Anchor $anchorTL
$setupBarRoot = New-SetupBar -Kind 'Root' -X 308 -W 616 -Anchor $anchorTLR
$form.Controls.Add($setupStrip)

$buttonSetup = New-ThemedButton -Text 'Edit setup' -X 962 -Y 100 -W 110
$buttonSetup.Anchor = $anchorTR
$form.Controls.Add($buttonSetup)

# Expanded setup fields
$labelModule = New-ThemedLabel -Text 'DEPLOYR.UTILITY MODULE' -X 28 -Y 100 -W 500
$form.Controls.Add($labelModule)
$textModule = New-ThemedTextBox -X 28 -Y 122 -W 924 -Anchor $anchorTLR
$textModule.PlaceholderText = 'Folder of DeployR.Utility (or its parent, or the .psd1 file)'
$buttonModuleBrowse = New-ThemedButton -Text 'Browse' -X 962 -Y 122 -W 110
$buttonModuleBrowse.Anchor = $anchorTR
$form.Controls.Add($buttonModuleBrowse)
$labelModuleStatus = New-ThemedLabel -Text '' -X 30 -Y 158 -W 1040 -H 18 -Font $FontSmall
$labelModuleStatus.Anchor = $anchorTLR
$labelModuleStatus.AutoEllipsis = $true
$form.Controls.Add($labelModuleStatus)

$labelRoot = New-ThemedLabel -Text 'APPLICATION SOURCE ROOT' -X 28 -Y 180 -W 500
$form.Controls.Add($labelRoot)
$textRoot = New-ThemedTextBox -X 28 -Y 202 -W 924 -Anchor $anchorTLR
$textRoot.PlaceholderText = 'e.g. D:\DeployR Source Files\Applications'
$buttonBrowse = New-ThemedButton -Text 'Browse' -X 962 -Y 202 -W 110
$buttonBrowse.Anchor = $anchorTR
$form.Controls.Add($buttonBrowse)
$labelRootStatus = New-ThemedLabel -Text '' -X 30 -Y 242 -W 914 -H 18 -Font $FontSmall
$labelRootStatus.Anchor = $anchorTLR
$labelRootStatus.AutoEllipsis = $true
$form.Controls.Add($labelRootStatus)

$setupExpandedControls = @($labelModule, $textModule.Tag, $buttonModuleBrowse, $labelModuleStatus,
    $labelRoot, $textRoot.Tag, $buttonBrowse, $labelRootStatus)

# --- Search ---
$labelSearch = New-ThemedLabel -Text 'SEARCH WINGET' -X 28 -Y 146 -W 460
$labelSearch.AutoEllipsis = $true
$form.Controls.Add($labelSearch)
$textSearch = New-ThemedTextBox -X 28 -Y 168 -W 462 -Anchor $anchorTLR
$textSearch.PlaceholderText = 'e.g. 7zip, notepad++, Microsoft.PowerShell - press Enter'
$buttonSearch = New-ThemedButton -Text 'Search' -X 498 -Y 168 -W 110
$buttonSearch.Anchor = $anchorTR
$form.Controls.Add($buttonSearch)

# --- Results grid (left) ---
$gridResults = New-Object System.Windows.Forms.DataGridView
Set-GridTheme $gridResults
$gridResults.MultiSelect = $false
$colCheck = New-Object System.Windows.Forms.DataGridViewCheckBoxColumn
$colCheck.Name = 'Pick'; $colCheck.HeaderText = ''
$colCheck.AutoSizeMode = 'None'; $colCheck.Width = 46; $colCheck.Resizable = 'False'
$colCheck.ReadOnly = $true      # toggled by our own click handler (custom-drawn box)
[void]$gridResults.Columns.Add($colCheck)
foreach ($c in @(@('Name', 25), @('Vendor', 17), @('Id', 23), @('Version', 12), @('Type', 10), @('InDeployR', 16))) {
    $col = New-Object System.Windows.Forms.DataGridViewTextBoxColumn
    $col.Name = $c[0]; $col.HeaderText = $c[0].ToUpper(); $col.FillWeight = $c[1]; $col.ReadOnly = $true
    [void]$gridResults.Columns.Add($col)
}
$gridResults.Columns['InDeployR'].HeaderText = 'IN DEPLOYR'
$resultsBox = New-RoundedContainer -Child $gridResults -X 28 -Y 212 -W 700 -H 260 -Anchor $anchorTLR
$form.Controls.Add($resultsBox)
Add-SlimScrollBar $gridResults
Add-EmptyHint $gridResults 'Search winget to find apps'

# --- Details panel (right) ---
$details = New-Object System.Windows.Forms.Panel
$details.BackColor = $Theme.Panel
$detailsBox = New-RoundedContainer -Child $details -X 738 -Y 212 -W 334 -H 260 -Anchor $anchorTR
$detailsBox.Padding = New-Object System.Windows.Forms.Padding(14, 10, 12, 10)
$form.Controls.Add($detailsBox)

$detTitle = New-ThemedLabel -Text 'App details' -X 0 -Y 0 -W 306 -H 24 -Font $FontSection -Color $Theme.Text
$detTitle.AutoEllipsis = $true
$detDesc = New-ThemedLabel -Text 'Select an app in the results to see its details.' -X 0 -Y 26 -W 306 -H 52 -Font $FontSmall -Color $Theme.Muted
$detDesc.AutoEllipsis = $true
$details.Controls.AddRange(@($detTitle, $detDesc))
$detValues = @{}
$detY = 84
foreach ($key in 'Publisher', 'Version', 'Installer', 'Silent install', 'License') {
    $details.Controls.Add((New-ThemedLabel -Text $key -X 0 -Y $detY -W 92 -H 20 -Font $FontSmall -Color $Theme.Muted))
    $v = New-ThemedLabel -Text '-' -X 94 -Y $detY -W 212 -H 20 -Font $FontSmall -Color $Theme.Text
    $v.AutoEllipsis = $true
    $details.Controls.Add($v)
    $detValues[$key] = $v
    $detY += 22
}
$details.Controls.Add((New-ThemedLabel -Text 'Homepage' -X 0 -Y $detY -W 92 -H 20 -Font $FontSmall -Color $Theme.Muted))
$detLink = New-Object System.Windows.Forms.LinkLabel
$detLink.Location = New-Object System.Drawing.Point(94, $detY)
$detLink.Size = New-Object System.Drawing.Size(212, 20)
$detLink.Font = $FontSmall
$detLink.AutoEllipsis = $true
$detLink.LinkColor = $Theme.Accent; $detLink.ActiveLinkColor = $Theme.AccentHov; $detLink.VisitedLinkColor = $Theme.Accent
$detLink.LinkBehavior = 'HoverUnderline'
$detLink.BackColor = [System.Drawing.Color]::Transparent
$detLink.Text = '-'
$detLink.Add_LinkClicked({
    $url = [string]$this.Tag
    if ($url -match '^https?://') { Start-Process $url }
})
$details.Controls.Add($detLink)

# --- Selected apps grid ---
$labelQueue = New-ThemedLabel -Text 'SELECTED APPS' -X 28 -Y 486 -W 400
$form.Controls.Add($labelQueue)

$gridQueue = New-Object System.Windows.Forms.DataGridView
$gridQueue.ReadOnly = $true
Set-GridTheme $gridQueue
foreach ($c in @(@('Name', 18), @('Id', 16), @('Version', 9), @('Target', 27), @('Status', 11), @('Command', 19))) {
    $col = New-Object System.Windows.Forms.DataGridViewTextBoxColumn
    $col.Name = $c[0]; $col.HeaderText = $c[0].ToUpper(); $col.FillWeight = $c[1]
    [void]$gridQueue.Columns.Add($col)
}
$gridQueue.Columns['Target'].HeaderText = 'TARGET FOLDER'
$form.Controls.Add((New-RoundedContainer -Child $gridQueue -X 28 -Y 508 -W 1044 -H 160 -Anchor $anchorTLR))
Add-SlimScrollBar $gridQueue
Add-EmptyHint $gridQueue 'Tick apps in the results above to add them here'

function Get-StatusColor {
    param([string]$Status)
    switch ($Status) {
        'Done' { $Theme.Ok }
        'Failed' { $Theme.Err }
        'Manual' { $Theme.Warn }
        'Skipped' { $Theme.Muted }
        'Pending' { $Theme.Muted }
        default { $Theme.Accent }    # Downloading / Uploading
    }
}

# Status as coloured pills
$gridQueue.Add_CellPainting({
    param($s, $e)
    if ($e.RowIndex -lt 0 -or $s.Columns[$e.ColumnIndex].Name -ne 'Status') { return }
    $e.PaintBackground($e.CellBounds, $true)
    $text = [string]$e.Value
    if ($text) {
        $g = $e.Graphics
        $g.SmoothingMode = 'AntiAlias'
        $color = Get-StatusColor $text
        $tw = [System.Windows.Forms.TextRenderer]::MeasureText($text, $FontSmall).Width + 16
        $h = 20
        $rect = New-Object System.Drawing.RectangleF(($e.CellBounds.X + 6), ($e.CellBounds.Y + ($e.CellBounds.Height - $h) / 2), $tw, $h)
        $path = New-RoundedPath -Rect $rect -Radius 10
        $b = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(45, $color))
        $g.FillPath($b, $path); $b.Dispose(); $path.Dispose()
        [System.Windows.Forms.TextRenderer]::DrawText($g, $text, $FontSmall, [System.Drawing.Rectangle]::Round($rect), $color,
            [System.Windows.Forms.TextFormatFlags]'HorizontalCenter, VerticalCenter, SingleLine')
    }
    $e.Handled = $true
})

# --- Action bar: status + progress left, buttons right (all buttons 34 px high) ---
# Status text, progress bar and buttons all share one centre line (the 34 px button row)
$labelStatus = New-ThemedLabel -Text 'Search, tick, add to DeployR.' -X 28 -Y 680 -W 700 -H 34 -Font $FontNormal -Color $Theme.Muted
$labelStatus.TextAlign = 'MiddleLeft'
$labelStatus.Anchor = $anchorTLR
$labelStatus.AutoEllipsis = $true
$buttonRemove = New-ThemedButton -Text 'Remove selected' -X 744 -Y 680 -W 150
$buttonRemove.Anchor = $anchorTR
$buttonRemove.Enabled = $false
$form.Controls.Add($buttonRemove)
$buttonRun = New-ThemedButton -Text 'Add to DeployR' -X 902 -Y 680 -W 170 -Primary
$buttonRun.Anchor = $anchorTR
$buttonRun.Enabled = $false
$form.Controls.Add($buttonRun)

# Slim rounded progress bar (custom-drawn; hidden until an import starts)
$progressBar = New-Object System.Windows.Forms.Panel
$progressBar.Location = New-Object System.Drawing.Point(388, 694)     # 694 + 6/2 = 697 = button centre
$progressBar.Size = New-Object System.Drawing.Size(340, 6)
$progressBar.Anchor = $anchorTLR
$progressBar.BackColor = $Theme.Bg
$progressBar.Visible = $false
$progressBar.Tag = @{ Value = 0.0; Color = $Theme.Accent }
$progressBar.Add_Paint({
    param($s, $e)
    $g = $e.Graphics
    $g.Clear($Theme.Bg)
    $g.SmoothingMode = 'AntiAlias'
    $track = New-RoundedPath -Rect (New-Object System.Drawing.RectangleF(0, 0, ($s.Width - 1), ($s.Height - 1))) -Radius 3
    $b = New-Object System.Drawing.SolidBrush($Theme.Header); $g.FillPath($b, $track); $b.Dispose(); $track.Dispose()
    $w = [float](($s.Width - 1) * $s.Tag.Value)
    if ($w -ge 1) {
        $w = [Math]::Max($w, [float]($s.Height - 1))     # keep the rounded ends round at small values
        $fill = New-RoundedPath -Rect (New-Object System.Drawing.RectangleF(0, 0, $w, ($s.Height - 1))) -Radius 3
        $b = New-Object System.Drawing.SolidBrush($s.Tag.Color); $g.FillPath($b, $fill); $b.Dispose(); $fill.Dispose()
    }
})
$progressBar.Add_Resize({ $this.Invalidate() })
$form.Controls.Add($progressBar)
$form.Controls.Add($labelStatus)

function Show-ProgressBar {
    <#
      Hidden: status text uses the whole space left of the buttons.
      Shown : status text (left) and a slim bar (right) sit side by side on the button centre line.
    #>
    param([bool]$Visible)
    $right = $buttonRemove.Left - 16          # keep a 16 px gap before "Remove selected"
    if ($Visible) {
        $labelStatus.Anchor = $anchorTL
        $labelStatus.Width = 344
        $progressBar.Left = 28 + 344 + 16
        $progressBar.Width = [Math]::Max(60, $right - $progressBar.Left)
    }
    else {
        $labelStatus.Anchor = $anchorTLR
        $labelStatus.Width = $right - 28
    }
    $progressBar.Visible = $Visible
}

function Set-Progress {
    param([double]$Value, $Color)
    $progressBar.Tag.Value = [Math]::Min(1.0, [Math]::Max(0.0, $Value))
    if ($Color) { $progressBar.Tag.Color = $Color }
    $progressBar.Invalidate()
    [System.Windows.Forms.Application]::DoEvents()
}

# --- Log (grid, so it gets the same slim scrollbar) ---
$gridLog = New-Object System.Windows.Forms.DataGridView
Set-GridTheme $gridLog
$gridLog.ColumnHeadersVisible = $false
$gridLog.ReadOnly = $true
$gridLog.CellBorderStyle = 'None'
$gridLog.RowTemplate.Height = 20
$gridLog.ClipboardCopyMode = 'EnableWithoutHeaderText'
$gridLog.DefaultCellStyle.Font = New-Object System.Drawing.Font('Consolas', 9)
$gridLog.DefaultCellStyle.ForeColor = $Theme.Muted
$gridLog.AlternatingRowsDefaultCellStyle.BackColor = $Theme.Panel
$logCol = New-Object System.Windows.Forms.DataGridViewTextBoxColumn
$logCol.Name = 'Line'
[void]$gridLog.Columns.Add($logCol)
$form.Controls.Add((New-ThemedLabel -Text 'ACTIVITY LOG' -X 28 -Y 728 -W 300))
$form.Controls.Add((New-RoundedContainer -Child $gridLog -X 28 -Y 750 -W 1044 -H 82 -Anchor $anchorAll))
Add-SlimScrollBar $gridLog
Add-EmptyHint $gridLog 'Activity appears here during search and import'

function Write-Log {
    <#
      Activity log line. Levels: Info (grey), Success (green), Warn (amber), Error (red).
      Keep messages to one line with the outcome; per-app details live in the Selected apps table.
    #>
    param([string]$Message, [switch]$IsError, [ValidateSet('Info', 'Success', 'Warn', 'Error')][string]$Level = 'Info')
    if ($IsError) { $Level = 'Error' }
    $i = $gridLog.Rows.Add("[$(Get-Date -Format 'HH:mm:ss')] $Message")
    $gridLog.Rows[$i].DefaultCellStyle.ForeColor = switch ($Level) {
        'Success' { $Theme.Ok } 'Warn' { $Theme.Warn } 'Error' { $Theme.Err } default { $Theme.Muted }
    }
    Set-GridFirstRow -Grid $gridLog -Index $gridLog.RowCount
    [System.Windows.Forms.Application]::DoEvents()
}

$statusTip = New-Object System.Windows.Forms.ToolTip
$statusTip.InitialDelay = 300
$statusTip.AutoPopDelay = 20000
function Set-Status {
    <#
      Status line next to the buttons. Long texts are cut with "..." - hovering shows the full text,
      and -Log also writes it to the activity log.
    #>
    param([string]$Text, $Color = $Theme.Muted, [switch]$Log)
    $labelStatus.Text = $Text
    $labelStatus.ForeColor = $Color
    $statusTip.SetToolTip($labelStatus, $Text)
    if ($Log) { Write-Log $Text }
    [System.Windows.Forms.Application]::DoEvents()
}

function Set-RowStatus {
    param($Row, [string]$Status)
    $Row.Cells['Status'].Value = $Status
    [System.Windows.Forms.Application]::DoEvents()
}

function Find-QueueRow {
    param([string]$Id)
    foreach ($row in $gridQueue.Rows) { if ($row.Cells['Id'].Value -eq $Id) { return $row } }
    return $null
}

function Get-PendingCount {
    $n = 0
    foreach ($row in $gridQueue.Rows) { if ($row.Cells['Status'].Value -notin 'Done', 'Skipped', 'Manual') { $n++ } }
    return $n
}

$script:Busy = $false
function Update-ActionButtons {
    # Run button shows how many apps will be processed; disabled when there is nothing to do
    if ($script:Busy) { $buttonRun.Enabled = $false; $buttonRemove.Enabled = $false; return }
    $n = Get-PendingCount
    $buttonRun.Text = if ($n -gt 0) { "Add $n to DeployR" } else { 'Add to DeployR' }
    $buttonRun.Enabled = ($n -gt 0)
    $buttonRun.Invalidate()
    $buttonRemove.Enabled = ($gridQueue.SelectedRows.Count -gt 0)
    $labelQueue.Text = if ($gridQueue.RowCount) { "SELECTED APPS  ($($gridQueue.RowCount))" } else { 'SELECTED APPS' }
}
$gridQueue.Add_RowsAdded({ Update-ActionButtons })
$gridQueue.Add_RowsRemoved({ Update-ActionButtons })
$gridQueue.Add_SelectionChanged({ Update-ActionButtons })

function Update-TargetColumn {
    $root = if ($script:ValidRoot) { $script:ValidRoot } else { Get-CleanPath $textRoot.Text }
    foreach ($row in $gridQueue.Rows) {
        if ($row.Cells['Status'].Value -in 'Pending', 'Failed') {
            $row.Cells['Target'].Value = if ($root) { Get-TargetFolder -Root $root -AppName $row.Cells['Name'].Value -Version $row.Cells['Version'].Value -Locale $script:Locale } else { '(set the source root)' }
        }
    }
}

function Update-ModuleField {
    param([string]$Path)
    $r = Resolve-DeployRModule $Path
    if ($r.Ok) {
        $textModule.Text = $r.Path
        $script:ValidModulePath = $r.Path
        $script:ModuleVersion = $r.Version
        Save-Settings
    }
    else {
        $script:ValidModulePath = $null
        Set-Disconnected
    }
    Set-FieldState -Box $textModule -StatusLabel $labelModuleStatus -Ok $r.Ok -Message $r.Message
    $setupStrip.Invalidate($true)
    return $r.Ok
}

function Update-RootField {
    param([string]$Path)
    $r = Test-SourceRoot $Path
    $layoutHint = 'apps are stored as <root>\<App name>\<Version>'
    if ($r.Ok) {
        $textRoot.Text = $r.Path
        $script:ValidRoot = $r.Path
        Save-Settings
        $msg = "$($r.Message)  -  $layoutHint"
    }
    else {
        $script:ValidRoot = $null
        $msg = $r.Message
    }
    Set-FieldState -Box $textRoot -StatusLabel $labelRootStatus -Ok $r.Ok -Message $msg -Info:($r.Ok -and -not $r.Exists)
    Update-TargetColumn
    $setupStrip.Invalidate($true)
    return $r
}

# --- Setup expand / collapse ---
$script:SetupExpanded = $true
function Set-SetupMode {
    param([bool]$Expanded)
    $script:SetupExpanded = $Expanded
    foreach ($ctl in $setupExpandedControls) { $ctl.Visible = $Expanded }
    $setupStrip.Visible = -not $Expanded
    $buttonSetup.Text = if ($Expanded) { 'Done' } else { 'Edit setup' }
    # Expanded: Done sits below the source-root Browse button (10 px gap, no overlap);
    # collapsed: Edit setup sits next to the summary strip
    $buttonSetup.Top = if ($Expanded) { 246 } else { 100 }
    $labelRootStatus.Width = $form.ClientSize.Width - 186
    # Search row (incl. architecture) and results move down when expanded; results bottom stays fixed
    $offset = if ($Expanded) { 144 } else { 0 }
    $labelSearch.Top = 146 + $offset
    $labelArch.Top = 146 + $offset
    $textSearch.Tag.Top = 168 + $offset
    $buttonSearch.Top = 168 + $offset
    $archControl.Top = 168 + $offset
    $labelLang.Top = 146 + $offset
    $buttonLang.Top = 168 + $offset
    foreach ($box in @($resultsBox, $detailsBox)) {
        $box.Top = 212 + $offset
        $box.Height = 260 - $offset
    }
    $buttonSetup.Invalidate()
}

# --- DeployR connection ("Connect" button, passcode check, In DeployR column) ---
$script:Connected = $false
$script:ConnectedPass = $null
$script:DeployRNames = @()

function Set-Disconnected {
    param([string]$Message = 'Not connected - enter the passcode and click Connect', $Color = $Theme.Muted)
    $script:Connected = $false
    $script:ConnectedPass = $null
    $script:DeployRNames = @()
    $labelConn.Text = "$Dot  $Message"
    $labelConn.ForeColor = $Color
    Update-InDeployRColumn
}

function Connect-AppFetchR {
    <# Connects with the passcode and loads the content item names. Returns $true on success. #>
    if (-not $script:ValidModulePath) {
        Set-Disconnected 'Set up the DeployR.Utility module first (Edit setup)' $Theme.Err
        return $false
    }
    if ([string]::IsNullOrWhiteSpace($textPass.Text)) {
        Set-Disconnected 'Enter the DeployR passcode' $Theme.Err
        return $false
    }
    $labelConn.Text = "$Dot  Connecting..."
    $labelConn.ForeColor = $Theme.Accent
    [System.Windows.Forms.Application]::DoEvents()
    try {
        $null = Connect-DeployR -Passcode $textPass.Text
        $items = @(Get-DeployRContentItem)
        $script:DeployRItems = $items
        $script:DeployRNames = @($items | ForEach-Object { [string]$_.Name })
        $script:Connected = $true
        $script:ConnectedPass = $textPass.Text
        $labelConn.Text = "$Dot  Connected  -  $($items.Count) content item(s) in DeployR"
        $labelConn.ForeColor = $Theme.Ok
        if (-not $script:ConnectLogged) { Write-Log "Connected to DeployR ($($items.Count) content items)." -Level Success; $script:ConnectLogged = $true }
        Update-InDeployRColumn
        return $true
    }
    catch {
        Set-Disconnected "Connection failed: $($_.Exception.Message)" $Theme.Err
        Write-Log "Connect failed: $($_.Exception.Message)" -IsError
        return $false
    }
}

function Get-InDeployRState {
    <# Compares a winget result with DeployR item names "<Name> [arch] <version>". #>
    param([string]$Name, [string]$Version)
    if (-not $script:Connected) { return $null }
    $exact = @("$Name $($script:Arch) $Version", "$Name $Version")
    if ($script:Locale) { $exact += "$Name $($script:Arch) $($script:Locale) $Version"; $exact += "$Name $($script:Locale) $Version" }
    if ($script:DeployRNames | Where-Object { $_ -in $exact }) { return @{ Text = 'Yes'; Color = $Theme.Ok } }
    $pattern = '^' + [regex]::Escape($Name) + '( (x64|x86|arm64|arm))?( [a-z]{2,3}(-[A-Za-z0-9]+)*)? [^ ]+$'
    if ($script:DeployRNames | Where-Object { $_ -match $pattern -or $_ -eq $Name }) { return @{ Text = 'Older version'; Color = $Theme.Warn } }
    return @{ Text = '-'; Color = $Theme.Muted }
}

function Update-InDeployRColumn {
    foreach ($r in $gridResults.Rows) {
        $state = Get-InDeployRState -Name ([string]$r.Cells['Name'].Value) -Version ([string]$r.Cells['Version'].Value)
        $cell = $r.Cells['InDeployR']
        if ($state) { $cell.Value = $state.Text; $cell.Style.ForeColor = $state.Color }
        else { $cell.Value = ''; $cell.Style.ForeColor = $Theme.Muted }
    }
}

# --- Details loading (background thread jobs, so the UI never freezes) ---
# Details are fetched per result in the background (selected row first) with the same architecture and
# scope AppFetchR downloads with, so the TYPE column shows what would actually be imported.
$script:DetailsCache = @{}                                         # key: "<Id>|<arch>"
$script:DetailsQueue = New-Object System.Collections.Generic.List[string]
$script:DetailsFor = $null
$script:DetailsJob = $null
$script:DetailsJobId = $null
$script:DetailsJobKey = $null
$script:CanThread = [bool](Get-Command Start-ThreadJob -ErrorAction SilentlyContinue)
$detailsTimer = New-Object System.Windows.Forms.Timer
$detailsTimer.Interval = 200

function Get-DetailsKey { param([string]$Id) return "$Id|$($script:Arch)|$($script:Locale)" }
function Get-CachedDetails { param([string]$Id) return $script:DetailsCache[(Get-DetailsKey $Id)] }

function Test-ManualOnly {
    # Installer types AppFetchR cannot turn into a silent DeployR install (msix, appx, zip, portable, msstore, ...)
    param([string]$Type)
    return [bool]($Type -and $Type.ToLowerInvariant() -notin 'msi', 'wix', 'inno', 'nullsoft', 'burn', 'exe')
}

function Show-Details {
    param([string]$Name, [string]$Id, $D)
    $detTitle.Text = $Name
    if (-not $D) {
        $detDesc.Text = 'Loading details from winget...'
        foreach ($v in $detValues.Values) { $v.Text = '...'; $v.ForeColor = $Theme.Muted }
        $detLink.Text = '...'; $detLink.Tag = $null
        return
    }
    if (-not $D.Ok) {
        $detDesc.Text = "Details unavailable - no $($script:Arch) installer found, or winget output not readable (non-English Windows display language?)."
        foreach ($v in $detValues.Values) { $v.Text = '-'; $v.ForeColor = $Theme.Muted }
        $detLink.Text = '-'; $detLink.Tag = $null
        return
    }
    $detDesc.Text = if ($D.Description) { $D.Description } else { $Id }
    $detValues['Publisher'].Text = if ($D.Publisher) { $D.Publisher } else { '-' }
    $detValues['Version'].Text = if ($D.Version) { $D.Version } else { '-' }
    $detValues['Installer'].Text = if ($D.InstallerType) { $D.InstallerType } else { '-' }
    $detValues['License'].Text = if ($D.License) { $D.License } else { '-' }
    $pred = Get-SilentPrediction $D.InstallerType
    $detValues['Silent install'].Text = $pred[0]
    $detValues['Silent install'].ForeColor = $pred[1]
    foreach ($k in 'Publisher', 'Version', 'Installer', 'License') { $detValues[$k].ForeColor = $Theme.Text }
    $detLink.Text = if ($D.Homepage) { $D.Homepage } else { '-' }
    $detLink.Tag = $D.Homepage
}

function Update-VendorCell {
    param([string]$Id, $D)
    if (-not ($D -and $D.Publisher)) { return }
    foreach ($r in $gridResults.Rows) { if ($r.Cells['Id'].Value -eq $Id) { $r.Cells['Vendor'].Value = $D.Publisher } }
}

$script:HiddenCount = 0
$script:LangHiddenCount = 0
function Update-HiddenLabel {
    $parts = @(); $tips = @()
    if ($script:HiddenCount) {
        $parts += "$($script:HiddenCount) unsupported"
        $tips += "$($script:HiddenCount) app(s) hidden because their installer type (msix, appx, zip, portable, Store) can't be installed silently."
    }
    if ($script:LangHiddenCount) {
        $parts += "$($script:LangHiddenCount) other language"
        $tips += "$($script:LangHiddenCount) per-language package(s) hidden because they don't match the selected language ($($script:Locale)). Set Language to Default to see them."
    }
    $labelSearch.Text = if ($parts.Count) { "SEARCH WINGET   -   hidden: " + ($parts -join ', ') } else { 'SEARCH WINGET' }
    $statusTip.SetToolTip($labelSearch, ($tips -join "`r`n"))
}

function Update-InstallerMarks {
    <#
      Fills the TYPE column. Apps whose installer AppFetchR cannot install silently (msix, appx, zip,
      portable, Microsoft Store) are removed from the results - and from Selected apps if they were
      ticked before their type was known. They are counted next to the SEARCH WINGET label.
      -Id limits the update to one package; without it, all rows are refreshed.
    #>
    param([string]$Id)
    $remove = @()
    foreach ($r in $gridResults.Rows) {
        $rid = [string]$r.Cells['Id'].Value
        if ($Id -and $rid -ne $Id) { continue }
        $d = Get-CachedDetails $rid
        $type = if ($d -and $d.Ok) { [string]$d.InstallerType } else { '' }
        $cell = $r.Cells['Type']
        if (-not $d) { $cell.Value = '...'; $cell.Style.ForeColor = $Theme.Muted }
        elseif (-not $type) { $cell.Value = '?'; $cell.Style.ForeColor = $Theme.Muted }
        else {
            $cell.Value = $type
            $cell.Style.ForeColor = if ($type -eq 'exe') { $Theme.Warn } else { $Theme.Ok }
        }
        if (Test-ManualOnly $type) { $remove += , @($r, $type) }
    }
    foreach ($item in $remove) {
        $r = $item[0]; $type = $item[1]
        $rid = [string]$r.Cells['Id'].Value
        $name = [string]$r.Cells['Name'].Value
        $q = Find-QueueRow -Id $rid
        if ($q -and $q.Cells['Status'].Value -in 'Pending', 'Failed') {
            $gridQueue.Rows.Remove($q)
            Write-Log "Removed $name from Selected apps: '$type' installers can't be installed silently." -Level Warn
        }
        $gridResults.Rows.Remove($r)
        $script:HiddenCount++
    }
    if ($remove.Count) { Update-HiddenLabel }
    Update-ActionButtons
}

function Start-DetailsJob {
    param([string]$Id)
    $script:DetailsJobId = $Id
    $script:DetailsJobKey = Get-DetailsKey $Id
    $block = {
        param($PackageId, $Arch, $Locale)
        $common = @('show', '--id', $PackageId, '--exact', '--source', 'winget', '--architecture', $Arch,
            '--disable-interactivity', '--accept-source-agreements')
        # Same order as the download: [locale +] machine scope, [locale], machine scope, any
        $attempts = @()
        if ($Locale) { $attempts += , @('--scope', 'machine', '--locale', $Locale); $attempts += , @('--locale', $Locale) }
        $attempts += , @('--scope', 'machine'); $attempts += , @()
        $usedLocale = $false
        foreach ($extra in $attempts) {
            $out = & winget.exe @common @extra 2>&1 | Out-String
            # winget can exit 0 and still show no installer (e.g. none for that language) - then try the next option
            if ($LASTEXITCODE -eq 0 -and $out -match '(?m)^\s+Installer Type:') { $usedLocale = ($extra -contains '--locale'); break }
        }
        [pscustomobject]@{ Text = $out; UsedLocale = $usedLocale; Locale = $Locale }
    }
    if ($script:CanThread) {
        $script:DetailsJob = Start-ThreadJob -ScriptBlock $block -ArgumentList $Id, $script:Arch, $script:Locale
        $detailsTimer.Start()
    }
    else {
        # Fallback without ThreadJob: synchronous, selected row only (UI pauses 1-3 s)
        $res = & $block $Id $script:Arch $script:Locale
        $d = ConvertFrom-WinGetShow $res.Text
        $d.UsedLocale = [bool]$res.UsedLocale
        $script:DetailsCache[$script:DetailsJobKey] = $d
        Update-VendorCell $Id $d
        Update-InstallerMarks -Id $Id
        if ($script:DetailsFor -eq $Id) { Show-Details $detTitle.Text $Id $d }
    }
}

function Start-NextDetailsJob {
    # One job at a time: the selected row first, then the remaining search results in order
    if ($script:DetailsJob -or -not $script:CanThread) { return }
    $next = $null
    if ($script:DetailsFor -and -not (Get-CachedDetails $script:DetailsFor)) { $next = $script:DetailsFor }
    while (-not $next -and $script:DetailsQueue.Count -gt 0) {
        $candidate = $script:DetailsQueue[0]
        $script:DetailsQueue.RemoveAt(0)
        if (-not (Get-CachedDetails $candidate)) { $next = $candidate }
    }
    if ($next) { Start-DetailsJob $next }
    else {
        $detailsTimer.Stop()
        if ($script:CheckPending) { $script:CheckPending = $false; Write-CheckSummary }
    }
}

$script:CheckPending = $false
function Write-CheckSummary {
    <# One line after all results were checked: what is ready, what is hidden, and the language outcome. #>
    $auto = 0; $exe = 0; $unknown = 0; $inLang = 0; $fallback = @()
    foreach ($r in $gridResults.Rows) {
        $d = Get-CachedDetails ([string]$r.Cells['Id'].Value)
        $type = if ($d -and $d.Ok) { [string]$d.InstallerType } else { '' }
        if (-not $type) { $unknown++; continue }
        if ($type -eq 'exe') { $exe++ } else { $auto++ }
        if ($script:Locale) { if ($d.UsedLocale) { $inLang++ } else { $fallback += [string]$r.Cells['Name'].Value } }
    }
    $parts = @("$($auto + $exe) installable ($auto automatic, $exe exe)")
    if ($script:HiddenCount) { $parts += "$($script:HiddenCount) unsupported hidden" }
    if ($script:LangHiddenCount) { $parts += "$($script:LangHiddenCount) other-language packages hidden" }
    if ($unknown) { $parts += "$unknown unknown" }
    Write-Log ("Check finished: " + ($parts -join ', '))
    if ($script:Locale -and ($inLang + $fallback.Count)) {
        $msg = "Language $($script:Locale): $inLang app(s) have an installer in this language, $($fallback.Count) use their default installer"
        if ($fallback.Count) {
            $names = ($fallback | Select-Object -First 4) -join ', '
            if ($fallback.Count -gt 4) { $names += ", +$($fallback.Count - 4) more" }
            $msg += " ($names)"
        }
        Write-Log $msg -Level $(if ($fallback.Count) { 'Warn' } else { 'Success' })
    }
}

function Restart-DetailsPrefetch {
    $script:CheckPending = $gridResults.RowCount -gt 0
    $script:DetailsQueue.Clear()
    foreach ($r in $gridResults.Rows) { $script:DetailsQueue.Add([string]$r.Cells['Id'].Value) }
    Start-NextDetailsJob
}

$detailsTimer.Add_Tick({
    $job = $script:DetailsJob
    if (-not $job) { Start-NextDetailsJob; return }
    if ($job.State -notin 'Completed', 'Failed', 'Stopped') { return }
    $res = try { Receive-Job $job -ErrorAction SilentlyContinue | Select-Object -Last 1 } catch { $null }
    Remove-Job $job -Force -ErrorAction SilentlyContinue
    $id = $script:DetailsJobId
    $key = $script:DetailsJobKey
    $script:DetailsJob = $null
    $text = if ($res -and $res.PSObject.Properties['Text']) { [string]$res.Text } else { [string]$res }
    $d = ConvertFrom-WinGetShow $text
    $d.UsedLocale = [bool]($res -and $res.PSObject.Properties['UsedLocale'] -and $res.UsedLocale)
    $script:DetailsCache[$key] = $d
    if ($key -eq (Get-DetailsKey $id)) {
        # Result still matches the selected architecture
        Update-VendorCell $id $d
        Update-InstallerMarks -Id $id
        if ($script:DetailsFor -eq $id) { Show-Details $detTitle.Text $id $d }
    }
    Start-NextDetailsJob
})

$gridResults.Add_SelectionChanged({
    $row = $gridResults.CurrentRow
    if (-not $row) { return }
    $id = [string]$row.Cells['Id'].Value
    $name = [string]$row.Cells['Name'].Value
    $script:DetailsFor = $id
    $cached = Get-CachedDetails $id
    if ($cached) { Show-Details $name $id $cached; return }
    Show-Details $name $id $null
    if ($script:CanThread) { Start-NextDetailsJob } elseif (-not $script:DetailsJob) { Start-DetailsJob $id }
})

# ---------------------------------------------------------------------------
# Events
# ---------------------------------------------------------------------------
$buttonModuleBrowse.Add_Click({
    $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
    $dlg.Description = 'Select the DeployR.Utility module folder (or the PSModules folder that contains it)'
    $dlg.UseDescriptionForTitle = $true
    $start = Get-CleanPath $textModule.Text
    if ($start -and (Test-Path -LiteralPath $start -PathType Container)) { $dlg.SelectedPath = $start }
    if ($dlg.ShowDialog() -eq 'OK') { [void](Update-ModuleField $dlg.SelectedPath) }
})
$textModule.Add_Leave({ if ((Get-CleanPath $textModule.Text) -ne $script:ValidModulePath) { [void](Update-ModuleField $textModule.Text) } })
$textModule.Add_KeyDown({ if ($_.KeyCode -eq 'Enter') { $_.SuppressKeyPress = $true; [void](Update-ModuleField $textModule.Text) } })

$buttonBrowse.Add_Click({
    $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
    $dlg.Description = 'Select the application source root (app and version subfolders are created inside it)'
    $dlg.UseDescriptionForTitle = $true
    $start = Get-CleanPath $textRoot.Text
    if ($start -and (Test-Path -LiteralPath $start -PathType Container)) { $dlg.SelectedPath = $start }
    if ($dlg.ShowDialog() -eq 'OK') { [void](Update-RootField $dlg.SelectedPath) }
})
$textRoot.Add_Leave({ if ((Get-CleanPath $textRoot.Text) -ne $script:ValidRoot) { [void](Update-RootField $textRoot.Text) } })
$textRoot.Add_KeyDown({ if ($_.KeyCode -eq 'Enter') { $_.SuppressKeyPress = $true; [void](Update-RootField $textRoot.Text) } })

# --- Search runs in a background thread so the window stays responsive (spinner in the results) ---
$script:SearchJob = $null
$script:SearchQuery = $null
$searchTimer = New-Object System.Windows.Forms.Timer
$searchTimer.Interval = 40

function Set-SearchBusy {
    param([bool]$Busy)
    $gridResults.Tag.Loading = $Busy
    $gridResults.Tag.Angle = 0
    $buttonSearch.Enabled = -not $Busy
    if ($Busy) { $searchTimer.Start() } else { $searchTimer.Stop() }
    $gridResults.Invalidate()
}

$script:CultureCodes = $null
function Test-OtherLanguagePackage {
    <#
      True when a winget Id ends in a language code (e.g. Mozilla.Firefox.de, Mozilla.Firefox.en-GB)
      that does not match the selected language. Only applied when a language is selected.
    #>
    param([string]$Id, $AllIds)
    if (-not $script:Locale -or $Id -notmatch '\.') { return $false }
    if (-not $script:CultureCodes) {
        $script:CultureCodes = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
        foreach ($c in [System.Globalization.CultureInfo]::GetCultures([System.Globalization.CultureTypes]::AllCultures)) {
            if ($c.Name) { [void]$script:CultureCodes.Add($c.Name) }
        }
    }
    $last = ($Id -split '\.')[-1]
    $base = $Id.Substring(0, $Id.Length - $last.Length - 1)
    # A language suffix: a known culture code, or a lowercase code like "ach" / "ca-valencia" next to its base package
    $isLang = $script:CultureCodes.Contains($last) -or
        ($last -cmatch '^[a-z]{2,3}(-[A-Za-z0-9]{2,8})*$' -and $AllIds -and $AllIds.Contains($base))
    if (-not $isLang) { return $false }
    $sel = $script:Locale
    return -not ($last -ieq $sel -or $last -ieq $sel.Split('-')[0])
}

function Show-SearchResults {
    param([string]$Query, $Found)
    $Found = @($Found)
    $script:LangHiddenCount = 0
    $kept = @()
    $allIds = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
    foreach ($pkg in $Found) { [void]$allIds.Add([string]$pkg.Id) }
    foreach ($pkg in $Found) {
        if (Test-OtherLanguagePackage $pkg.Id $allIds) { $script:LangHiddenCount++ } else { $kept += $pkg }
    }
    $Found = $kept
    Update-HiddenLabel
    foreach ($pkg in $Found) {
        $isQueued = [bool](Find-QueueRow -Id $pkg.Id)
        # Vendor: real publisher if already loaded, otherwise the publisher part of the winget Id
        $cached = Get-CachedDetails $pkg.Id
        $vendor = if ($cached -and $cached.Publisher) { $cached.Publisher } else { ($pkg.Id -split '\.')[0] }
        [void]$gridResults.Rows.Add($isQueued, $pkg.Name, $vendor, $pkg.Id, $pkg.Version, '...', '')
    }
    Update-InDeployRColumn
    Update-InstallerMarks
    Restart-DetailsPrefetch
    Set-GridHint $gridResults "No apps found for '$Query'"
    $langNote = if ($script:Locale) { ", language $($script:Locale)" } else { '' }
    Write-Log "Search '$Query': $($Found.Count) result(s) ($($script:Arch)$langNote) - checking installer types..."
    # Short on purpose (fits the status line); "not connected" is already shown under the passcode field
    Set-Status "$($Found.Count) result(s) - unsupported types are hidden as they're checked."
}

function Show-SearchError {
    param([string]$Message)
    Set-GridHint $gridResults 'Search failed - see the activity log'
    Set-Status 'Search failed. See log.' $Theme.Err
    Write-Log "Search error: $Message" -IsError
}

$searchTimer.Add_Tick({
    $gridResults.Tag.Angle = ($gridResults.Tag.Angle + 24) % 360
    $gridResults.Invalidate()
    $job = $script:SearchJob
    if (-not $job -or $job.State -notin 'Completed', 'Failed', 'Stopped') { return }
    $query = $script:SearchQuery
    $script:SearchJob = $null
    try {
        $found = Receive-Job $job -ErrorAction Stop
        Set-SearchBusy $false
        Show-SearchResults $query $found
    }
    catch {
        Set-SearchBusy $false
        Show-SearchError $_.Exception.Message
    }
    finally { Remove-Job $job -Force -ErrorAction SilentlyContinue }
})

$doSearch = {
    $query = $textSearch.Text.Trim()
    if (-not $query -or $script:SearchJob) { return }
    Set-Status "Searching winget for '$query'..." $Theme.Accent
    $gridResults.Rows.Clear()
    $script:HiddenCount = 0
    $script:LangHiddenCount = 0
    Update-HiddenLabel
    Set-GridHint $gridResults "Searching winget for '$query'..."
    if ($script:CanThread) {
        $script:SearchQuery = $query
        $script:SearchJob = Start-ThreadJob -ArgumentList $query -ScriptBlock {
            param($Query)
            Import-Module Microsoft.WinGet.Client -ErrorAction Stop
            Find-WinGetPackage -Query $Query -Source winget -Count 100 -ErrorAction Stop |
                ForEach-Object { [pscustomobject]@{ Name = $_.Name; Id = $_.Id; Version = [string]$_.Version } }
        }
        Set-SearchBusy $true
    }
    else {
        # Fallback without ThreadJob: synchronous search (window pauses until done)
        try { Show-SearchResults $query (Find-WinGetPackage -Query $query -Source winget -Count 100) }
        catch { Show-SearchError $_.Exception.Message }
    }
}
$buttonSearch.Add_Click($doSearch)
$textSearch.Add_KeyDown({
    if ($_.KeyCode -eq 'Enter') { $_.SuppressKeyPress = $true; & $doSearch }
})

# --- Custom checkboxes: large rounded box, accent fill + white tick when checked ---
$script:HoverPickRow = -1
$gridResults.Add_CellPainting({
    param($s, $e)
    if ($e.ColumnIndex -ne 0 -or $e.RowIndex -lt 0) { return }
    $e.PaintBackground($e.CellBounds, $true)
    $g = $e.Graphics
    $g.SmoothingMode = 'AntiAlias'
    $size = 18
    $x = $e.CellBounds.X + [int](($e.CellBounds.Width - $size) / 2)
    $y = $e.CellBounds.Y + [int](($e.CellBounds.Height - $size) / 2)
    $rect = New-Object System.Drawing.RectangleF($x, $y, $size, $size)
    $path = New-RoundedPath -Rect $rect -Radius 5
    $checked = ($e.Value -eq $true)
    $hover = ($script:HoverPickRow -eq $e.RowIndex)
    $blocked = ($s.Rows[$e.RowIndex].Tag -eq 'blocked')
    if ($blocked -and -not $checked) {
        # Not selectable: dim box with a dash
        $brush = New-Object System.Drawing.SolidBrush($Theme.Panel)
        $g.FillPath($brush, $path); $brush.Dispose()
        $pen = New-Object System.Drawing.Pen($Theme.Header, 1.5)
        $g.DrawPath($pen, $path); $pen.Dispose()
        $pen = New-Object System.Drawing.Pen($Theme.Border, 2)
        $g.DrawLine($pen, [float]($x + 5), [float]($y + 9), [float]($x + 13), [float]($y + 9)); $pen.Dispose()
    }
    elseif ($checked) {
        $brush = New-Object System.Drawing.SolidBrush($(if ($hover) { $Theme.AccentHov } else { $Theme.Accent }))
        $g.FillPath($brush, $path); $brush.Dispose()
        $pen = New-Object System.Drawing.Pen([System.Drawing.Color]::White, 2)
        $pen.StartCap = 'Round'; $pen.EndCap = 'Round'; $pen.LineJoin = 'Round'
        $points = [System.Drawing.PointF[]]@(
            (New-Object System.Drawing.PointF(($x + 4.5), ($y + 9.5))),
            (New-Object System.Drawing.PointF(($x + 7.8), ($y + 12.8))),
            (New-Object System.Drawing.PointF(($x + 13.5), ($y + 5.8))))
        $g.DrawLines($pen, $points); $pen.Dispose()
    }
    else {
        $brush = New-Object System.Drawing.SolidBrush($Theme.Bg)
        $g.FillPath($brush, $path); $brush.Dispose()
        $pen = New-Object System.Drawing.Pen($(if ($hover) { $Theme.Muted } else { $Theme.Border }), 1.5)
        $g.DrawPath($pen, $path); $pen.Dispose()
    }
    $path.Dispose()
    $e.Handled = $true
})
$gridResults.Add_CellMouseEnter({
    param($s, $e)
    if ($e.ColumnIndex -eq 0 -and $e.RowIndex -ge 0) {
        $script:HoverPickRow = $e.RowIndex
        $s.InvalidateCell(0, $e.RowIndex)
        $s.Cursor = [System.Windows.Forms.Cursors]::Hand
    }
})
$gridResults.Add_CellMouseLeave({
    param($s, $e)
    if ($e.ColumnIndex -eq 0 -and $e.RowIndex -ge 0) {
        $script:HoverPickRow = -1
        if ($e.RowIndex -lt $s.RowCount) { $s.InvalidateCell(0, $e.RowIndex) }
        $s.Cursor = [System.Windows.Forms.Cursors]::Default
    }
})

function Switch-Pick {
    param([int]$RowIndex)
    if ($RowIndex -lt 0 -or $RowIndex -ge $gridResults.RowCount) { return }
    $row = $gridResults.Rows[$RowIndex]
    $cell = $row.Cells['Pick']
    if ($row.Tag -eq 'blocked' -and -not ($cell.Value -eq $true)) {
        Set-Status "Not selectable: $($row.Cells['Name'].Value) ($($row.Cells['Type'].Value) - no silent install)" $Theme.Warn
        $msg = "$($row.Cells['Name'].Value) uses a '$($row.Cells['Type'].Value)' installer, which AppFetchR cannot install silently, " +
        'so it cannot be selected. Add it to DeployR manually if you need it.'
        if ($msg -ne $script:LastBlockedMessage) { Write-Log $msg; $script:LastBlockedMessage = $msg }   # no repeats on repeated clicks
        return
    }
    $cell.Value = -not ($cell.Value -eq $true)     # fires CellValueChanged -> queue update
}
# Click the box (anywhere in the cell) to toggle; double-click a row or press Space too
$gridResults.Add_CellMouseClick({
    param($s, $e)
    if ($e.Button -eq 'Left' -and $e.ColumnIndex -eq 0 -and $e.RowIndex -ge 0) { Switch-Pick $e.RowIndex }
})
$gridResults.Add_CellDoubleClick({
    param($s, $e)
    if ($e.ColumnIndex -gt 0 -and $e.RowIndex -ge 0) { Switch-Pick $e.RowIndex }
})
$gridResults.Add_KeyDown({
    param($s, $e)
    if ($e.KeyCode -eq 'Space' -and $s.CurrentRow) { $e.SuppressKeyPress = $true; $e.Handled = $true; Switch-Pick $s.CurrentRow.Index }
})
$gridResults.Add_CellValueChanged({
    param($s, $e)
    if ($e.RowIndex -lt 0 -or $e.ColumnIndex -ne 0) { return }
    $row = $gridResults.Rows[$e.RowIndex]
    $id = $row.Cells['Id'].Value
    $existing = Find-QueueRow -Id $id
    if ($row.Cells['Pick'].Value -and -not $existing) {
        $i = $gridQueue.Rows.Add($row.Cells['Name'].Value, $id, $row.Cells['Version'].Value, '', '', '')
        Set-RowStatus $gridQueue.Rows[$i] 'Pending'
        Update-TargetColumn
        Update-InstallerMarks -Id $id
        $gridQueue.ClearSelection()
        Update-ActionButtons
    }
    elseif (-not $row.Cells['Pick'].Value -and $existing) {
        $gridQueue.Rows.Remove($existing)
    }
})

$buttonRemove.Add_Click({
    foreach ($row in @($gridQueue.SelectedRows)) {
        $id = $row.Cells['Id'].Value
        $gridQueue.Rows.Remove($row)
        foreach ($r in $gridResults.Rows) { if ($r.Cells['Id'].Value -eq $id) { $r.Cells['Pick'].Value = $false } }
    }
})

# --- Language picker: dark popup with search box + slim-scrolling list ---
$script:LanguageList = $null
function Get-LanguageList {
    if (-not $script:LanguageList) {
        $list = New-Object System.Collections.Generic.List[object]
        $list.Add([pscustomobject]@{ Code = ''; Name = "Default - the installer's own language (usually multilingual)" })
        [System.Globalization.CultureInfo]::GetCultures([System.Globalization.CultureTypes]::SpecificCultures) |
            Where-Object { $_.Name } | Sort-Object Name |
            ForEach-Object { $list.Add([pscustomobject]@{ Code = $_.Name; Name = $_.EnglishName }) }
        $script:LanguageList = $list
    }
    return $script:LanguageList
}

function Set-AppLanguage {
    param([string]$Code)
    if ($Code -eq $script:Locale) { return }
    $script:Locale = $Code
    Update-LanguageButton
    Save-Settings
    Update-TargetColumn
    Update-InDeployRColumn
    $shown = if ($Code) { $Code } else { 'Default' }
    Write-Log "Language set to $shown."
    # Re-run the current search: the language filter and the installer types depend on the language
    if ($textSearch.Text.Trim() -and -not $script:SearchJob -and ($gridResults.RowCount -or $script:HiddenCount -or $script:LangHiddenCount)) { & $doSearch }
    else { Update-InstallerMarks; Restart-DetailsPrefetch }
}

# The list is drawn entirely by the script on a double-buffered PictureBox (no grid control):
# rounded highlights, no separator lines, own slim scrollbar, mouse wheel and keyboard support.
function Get-LangMetrics {
    $lp = $script:LP
    $visible = [Math]::Max(1, [int][Math]::Floor($lp.Canvas.Height / $lp.RowH))
    $max = [Math]::Max(0, $lp.Items.Count - $visible)
    return @{ Visible = $visible; Max = $max }
}

function Set-LangTop {
    param([int]$Top)
    $m = Get-LangMetrics
    $script:LP.Top = [Math]::Min([Math]::Max(0, $Top), $m.Max)
    $script:LP.Canvas.Invalidate()
}

function Set-LangSelection {
    # Select an item and scroll it into view
    param([int]$Index)
    $lp = $script:LP
    if ($lp.Items.Count -eq 0) { $lp.Sel = -1; $lp.Canvas.Invalidate(); return }
    $lp.Sel = [Math]::Min([Math]::Max(0, $Index), $lp.Items.Count - 1)
    $m = Get-LangMetrics
    if ($lp.Sel -lt $lp.Top) { Set-LangTop $lp.Sel }
    elseif ($lp.Sel -ge $lp.Top + $m.Visible) { Set-LangTop ($lp.Sel - $m.Visible + 1) }
    else { $lp.Canvas.Invalidate() }
}

function Update-LanguageRows {
    # Filters by code or English name; pre-selects the current language (or the first match)
    param([string]$Filter)
    $lp = $script:LP
    $f = $Filter.Trim()
    $lp.Items = @(Get-LanguageList | Where-Object {
            -not $f -or $_.Code -like "*$f*" -or $_.Name -like "*$f*" -or (-not $_.Code -and 'default' -like "*$f*")
        })
    $sel = 0
    for ($i = 0; $i -lt $lp.Items.Count; $i++) { if ($lp.Items[$i].Code -eq $script:Locale) { $sel = $i; break } }
    $lp.Hover = -1
    $lp.Top = 0
    Set-LangSelection $sel
    Set-LangTop ($lp.Sel - 3)
}

function Select-LanguageRow {
    $lp = $script:LP
    if (-not $lp -or $lp.Sel -lt 0 -or $lp.Sel -ge $lp.Items.Count) { return }
    $code = [string]$lp.Items[$lp.Sel].Code
    $lp.Pop.Close()
    Set-AppLanguage $code
}

$script:LangClosedAt = [datetime]::MinValue

function Set-RoundedPopup {
    <#
      Rounded popup that does not depend on Windows' own rounding (which is off in VMs / RDP without a GPU):
      the window is clipped to a rounded shape, and the surface panel paints a smooth 1 px border along it.
    #>
    param([System.Windows.Forms.Form]$Popup, [System.Windows.Forms.Panel]$Surface, [float]$Radius = 10)
    $Popup.BackColor = $Theme.Panel
    $path = New-RoundedPath -Rect (New-Object System.Drawing.RectangleF(0, 0, $Popup.Width, $Popup.Height)) -Radius $Radius
    $Popup.Region = New-Object System.Drawing.Region($path)
    $Surface.Tag = @{ Radius = $Radius }
    $Surface.Add_Paint({
        param($s, $e)
        $g = $e.Graphics
        $g.SmoothingMode = 'AntiAlias'
        $rect = New-Object System.Drawing.RectangleF(0.5, 0.5, ($s.Width - 1.5), ($s.Height - 1.5))
        $border = New-RoundedPath -Rect $rect -Radius $s.Tag.Radius
        $pen = New-Object System.Drawing.Pen($Theme.Muted, 1)
        $g.DrawPath($pen, $border); $pen.Dispose(); $border.Dispose()
    })
}

function Show-LanguagePicker {
    # Toggle: a click on the button while the picker is open closes it. (That click first deactivates the
    # picker, which closes it - so don't reopen it if it was closed a moment ago.)
    if ($script:LP -and $script:LP.Pop -and -not $script:LP.Pop.IsDisposed) { $script:LP.Pop.Close(); return }
    if (((Get-Date) - $script:LangClosedAt).TotalMilliseconds -lt 300) { return }

    $pop = New-Object System.Windows.Forms.Form
    $pop.FormBorderStyle = 'None'
    $pop.ShowInTaskbar = $false
    $pop.StartPosition = 'Manual'
    $pop.Size = New-Object System.Drawing.Size(320, 360)
    $pop.KeyPreview = $true
    $pop.Font = $FontNormal
    $pop.Location = $buttonLang.PointToScreen((New-Object System.Drawing.Point(($buttonLang.Width - 320), ($buttonLang.Height + 4))))

    $inner = New-Object System.Windows.Forms.Panel
    $inner.Dock = 'Fill'
    $inner.BackColor = $Theme.Panel
    $pop.Controls.Add($inner)
    Set-RoundedPopup -Popup $pop -Surface $inner

    $search = New-ThemedTextBox -X 10 -Y 10 -W 298 -Parent $inner
    $search.PlaceholderText = 'Search language or code, e.g. latv, de-DE'

    $canvas = New-Object System.Windows.Forms.PictureBox      # double-buffered by default - no flicker
    $canvas.Location = New-Object System.Drawing.Point(6, 52)
    $canvas.Size = New-Object System.Drawing.Size(306, 298)
    $canvas.BackColor = $Theme.Panel
    $canvas.Cursor = [System.Windows.Forms.Cursors]::Hand
    $inner.Controls.Add($canvas)

    $script:LP = @{ Pop = $pop; Search = $search; Canvas = $canvas; Items = @(); Sel = -1; Hover = -1; Top = 0;
        RowH = 28; BarW = 12; Drag = $false; DragOffset = 0; ThumbY = 0; ThumbH = 0 }

    $canvas.Add_Paint({
        param($s, $e)
        if (-not $script:LP) { return }   # picker already closed (Windows still sends events while destroying it)
        $lp = $script:LP
        $g = $e.Graphics
        $g.Clear($Theme.Panel)
        $m = Get-LangMetrics
        $listW = $s.Width - $lp.BarW
        $flags = [System.Windows.Forms.TextFormatFlags]'VerticalCenter, SingleLine, EndEllipsis, NoPrefix'
        for ($row = 0; $row -le $m.Visible; $row++) {
            $i = $lp.Top + $row
            if ($i -ge $lp.Items.Count) { break }
            $item = $lp.Items[$i]
            $y = $row * $lp.RowH
            if ($i -eq $lp.Sel -or $i -eq $lp.Hover) {
                $g.SmoothingMode = 'AntiAlias'
                $r = New-Object System.Drawing.RectangleF(2, ($y + 2), ($listW - 4), ($lp.RowH - 4))
                $path = New-RoundedPath -Rect $r -Radius 6
                $fill = if ($i -eq $lp.Sel) { $Theme.Selection } else { $Theme.Header }
                $b = New-Object System.Drawing.SolidBrush($fill); $g.FillPath($b, $path); $b.Dispose(); $path.Dispose()
            }
            $code = if ($item.Code) { $item.Code } else { 'Default' }
            $codeColor = if ($item.Code -eq $script:Locale -and $i -ne $lp.Sel) { $Theme.Accent } else { $Theme.Text }
            [System.Windows.Forms.TextRenderer]::DrawText($g, $code, $FontSmall,
                (New-Object System.Drawing.Rectangle(10, $y, 82, $lp.RowH)), $codeColor, $flags)
            [System.Windows.Forms.TextRenderer]::DrawText($g, $item.Name, $FontSmall,
                (New-Object System.Drawing.Rectangle(96, $y, ($listW - 102), $lp.RowH)), $Theme.Muted, $flags)
        }
        if ($lp.Items.Count -eq 0) {
            [System.Windows.Forms.TextRenderer]::DrawText($g, 'No matching language', $FontNormal,
                (New-Object System.Drawing.Rectangle(0, 0, $listW, 60)), $Theme.Muted, [System.Windows.Forms.TextFormatFlags]'HorizontalCenter, VerticalCenter')
        }
        if ($m.Max -gt 0) {
            # Slim scrollbar thumb
            $g.SmoothingMode = 'AntiAlias'
            $thumbH = [Math]::Max(28, [int]($s.Height * $m.Visible / $lp.Items.Count))
            $thumbY = [int](($s.Height - $thumbH) * $lp.Top / $m.Max)
            $color = if ($lp.Drag) { $Theme.Muted } else { $Theme.Border }
            $path = New-RoundedPath -Rect (New-Object System.Drawing.RectangleF(($s.Width - 9), ($thumbY + 1), 6, ($thumbH - 2))) -Radius 3
            $b = New-Object System.Drawing.SolidBrush($color); $g.FillPath($b, $path); $b.Dispose(); $path.Dispose()
            $lp.ThumbY = $thumbY; $lp.ThumbH = $thumbH
        }
    })
    $canvas.Add_MouseMove({
        param($s, $e)
        if (-not $script:LP) { return }   # picker already closed (Windows still sends events while destroying it)
        $lp = $script:LP
        if ($lp.Drag) {
            $m = Get-LangMetrics
            $ratio = ($e.Y - $lp.DragOffset) / [Math]::Max(1, ($s.Height - $lp.ThumbH))
            Set-LangTop ([int][Math]::Round($ratio * $m.Max))
            return
        }
        $hover = if ($e.X -lt $s.Width - $lp.BarW) { $lp.Top + [int][Math]::Floor($e.Y / $lp.RowH) } else { -1 }
        if ($hover -ge $lp.Items.Count) { $hover = -1 }
        if ($hover -ne $lp.Hover) { $lp.Hover = $hover; $s.Invalidate() }
    })
    $canvas.Add_MouseLeave({
        if (-not $script:LP) { return }   # picker already closed (Windows still sends events while destroying it)
        $script:LP.Hover = -1
        $script:LP.Canvas.Invalidate()
    })
    $canvas.Add_MouseDown({
        param($s, $e)
        if (-not $script:LP) { return }   # picker already closed (Windows still sends events while destroying it)
        $lp = $script:LP
        if ($e.X -ge $s.Width - $lp.BarW -and (Get-LangMetrics).Max -gt 0) {
            # Scrollbar: drag the thumb, or jump when clicking the track
            if ($e.Y -lt $lp.ThumbY -or $e.Y -gt $lp.ThumbY + $lp.ThumbH) {
                $m = Get-LangMetrics
                $ratio = ($e.Y - $lp.ThumbH / 2) / [Math]::Max(1, ($s.Height - $lp.ThumbH))
                Set-LangTop ([int][Math]::Round($ratio * $m.Max))
                $lp.DragOffset = [int]($lp.ThumbH / 2)
            }
            else { $lp.DragOffset = $e.Y - $lp.ThumbY }
            $lp.Drag = $true
            $s.Invalidate()
        }
    })
    $canvas.Add_MouseUp({
        param($s, $e)
        if (-not $script:LP) { return }   # picker already closed (Windows still sends events while destroying it)
        $lp = $script:LP
        if ($lp.Drag) { $lp.Drag = $false; $s.Invalidate(); return }
        if ($e.Button -eq 'Left' -and $lp.Hover -ge 0) { $lp.Sel = $lp.Hover; Select-LanguageRow }
    })
    $wheel = {
        param($s, $e)
        if (-not $script:LP) { return }   # picker already closed (Windows still sends events while destroying it)
        if ($e -is [System.Windows.Forms.HandledMouseEventArgs]) { $e.Handled = $true }
        $step = if ($e.Delta -gt 0) { -3 } else { 3 }
        Set-LangTop ($script:LP.Top + $step)
    }
    $canvas.Add_MouseWheel($wheel)
    $search.Add_MouseWheel($wheel)

    $search.Add_TextChanged({
        if (-not $script:LP) { return }   # picker already closed (Windows still sends events while destroying it)
        Update-LanguageRows $script:LP.Search.Text
    })
    $pop.Add_KeyDown({
        param($s, $e)
        if (-not $script:LP) { return }   # picker already closed (Windows still sends events while destroying it)
        $lp = $script:LP
        $m = Get-LangMetrics
        switch ($e.KeyCode) {
            'Escape' { $e.Handled = $true; $lp.Pop.Close() }
            'Enter' { $e.Handled = $true; $e.SuppressKeyPress = $true; Select-LanguageRow }
            'Down' { $e.Handled = $true; Set-LangSelection ($lp.Sel + 1) }
            'Up' { $e.Handled = $true; Set-LangSelection ($lp.Sel - 1) }
            'PageDown' { $e.Handled = $true; Set-LangSelection ($lp.Sel + $m.Visible) }
            'PageUp' { $e.Handled = $true; Set-LangSelection ($lp.Sel - $m.Visible) }
        }
    })
    # Non-modal: clicking anywhere else (main window included) deactivates the picker and closes it
    $pop.Add_Deactivate({ if ($script:LP -and $script:LP.Pop -and -not $script:LP.Pop.IsDisposed) { $script:LP.Pop.Close() } })
    $pop.Add_FormClosed({
        param($s, $e)
        $script:LangClosedAt = Get-Date
        $script:LP = $null          # clear state first; handlers check it and stop
        $s.Dispose()
    })
    $pop.Add_Shown({
        if (-not $script:LP) { return }   # picker already closed (Windows still sends events while destroying it)
        Update-LanguageRows ''
        $script:LP.Search.Focus()
    })
    $pop.Show($form)
}
$buttonLang.Add_Click({ Show-LanguagePicker })

# Connect / passcode
$buttonConnect.Add_Click({ [void](Connect-AppFetchR) })
$textPass.Add_KeyDown({ if ($_.KeyCode -eq 'Enter') { $_.SuppressKeyPress = $true; [void](Connect-AppFetchR) } })
$textPass.Add_TextChanged({
    if ($script:Connected -and $textPass.Text -ne $script:ConnectedPass) { Set-Disconnected 'Passcode changed - click Connect' $Theme.Warn }
})

# Setup: Edit expands; Done validates both fields and collapses only when both are valid
$buttonSetup.Add_Click({
    if (-not $script:SetupExpanded) { Set-SetupMode $true; $textModule.Focus(); return }
    $okModule = Update-ModuleField $textModule.Text
    $okRoot = (Update-RootField $textRoot.Text).Ok
    if ($okModule -and $okRoot) { Set-SetupMode $false }
})

# Ctrl+F jumps to the search box
$form.Add_KeyDown({
    if ($_.Control -and $_.KeyCode -eq 'F') { $_.SuppressKeyPress = $true; $textSearch.Focus(); $textSearch.SelectAll() }
})

$form.Add_FormClosing({
    Save-Settings
    if ($script:DetailsJob) { Remove-Job $script:DetailsJob -Force -ErrorAction SilentlyContinue }
    if ($script:SearchJob) { Remove-Job $script:SearchJob -Force -ErrorAction SilentlyContinue }
})

$buttonRun.Add_Click({
    if ($gridQueue.Rows.Count -eq 0) {
        [void](Show-AppFetchRDialog -Title 'Nothing selected' -Message 'Tick at least one app first.' -Kind Warning)
        return
    }
    if ([string]::IsNullOrWhiteSpace($textPass.Text)) {
        [void](Show-AppFetchRDialog -Title 'Passcode required' -Message 'Enter the DeployR passcode.' -Kind Warning)
        $textPass.Focus(); return
    }
    if (-not (Update-ModuleField $textModule.Text)) {
        Set-SetupMode $true
        [void](Show-AppFetchRDialog -Title 'DeployR.Utility module' -Kind Warning -Message ("The DeployR.Utility module is not usable:`r`n`r`n" + $labelModuleStatus.Text))
        $textModule.Focus(); return
    }
    $rootCheck = Update-RootField $textRoot.Text
    if (-not $rootCheck.Ok) {
        Set-SetupMode $true
        [void](Show-AppFetchRDialog -Title 'Application source root' -Kind Warning -Message $rootCheck.Message)
        $textRoot.Focus(); return
    }
    if (-not $rootCheck.Exists) {
        $answer = Show-AppFetchRDialog -Title 'Create source root?' -Kind Question -Buttons YesNo -YesText 'Create folder' -NoText 'Cancel' `
            -Message "This folder does not exist yet:`r`n`r`n$($rootCheck.Path)`r`n`r`nCreate it now?"
        if ($answer -ne 'Yes') { return }
        try { New-Item -ItemType Directory -Path $rootCheck.Path -Force | Out-Null }
        catch {
            [void](Show-AppFetchRDialog -Title 'Could not create folder' -Kind Error -Message $_.Exception.Message)
            return
        }
        $rootCheck = Update-RootField $rootCheck.Path
        if (-not $rootCheck.Ok) {
            [void](Show-AppFetchRDialog -Title 'Application source root' -Kind Warning -Message $rootCheck.Message)
            return
        }
    }
    $arch = $script:Arch
    $locale = $script:Locale

    $controls = @($buttonRun, $buttonSearch, $buttonRemove, $buttonBrowse, $buttonModuleBrowse, $buttonSetup, $buttonConnect, $archControl, $buttonLang)
    foreach ($ctl in $controls) { $ctl.Enabled = $false }
    $script:Busy = $true
    try {
        Set-Status 'Connecting to DeployR...' $Theme.Accent
        Write-Log "Import started: $(Get-PendingCount) app(s), $arch$(if ($locale) { ", language $locale" })"
        if (-not (Connect-AppFetchR)) { throw "Could not connect to DeployR. $($labelConn.Text.TrimStart($Dot).Trim())" }
        $allItems = @($script:DeployRItems)

        $work = @($gridQueue.Rows | Where-Object { $_.Cells['Status'].Value -notin 'Done', 'Skipped', 'Manual' })
        $total = [Math]::Max(1, $work.Count)
        $index = 0
        $failed = 0
        $added = 0
        Show-ProgressBar $true
        Set-Progress 0 $Theme.Accent
        if ($work.Count -eq 0) { Write-Log 'Nothing left to do - all selected apps are already Done, Skipped or Manual.' }

        foreach ($row in $work) {
            $name = [string]$row.Cells['Name'].Value
            $id = [string]$row.Cells['Id'].Value
            $version = [string]$row.Cells['Version'].Value
            $pkgDir = [string]$row.Cells['Target'].Value
            $counter = "[$($index + 1)/$($work.Count)]"

            try {
                # 1. Download installer + manifest into <root>\<App>\<Version>
                Set-RowStatus $row 'Downloading'
                Set-Status "$counter Downloading $name $version..." $Theme.Accent
                Set-Progress (($index + 0.05) / $total)
                $haveFiles = (Test-Path -LiteralPath $pkgDir) -and (Get-ChildItem -LiteralPath $pkgDir -File | Where-Object Extension -ne '.yaml')
                $notes = @()
                if ($haveFiles) { $notes += 'reused earlier download' }
                else {
                    New-Item -ItemType Directory -Path $pkgDir -Force | Out-Null
                    $dlBase = @('download', '--id', $id, '--exact', '--version', $version, '--source', 'winget',
                        '--architecture', $arch, '--download-directory', $pkgDir,
                        '--accept-package-agreements', '--accept-source-agreements', '--disable-interactivity')
                    # Order: [language +] machine scope, [language], machine scope, any scope
                    $attempts = @()
                    if ($locale) {
                        $attempts += , @{ Args = @('--scope', 'machine', '--locale', $locale); Text = "$locale, machine scope" }
                        $attempts += , @{ Args = @('--locale', $locale); Text = "$locale, any scope" }
                    }
                    $attempts += , @{ Args = @('--scope', 'machine'); Text = 'default language, machine scope' }
                    $attempts += , @{ Args = @(); Text = 'default language, any scope' }
                    $ok = $false
                    foreach ($attempt in $attempts) {
                        $extra = $attempt.Args
                        $out = & winget.exe @dlBase @extra 2>&1 | Out-String
                        if ($LASTEXITCODE -eq 0) { $ok = $true; break }
                    }
                    if (-not $ok) { throw "winget download failed (exit $LASTEXITCODE): $out" }
                }

                $manifestFile = Get-ChildItem -LiteralPath $pkgDir -File -Filter '*.yaml' | Select-Object -First 1
                $installerFile = Get-ChildItem -LiteralPath $pkgDir -File | Where-Object Extension -ne '.yaml' | Select-Object -First 1
                if (-not $manifestFile -or -not $installerFile) { throw "Installer or manifest missing in $pkgDir" }

                # 2. Parse manifest and verify hash
                $manifest = Get-Content -LiteralPath $manifestFile.FullName -Raw | ConvertFrom-Yaml
                $hash = (Get-FileHash -LiteralPath $installerFile.FullName -Algorithm SHA256).Hash
                $installer = @($manifest['Installers']) | Where-Object { $_['InstallerSha256'] -eq $hash } | Select-Object -First 1
                if (-not $installer) { throw "SHA256 of $($installerFile.Name) does not match any installer in the manifest. Not uploading." }
                $instArch = [string](Get-ManifestValue -Installer $installer -Manifest $manifest -Key 'Architecture')
                if ($haveFiles -and $instArch -and $instArch -ne 'neutral' -and $instArch -ne $arch) {
                    throw "Version folder already holds the $instArch download, but $arch is selected. Select $instArch, or move that folder away and retry."
                }
                Set-Progress (($index + 0.5) / $total)

                # 3. Build silent install command
                $type = [string](Get-ManifestValue -Installer $installer -Manifest $manifest -Key 'InstallerType')
                $switches = Get-ManifestValue -Installer $installer -Manifest $manifest -Key 'InstallerSwitches'
                $result = Get-SilentInstallCommand -InstallerType $type -Switches $switches -FileName $installerFile.Name
                if (-not $result.Command) {
                    Set-RowStatus $row 'Manual'
                    $row.Cells['Command'].Value = $result.Reason
                    Write-Log "$counter $name ${version}: skipped - $($result.Reason). Files kept in $pkgDir" -Level Warn
                    continue
                }
                $row.Cells['Command'].Value = $result.Command

                # 4. DeployR - one Content Item per "<Name> <arch> <version>"; never overwrite
                $instLocale = [string](Get-ManifestValue -Installer $installer -Manifest $manifest -Key 'InstallerLocale')
                $nameLocale = ''
                if ($locale) {
                    if ($instLocale -and ($instLocale -eq $locale -or $instLocale.Split('-')[0] -eq $locale.Split('-')[0])) { $nameLocale = $instLocale }
                    else { $notes += "default installer, no $locale version" }
                }
                $info = Get-DeployRAppInfo -Name $name -Version $version -Id $id -Manifest $manifest -Installer $installer -InstallerType $type -Locale $nameLocale
                $appName = $info.DisplayName
                Set-RowStatus $row 'Uploading'
                Set-Status "$counter Uploading $appName to DeployR..." $Theme.Accent
                Set-Progress (($index + 0.65) / $total)
                $existing = $allItems | Where-Object { $_.Name -eq $appName } | Select-Object -First 1
                if ($existing) {
                    $answer = Show-AppFetchRDialog -Title 'Already in DeployR' -Kind Question -Buttons YesNo `
                        -YesText 'Upload again' -NoText 'Skip' -Message (
                        "'$appName' already exists in DeployR - this exact app, architecture and version was imported before.`r`n`r`n" +
                        'Upload it again as an additional content version of that item? Existing versions stay untouched.')
                    if ($answer -ne 'Yes') {
                        Set-RowStatus $row 'Skipped'
                        Write-Log "$counter ${appName}: skipped - already in DeployR"
                        continue
                    }
                    $contentId = $existing.Id
                    $notes += 'uploaded again as new content version'
                }
                else {
                    $newItem = New-DeployRContentItem -Name $appName -Type Folder -Purpose Application -Description $info.ItemDescription
                    $contentId = $newItem.Id
                    if ([string]::IsNullOrWhiteSpace([string]$contentId)) { throw 'DeployR returned an empty Content Item ID.' }
                    $allItems += $newItem
                }

                # "Source: <folder>" lets DeployR KeepR find this source folder later (it still verifies the files)
                $newVersion = New-DeployRContentItemVersion -ContentItemId $contentId -Status 'Active' `
                    -Description "$($info.VersionDescription). Source: $pkgDir" -SourceFolder $pkgDir -InstallationCommandLine $result.Command
                Set-RowStatus $row 'Done'
                $added++
                $notes = @("$type installer, SHA256 verified") + $notes
                Write-Log "$counter ${appName}: added to DeployR ($($notes -join '; '))" -Level Success
            }
            catch {
                Set-RowStatus $row 'Failed'
                $failed++
                Write-Log "$counter $name ${version}: failed - $($_.Exception.Message)" -IsError
            }
            finally {
                $index++
                Set-Progress ($index / $total)
            }
        }
        $summary = "Finished: $added of $($work.Count) added"
        if ($failed) { $summary += ", $failed failed" }
        $other = $work.Count - $added - $failed
        if ($other) { $summary += ", $other skipped/manual" }
        if ($failed) {
            Set-Status "$summary. Check the log." $Theme.Warn
            Set-Progress 1 $Theme.Warn
        }
        else {
            Set-Status "$summary." $Theme.Ok
            Set-Progress 1 $Theme.Ok
        }
        Write-Log $summary -Level $(if ($failed) { 'Warn' } else { 'Success' })
        # Refresh what DeployR now contains (In DeployR column + connection line)
        $script:DeployRItems = $allItems
        $script:DeployRNames = @($allItems | ForEach-Object { [string]$_.Name })
        $labelConn.Text = "$Dot  Connected  -  $($allItems.Count) content item(s) in DeployR"
        Update-InDeployRColumn
    }
    catch {
        Set-Status 'Import stopped with an error. Check the activity log.' $Theme.Err
        Set-Progress $progressBar.Tag.Value $Theme.Err
        Write-Log "ERROR: $($_.Exception.Message)" -IsError
    }
    finally {
        $script:Busy = $false
        foreach ($ctl in $controls) { $ctl.Enabled = $true }
        Update-ActionButtons
    }
})

# ---------------------------------------------------------------------------
# Startup: restore + validate saved paths, auto-discover DeployR.Utility
# ---------------------------------------------------------------------------
$moduleCandidates = @($settings.DeployRModulePath, $DefaultDeployRModulePath) | Where-Object { $_ }
$moduleFound = $false
foreach ($candidate in $moduleCandidates) {
    if (Test-Path -LiteralPath (Get-CleanPath $candidate)) {
        if (Update-ModuleField $candidate) { $moduleFound = $true; break }
    }
}
if (-not $moduleFound) {
    $searchRoot = Join-Path $env:ProgramFiles '2Pint Software'
    $hit = if (Test-Path -LiteralPath $searchRoot) {
        Get-ChildItem -LiteralPath $searchRoot -Recurse -Depth 6 -File -Filter 'DeployR.Utility.psd1' -ErrorAction SilentlyContinue | Select-Object -First 1
    }
    if ($hit -and (Update-ModuleField $hit.DirectoryName)) {
        Write-Log "DeployR.Utility found automatically: $($hit.DirectoryName)"
    }
    elseif (-not $moduleFound) {
        $textModule.Text = Get-CleanPath ($moduleCandidates | Select-Object -First 1)
        Set-FieldState -Box $textModule -StatusLabel $labelModuleStatus -Ok $false `
            -Message 'DeployR.Utility not found automatically. Click Browse and select its folder (installed with the DeployR client).'
    }
}

$rootStart = if ($settings.SourceRoot) { $settings.SourceRoot } else { $DefaultSourceRoot }
[void](Update-RootField $rootStart)

# Collapse the setup when both paths are valid; otherwise open it so the user can fix them
Set-SetupMode (-not ($script:ValidModulePath -and $script:ValidRoot))
Update-ActionButtons

[void]$form.ShowDialog()
