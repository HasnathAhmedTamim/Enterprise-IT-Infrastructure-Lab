<#
.SYNOPSIS
    Step 5 - Create department file shares (used by the GPO drive mapping)
    and a share that holds the corporate wallpaper.

.DESCRIPTION
    Creates on the DC:
      C:\Shares\Departments\Ops   -> only SG-Ops-Users can modify
      C:\Shares\Departments\HR    -> only SG-HR-Users can modify
      C:\Shares\Departments\IT    -> only SG-IT-Users can modify
      C:\Shares\Public            -> all staff can modify
      C:\Shares\Wallpaper         -> all staff read-only (hidden share Wallpaper$)

    Share permission = Authenticated Users: Change; real access is controlled by NTFS.
    Access-Based Enumeration is enabled, so users only SEE folders they can open.

    In a real company these shares would live on a file server, not the DC.

.EXAMPLE
    .\05-New-FileShares.ps1
#>
[CmdletBinding()]
param(
    [string]  $ShareRoot   = 'C:\Shares',
    [string[]]$Departments = @('Ops', 'HR', 'IT'),
    # Recreate the wallpaper image even if it already exists
    [switch]$RegenerateWallpaper
)

$ErrorActionPreference = 'Stop'
Import-Module ActiveDirectory
$nb = (Get-ADDomain).NetBIOSName

function New-FolderIfMissing([string]$Path) {
    if (-not (Test-Path $Path)) { New-Item -ItemType Directory -Path $Path | Out-Null }
}

function New-ShareIfMissing {
    param([string]$Name, [string]$Path, [string[]]$ChangeAccess, [string[]]$ReadAccess)
    if (Get-SmbShare -Name $Name -ErrorAction SilentlyContinue) {
        Write-Host "    exists : \\$env:COMPUTERNAME\$Name" -ForegroundColor DarkGray
        return
    }
    $params = @{
        Name                  = $Name
        Path                  = $Path
        FullAccess            = 'BUILTIN\Administrators'
        FolderEnumerationMode = 'AccessBased'
    }
    if ($ChangeAccess) { $params.ChangeAccess = $ChangeAccess }
    if ($ReadAccess)   { $params.ReadAccess   = $ReadAccess }
    New-SmbShare @params | Out-Null
    Write-Host "    created: \\$env:COMPUTERNAME\$Name" -ForegroundColor Green
}

Write-Host "==> Creating folders" -ForegroundColor Cyan
$deptRoot = Join-Path $ShareRoot 'Departments'
New-FolderIfMissing $ShareRoot
New-FolderIfMissing $deptRoot
New-FolderIfMissing (Join-Path $ShareRoot 'Public')
New-FolderIfMissing (Join-Path $ShareRoot 'Wallpaper')

Write-Host "==> Setting NTFS permissions" -ForegroundColor Cyan
# Departments root: everyone can traverse/list (this folder only); admins full
icacls $deptRoot /inheritance:r /grant:r `
    'BUILTIN\Administrators:(OI)(CI)F' `
    'NT AUTHORITY\SYSTEM:(OI)(CI)F' `
    'NT AUTHORITY\Authenticated Users:(RX)' | Out-Null

foreach ($dept in $Departments) {
    $p = Join-Path $deptRoot $dept
    New-FolderIfMissing $p
    icacls $p /inheritance:r /grant:r `
        'BUILTIN\Administrators:(OI)(CI)F' `
        'NT AUTHORITY\SYSTEM:(OI)(CI)F' `
        "$nb\SG-$dept-Users:(OI)(CI)M" | Out-Null
    Write-Host "    $p -> $nb\SG-$dept-Users (Modify)" -ForegroundColor Green
}

icacls (Join-Path $ShareRoot 'Public') /inheritance:r /grant:r `
    'BUILTIN\Administrators:(OI)(CI)F' `
    'NT AUTHORITY\SYSTEM:(OI)(CI)F' `
    "$nb\SG-All-Staff:(OI)(CI)M" | Out-Null

icacls (Join-Path $ShareRoot 'Wallpaper') /inheritance:r /grant:r `
    'BUILTIN\Administrators:(OI)(CI)F' `
    'NT AUTHORITY\SYSTEM:(OI)(CI)F' `
    'NT AUTHORITY\Authenticated Users:(OI)(CI)RX' | Out-Null

Write-Host "==> Creating SMB shares" -ForegroundColor Cyan
New-ShareIfMissing -Name 'Departments' -Path $deptRoot                          -ChangeAccess 'NT AUTHORITY\Authenticated Users'
New-ShareIfMissing -Name 'Public'      -Path (Join-Path $ShareRoot 'Public')    -ChangeAccess 'NT AUTHORITY\Authenticated Users'
New-ShareIfMissing -Name 'Wallpaper$'  -Path (Join-Path $ShareRoot 'Wallpaper') -ReadAccess   'NT AUTHORITY\Authenticated Users'

Write-Host "==> Generating a corporate wallpaper image" -ForegroundColor Cyan
$wallpaper = Join-Path $ShareRoot 'Wallpaper\corp-wallpaper.jpg'
if ($RegenerateWallpaper -or -not (Test-Path $wallpaper)) {
    Add-Type -AssemblyName System.Drawing
    $bmp = New-Object System.Drawing.Bitmap 1920, 1080
    $g   = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = 'AntiAlias'
    $rect  = New-Object System.Drawing.Rectangle 0, 0, 1920, 1080
    $brush = New-Object System.Drawing.Drawing2D.LinearGradientBrush $rect, ([System.Drawing.Color]::FromArgb(10, 35, 80)), ([System.Drawing.Color]::FromArgb(0, 110, 160)), 45
    $g.FillRectangle($brush, $rect)
    $titleFont = New-Object System.Drawing.Font 'Segoe UI', 64, ([System.Drawing.FontStyle]::Bold)
    $subFont   = New-Object System.Drawing.Font 'Segoe UI', 28
    $white     = [System.Drawing.Brushes]::White
    # Centre the text horizontally: the "Fill" wallpaper style crops the sides on 4:3 / 16:10 screens
    $title = 'ITLAB CORPORATION'
    $sub   = 'This device is managed by IT. Report issues to the IT Helpdesk.'
    $tw = $g.MeasureString($title, $titleFont).Width
    $sw = $g.MeasureString($sub, $subFont).Width
    $g.DrawString($title, $titleFont, $white, [float]((1920 - $tw) / 2), [float]760)
    $g.DrawString($sub,   $subFont,   $white, [float]((1920 - $sw) / 2), [float]880)
    $bmp.Save($wallpaper, [System.Drawing.Imaging.ImageFormat]::Jpeg)
    $g.Dispose(); $bmp.Dispose()
    Write-Host "    created: $wallpaper" -ForegroundColor Green
}

Write-Host "`n==> Done." -ForegroundColor Green
Get-SmbShare | Where-Object { $_.Name -in 'Departments', 'Public', 'Wallpaper$' } | Format-Table Name, Path, FolderEnumerationMode
