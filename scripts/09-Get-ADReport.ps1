<#
.SYNOPSIS
    Step 9 - Generate an Active Directory health / audit report (HTML).

.DESCRIPTION
    Reports:
      - Users per department
      - Disabled accounts
      - Locked-out accounts
      - Users who never logged on / haven't logged on in 30+ days
      - Computers in the domain
      - Group memberships of the SG-* security groups
      - GPOs and when they were last modified
    Output: reports\ad-report-<timestamp>.html (open it in a browser - good for screenshots)

.EXAMPLE
    .\09-Get-ADReport.ps1
#>
[CmdletBinding()]
param(
    [string]$RootOU    = 'ITLab',
    [int]   $StaleDays = 30,
    [string]$OutDir    = (Join-Path $PSScriptRoot '..\reports'),
    [switch]$NoOpen
)

$ErrorActionPreference = 'Stop'
Import-Module ActiveDirectory
Import-Module GroupPolicy

$domain = Get-ADDomain
$rootDN = "OU=$RootOU,$($domain.DistinguishedName)"
$cutoff = (Get-Date).AddDays(-$StaleDays)

$users = Get-ADUser -Filter * -SearchBase $rootDN -Properties Department, Title, Enabled, LockedOut, LastLogonDate, WhenCreated

$byDept = $users | Where-Object Enabled | Group-Object Department |
    Select-Object @{n='Department';e={$_.Name}}, @{n='Active users';e={$_.Count}}

$disabled = $users | Where-Object { -not $_.Enabled } |
    Select-Object Name, SamAccountName, Department, DistinguishedName

$locked = Search-ADAccount -LockedOut -UsersOnly |
    Select-Object Name, SamAccountName, LastLogonDate

$stale = $users | Where-Object { $_.Enabled -and ($null -eq $_.LastLogonDate -or $_.LastLogonDate -lt $cutoff) } |
    Select-Object Name, SamAccountName, Department, @{n='LastLogon';e={ if ($_.LastLogonDate) { $_.LastLogonDate } else { 'Never' } }}

$computers = Get-ADComputer -Filter * -Properties OperatingSystem, IPv4Address, LastLogonDate |
    Select-Object Name, OperatingSystem, IPv4Address, LastLogonDate, DistinguishedName

$groups = Get-ADGroup -Filter "Name -like 'SG-*'" | ForEach-Object {
    $members = Get-ADGroupMember -Identity $_ | Select-Object -ExpandProperty Name
    [pscustomobject]@{ Group = $_.Name; Members = $members.Count; Names = ($members -join ', ') }
}

$gpos = Get-GPO -All | Sort-Object DisplayName |
    Select-Object DisplayName, GpoStatus, CreationTime, ModificationTime

$css = @'
<style>
 body { font-family: Segoe UI, Arial, sans-serif; margin: 32px; color: #1f2937; }
 h1 { color: #0a2350; margin-bottom: 4px; }
 h2 { color: #0a5a8a; border-bottom: 2px solid #e5e7eb; padding-bottom: 4px; margin-top: 32px; }
 table { border-collapse: collapse; width: 100%; font-size: 14px; }
 th { background: #0a2350; color: #fff; text-align: left; padding: 6px 10px; }
 td { border-bottom: 1px solid #e5e7eb; padding: 6px 10px; }
 tr:nth-child(even) td { background: #f9fafb; }
 .meta { color: #6b7280; }
</style>
'@

function ConvertTo-Section([string]$Title, $Data) {
    if (-not $Data) { return "<h2>$Title</h2><p class='meta'>None</p>" }
    return "<h2>$Title</h2>" + ($Data | ConvertTo-Html -Fragment)
}

$body = @(
    "<h1>Active Directory Report - $($domain.DNSRoot)</h1>"
    "<p class='meta'>Generated $(Get-Date -Format 'yyyy-MM-dd HH:mm') on $env:COMPUTERNAME | Total users: $($users.Count) | Computers: $(@($computers).Count)</p>"
    ConvertTo-Section 'Active users by department' $byDept
    ConvertTo-Section 'Security groups' $groups
    ConvertTo-Section 'Disabled accounts' $disabled
    ConvertTo-Section 'Locked-out accounts' $locked
    ConvertTo-Section "Stale accounts (no logon in $StaleDays+ days)" $stale
    ConvertTo-Section 'Computers' $computers
    ConvertTo-Section 'Group Policy Objects' $gpos
) -join "`n"

if (-not (Test-Path $OutDir)) { New-Item -ItemType Directory -Path $OutDir | Out-Null }
$outFile = Join-Path $OutDir ("ad-report-{0:yyyyMMdd-HHmmss}.html" -f (Get-Date))
ConvertTo-Html -Head $css -Body $body -Title 'AD Report' | Set-Content -Path $outFile -Encoding UTF8

Write-Host "==> Report saved: $outFile" -ForegroundColor Green
# Only open a browser when someone is at the console (not in a remote/automated session)
if (-not $NoOpen -and -not $PSSenderInfo) { Invoke-Item $outFile }
