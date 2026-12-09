<#
.SYNOPSIS
    Step 2 - Install Active Directory Domain Services and promote this server
    to the first Domain Controller of a new forest.

.DESCRIPTION
    - Installs the AD DS role and management tools
    - Creates a new forest/domain (default: itlab.local) with integrated DNS
    - Prompts for the DSRM (Directory Services Restore Mode) password
    - The server restarts automatically when promotion finishes

.EXAMPLE
    .\02-Install-ADDS.ps1
    .\02-Install-ADDS.ps1 -DomainName corp.example.local -NetbiosName CORP
#>
[CmdletBinding()]
param(
    [string]$DomainName  = 'itlab.local',
    [string]$NetbiosName = 'ITLAB',
    # Optional - if omitted you are prompted for it
    [SecureString]$SafeModePassword
)

$ErrorActionPreference = 'Stop'

Write-Host "==> Installing AD DS role..." -ForegroundColor Cyan
Install-WindowsFeature -Name AD-Domain-Services -IncludeManagementTools | Out-Null

Import-Module ADDSDeployment

$dsrm = $SafeModePassword
if (-not $dsrm) { $dsrm = Read-Host -AsSecureString "Enter a DSRM (Safe Mode) password" }

Write-Host "==> Promoting to Domain Controller for '$DomainName'. The server will restart." -ForegroundColor Yellow
# WinThreshold = Windows Server 2016 functional level (highest level available for 2022)
Install-ADDSForest `
    -DomainName $DomainName `
    -DomainNetbiosName $NetbiosName `
    -ForestMode 'WinThreshold' `
    -DomainMode 'WinThreshold' `
    -InstallDns `
    -SafeModeAdministratorPassword $dsrm `
    -NoRebootOnCompletion:$false `
    -Force
