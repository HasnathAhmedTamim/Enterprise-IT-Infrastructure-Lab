<#
.SYNOPSIS
    Step 7 - Create, configure and link Group Policy Objects.

.DESCRIPTION
    GPO                               Linked to             What it does
    --------------------------------  --------------------  ---------------------------------------------
    COMP - Block USB Storage          Workstations OU       Denies all access to removable storage
    COMP - Screen Lock 10 min         Workstations OU       Locks the PC after 10 minutes of inactivity
    USR - Corporate Wallpaper         Departments OU        Forces the company wallpaper from \\DC01\Wallpaper$
    USR - Drive Mappings              Departments OU        Created empty - add the drive maps in the GUI
                                                            (Group Policy Preferences, see docs/01 guide)
    USR - Ops Restrictions            Departments\Ops OU    Hides Control Panel/Settings for Ops users

    Password policy:
      - Domain-wide policy is set in the Default Domain Policy (GUI step, see guide)
      - A stricter Fine-Grained Password Policy (PSO) is applied to SG-IT-Admins by this script

    Safe to run more than once.

.EXAMPLE
    .\07-Configure-GPOs.ps1
#>
[CmdletBinding()]
param(
    [string]$RootOU        = 'ITLab',
    [string]$WallpaperPath = "\\$env:COMPUTERNAME\Wallpaper$\corp-wallpaper.jpg"
)

$ErrorActionPreference = 'Stop'
Import-Module ActiveDirectory
Import-Module GroupPolicy

$domain   = Get-ADDomain
$rootDN   = "OU=$RootOU,$($domain.DistinguishedName)"
$wsOU     = "OU=Workstations,$rootDN"
$deptOU   = "OU=Departments,$rootDN"
$opsOU    = "OU=Ops,$deptOU"

function Get-OrCreateGpo {
    param([string]$Name, [string]$Comment)
    $gpo = Get-GPO -Name $Name -ErrorAction SilentlyContinue
    if ($gpo) {
        Write-Host "    exists : $Name" -ForegroundColor DarkGray
    } else {
        $gpo = New-GPO -Name $Name -Comment $Comment
        Write-Host "    created: $Name" -ForegroundColor Green
    }
    return $gpo
}

function Add-GpoLinkIfMissing {
    param([string]$Name, [string]$Target)
    $linked = (Get-GPInheritance -Target $Target).GpoLinks | Where-Object DisplayName -eq $Name
    if ($linked) {
        Write-Host "    linked : $Name -> $Target (already)" -ForegroundColor DarkGray
    } else {
        New-GPLink -Name $Name -Target $Target -LinkEnabled Yes | Out-Null
        Write-Host "    linked : $Name -> $Target" -ForegroundColor Green
    }
}

# ---------- Computer policies ----------
Write-Host "==> COMP - Block USB Storage" -ForegroundColor Cyan
$null = Get-OrCreateGpo -Name 'COMP - Block USB Storage' -Comment 'Computer Config > Admin Templates > System > Removable Storage Access > All Removable Storage classes: Deny all access'
Set-GPRegistryValue -Name 'COMP - Block USB Storage' `
    -Key 'HKLM\Software\Policies\Microsoft\Windows\RemovableStorageDevices' `
    -ValueName 'Deny_All' -Type DWord -Value 1 | Out-Null
Add-GpoLinkIfMissing -Name 'COMP - Block USB Storage' -Target $wsOU

Write-Host "==> COMP - Screen Lock 10 min" -ForegroundColor Cyan
$null = Get-OrCreateGpo -Name 'COMP - Screen Lock 10 min' -Comment 'Interactive logon: Machine inactivity limit = 600 seconds'
Set-GPRegistryValue -Name 'COMP - Screen Lock 10 min' `
    -Key 'HKLM\Software\Microsoft\Windows\CurrentVersion\Policies\System' `
    -ValueName 'InactivityTimeoutSecs' -Type DWord -Value 600 | Out-Null
Add-GpoLinkIfMissing -Name 'COMP - Screen Lock 10 min' -Target $wsOU

# ---------- User policies ----------
Write-Host "==> USR - Corporate Wallpaper" -ForegroundColor Cyan
$null = Get-OrCreateGpo -Name 'USR - Corporate Wallpaper' -Comment 'User Config > Admin Templates > Desktop > Desktop > Desktop Wallpaper'
Set-GPRegistryValue -Name 'USR - Corporate Wallpaper' `
    -Key 'HKCU\Software\Microsoft\Windows\CurrentVersion\Policies\System' `
    -ValueName 'Wallpaper' -Type String -Value $WallpaperPath | Out-Null
# 4 = Fill
Set-GPRegistryValue -Name 'USR - Corporate Wallpaper' `
    -Key 'HKCU\Software\Microsoft\Windows\CurrentVersion\Policies\System' `
    -ValueName 'WallpaperStyle' -Type String -Value '4' | Out-Null
Add-GpoLinkIfMissing -Name 'USR - Corporate Wallpaper' -Target $deptOU

Write-Host "==> USR - Drive Mappings (configure drive maps in GPMC - see guide)" -ForegroundColor Cyan
$null = Get-OrCreateGpo -Name 'USR - Drive Mappings' -Comment 'User Config > Preferences > Windows Settings > Drive Maps. P: = \\DC01\Public, S: = \\DC01\Departments\<Dept> with item-level targeting by SG-<Dept>-Users'
Add-GpoLinkIfMissing -Name 'USR - Drive Mappings' -Target $deptOU

Write-Host "==> USR - Ops Restrictions" -ForegroundColor Cyan
$null = Get-OrCreateGpo -Name 'USR - Ops Restrictions' -Comment 'User Config > Admin Templates > Control Panel > Prohibit access to Control Panel and PC settings'
Set-GPRegistryValue -Name 'USR - Ops Restrictions' `
    -Key 'HKCU\Software\Microsoft\Windows\CurrentVersion\Policies\Explorer' `
    -ValueName 'NoControlPanel' -Type DWord -Value 1 | Out-Null
Add-GpoLinkIfMissing -Name 'USR - Ops Restrictions' -Target $opsOU

# ---------- Fine-Grained Password Policy ----------
Write-Host "==> Fine-Grained Password Policy for SG-IT-Admins" -ForegroundColor Cyan
if (-not (Get-ADFineGrainedPasswordPolicy -Filter "Name -eq 'PSO-IT-Admins'" -ErrorAction SilentlyContinue)) {
    New-ADFineGrainedPasswordPolicy -Name 'PSO-IT-Admins' `
        -Precedence 10 `
        -MinPasswordLength 14 `
        -ComplexityEnabled $true `
        -PasswordHistoryCount 24 `
        -MaxPasswordAge (New-TimeSpan -Days 60) `
        -MinPasswordAge (New-TimeSpan -Days 1) `
        -LockoutThreshold 3 `
        -LockoutDuration (New-TimeSpan -Minutes 30) `
        -LockoutObservationWindow (New-TimeSpan -Minutes 30) `
        -ReversibleEncryptionEnabled $false `
        -Description 'Stricter password rules for privileged IT accounts'
    Add-ADFineGrainedPasswordPolicySubject -Identity 'PSO-IT-Admins' -Subjects 'SG-IT-Admins'
    Write-Host "    created: PSO-IT-Admins -> SG-IT-Admins" -ForegroundColor Green
} else {
    Write-Host "    exists : PSO-IT-Admins" -ForegroundColor DarkGray
}

Write-Host "`n==> Current domain-wide password policy (edit in Default Domain Policy):" -ForegroundColor Yellow
Get-ADDefaultDomainPasswordPolicy | Format-List MinPasswordLength, ComplexityEnabled, MaxPasswordAge, PasswordHistoryCount, LockoutThreshold

Write-Host "==> GPO links:" -ForegroundColor Green
foreach ($t in @($wsOU, $deptOU, $opsOU)) {
    $links = (Get-GPInheritance -Target $t).GpoLinks
    foreach ($l in $links) { "{0,-40} {1}" -f $l.DisplayName, $t }
}

Write-Host "`nNext: on the client run 'gpupdate /force', then 'gpresult /r' to confirm the policies applied." -ForegroundColor Cyan
