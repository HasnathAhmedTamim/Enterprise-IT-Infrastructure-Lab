<#
.SYNOPSIS
    Step 4 - Build the Organizational Unit (OU) structure and security groups.

.DESCRIPTION
    Creates:
      ITLab
      ├── Departments
      │   ├── Ops
      │   ├── HR
      │   └── IT
      ├── Groups
      ├── Workstations      <- new domain-joined computers land here (redircmp)
      ├── Servers
      └── Disabled Users    <- offboarded accounts are moved here

    Security groups (Global):
      SG-Ops-Users, SG-HR-Users, SG-IT-Users, SG-IT-Admins, SG-All-Staff
    Department groups are nested inside SG-All-Staff.

    Safe to run more than once - existing objects are skipped.

.EXAMPLE
    .\04-New-OUStructure.ps1
#>
[CmdletBinding()]
param(
    [string]  $RootOU      = 'ITLab',
    [string[]]$Departments = @('Ops', 'HR', 'IT')
)

$ErrorActionPreference = 'Stop'
Import-Module ActiveDirectory
$domainDN = (Get-ADDomain).DistinguishedName

function New-OUIfMissing {
    param([string]$Name, [string]$ParentDN, [string]$Description = '')
    $dn = "OU=$Name,$ParentDN"
    $existing = Get-ADOrganizationalUnit -Filter "Name -eq '$Name'" -SearchBase $ParentDN -SearchScope OneLevel -ErrorAction SilentlyContinue
    if ($existing) {
        Write-Host "    exists : $dn" -ForegroundColor DarkGray
    } else {
        New-ADOrganizationalUnit -Name $Name -Path $ParentDN -Description $Description -ProtectedFromAccidentalDeletion $true
        Write-Host "    created: $dn" -ForegroundColor Green
    }
    return $dn
}

function New-GroupIfMissing {
    param([string]$Name, [string]$Path, [string]$Description)
    if (Get-ADGroup -Filter "Name -eq '$Name'" -ErrorAction SilentlyContinue) {
        Write-Host "    exists : $Name" -ForegroundColor DarkGray
    } else {
        New-ADGroup -Name $Name -SamAccountName $Name -GroupScope Global -GroupCategory Security `
                    -Path $Path -Description $Description
        Write-Host "    created: $Name" -ForegroundColor Green
    }
}

Write-Host "==> Creating OUs" -ForegroundColor Cyan
$rootDN   = New-OUIfMissing -Name $RootOU        -ParentDN $domainDN -Description 'Lab company root'
$deptDN   = New-OUIfMissing -Name 'Departments'  -ParentDN $rootDN   -Description 'User accounts by department'
$groupsDN = New-OUIfMissing -Name 'Groups'       -ParentDN $rootDN   -Description 'Security groups'
$wsDN     = New-OUIfMissing -Name 'Workstations' -ParentDN $rootDN   -Description 'Domain-joined client PCs'
$null     = New-OUIfMissing -Name 'Servers'      -ParentDN $rootDN   -Description 'Member servers'
$null     = New-OUIfMissing -Name 'Disabled Users' -ParentDN $rootDN -Description 'Offboarded accounts awaiting deletion'

foreach ($dept in $Departments) {
    $null = New-OUIfMissing -Name $dept -ParentDN $deptDN -Description "$dept department users"
}

Write-Host "==> Creating security groups" -ForegroundColor Cyan
New-GroupIfMissing -Name 'SG-All-Staff' -Path $groupsDN -Description 'All employees'
foreach ($dept in $Departments) {
    New-GroupIfMissing -Name "SG-$dept-Users" -Path $groupsDN -Description "$dept department members"
}
New-GroupIfMissing -Name 'SG-IT-Admins' -Path $groupsDN -Description 'IT staff with elevated rights on workstations'

Write-Host "==> Nesting department groups into SG-All-Staff" -ForegroundColor Cyan
$allStaffMembers = Get-ADGroupMember -Identity 'SG-All-Staff' | Select-Object -ExpandProperty SamAccountName
foreach ($dept in $Departments) {
    $g = "SG-$dept-Users"
    if ($allStaffMembers -notcontains $g) {
        Add-ADGroupMember -Identity 'SG-All-Staff' -Members $g
        Write-Host "    nested : $g -> SG-All-Staff" -ForegroundColor Green
    }
}

Write-Host "==> Redirecting default Computers container to $wsDN" -ForegroundColor Cyan
# New computers joined to the domain will be created in the Workstations OU, so GPOs linked there apply immediately.
redircmp $wsDN

Write-Host "`n==> Done. OU tree:" -ForegroundColor Green
Get-ADOrganizationalUnit -Filter * -SearchBase $rootDN |
    Sort-Object DistinguishedName |
    Format-Table Name, DistinguishedName -AutoSize
