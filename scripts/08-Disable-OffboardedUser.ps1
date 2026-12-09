<#
.SYNOPSIS
    Step 8 - Offboarding / technical clearance for an employee who is leaving.

.DESCRIPTION
    For the given user:
      1. Records their current group memberships (for audit)
      2. Disables the account
      3. Resets the password to a random value
      4. Removes them from every group except Domain Users
      5. Stamps the description with the exit date and ticket number
      6. Moves the account to the 'Disabled Users' OU
    Writes a clearance record to logs\offboarding-<user>-<timestamp>.txt

    Supports -WhatIf.

.EXAMPLE
    .\08-Disable-OffboardedUser.ps1 -SamAccountName rahim.uddin -Ticket INC-1042 -WhatIf
    .\08-Disable-OffboardedUser.ps1 -SamAccountName rahim.uddin -Ticket INC-1042
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)][string]$SamAccountName,
    [string]$Ticket = 'N/A',
    [string]$RootOU = 'ITLab',
    [string]$LogDir = (Join-Path $PSScriptRoot '..\logs')
)

$ErrorActionPreference = 'Stop'
Import-Module ActiveDirectory
Add-Type -AssemblyName System.Web

$domainDN   = (Get-ADDomain).DistinguishedName
$disabledOU = "OU=Disabled Users,OU=$RootOU,$domainDN"

$user   = Get-ADUser -Identity $SamAccountName -Properties MemberOf, Department, Title, Description
$groups = $user.MemberOf | ForEach-Object { (Get-ADGroup -Identity $_).Name }
$today  = Get-Date -Format 'yyyy-MM-dd'

Write-Host "==> Offboarding $($user.Name) ($SamAccountName) - $($user.Department), $($user.Title)" -ForegroundColor Cyan

if ($PSCmdlet.ShouldProcess($SamAccountName, 'Disable, strip groups, move to Disabled Users')) {
    Disable-ADAccount -Identity $user

    $randomPw = [System.Web.Security.Membership]::GeneratePassword(24, 6)
    Set-ADAccountPassword -Identity $user -Reset -NewPassword (ConvertTo-SecureString $randomPw -AsPlainText -Force)

    foreach ($g in $user.MemberOf) {
        Remove-ADGroupMember -Identity $g -Members $user -Confirm:$false
    }

    Set-ADUser -Identity $user -Description "Disabled $today - Ticket $Ticket - by $env:USERNAME"
    Move-ADObject -Identity $user.DistinguishedName -TargetPath $disabledOU

    if (-not (Test-Path $LogDir)) { New-Item -ItemType Directory -Path $LogDir | Out-Null }
    $logFile = Join-Path $LogDir ("offboarding-{0}-{1:yyyyMMdd-HHmmss}.txt" -f $SamAccountName, (Get-Date))
    @"
TECHNICAL CLEARANCE RECORD
--------------------------
Date           : $today
Ticket         : $Ticket
Performed by   : $env:USERDOMAIN\$env:USERNAME
User           : $($user.Name) ($SamAccountName)
Department     : $($user.Department)
Title          : $($user.Title)

Actions
[x] Account disabled
[x] Password reset to random value
[x] Removed from groups: $(if ($groups) { $groups -join ', ' } else { '(none)' })
[x] Moved to: $disabledOU

Manual checklist (IT)
[ ] Laptop / charger / accessories returned and recorded in asset register
[ ] Mailbox converted to shared or forwarded to manager
[ ] VPN / remote access revoked
[ ] Third-party SaaS accounts removed
[ ] HR notified - clearance complete
"@ | Set-Content -Path $logFile -Encoding UTF8

    Write-Host "==> Done. Clearance record: $logFile" -ForegroundColor Green
}
