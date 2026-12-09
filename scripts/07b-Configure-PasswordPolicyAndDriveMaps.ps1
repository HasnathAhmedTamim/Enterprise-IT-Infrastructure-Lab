<#
.SYNOPSIS
    Step 7b - Settings that have no built-in PowerShell cmdlet:
      1. Domain password + account lockout policy in the Default Domain Policy
      2. Drive mappings (Group Policy Preferences) with item-level targeting by group

.DESCRIPTION
    Both are normally configured in the Group Policy Management Editor. This script writes
    the same files the editor would write in SYSVOL, registers the client-side extension
    and bumps the GPO version so clients pick up the change.

      Default Domain Policy  -> Machine\Microsoft\Windows NT\SecEdit\GptTmpl.inf  [System Access]
      USR - Drive Mappings   -> User\Preferences\Drives\Drives.xml

    Drive maps:
      P:  \\DC01\Public                    everyone
      S:  \\DC01\Departments\<Dept>        only members of SG-<Dept>-Users

    Safe to run more than once.

.EXAMPLE
    .\07b-Configure-PasswordPolicyAndDriveMaps.ps1
#>
[CmdletBinding()]
param(
    [string]  $FileServer  = $env:COMPUTERNAME,
    [string[]]$Departments = @('Ops', 'HR', 'IT'),

    [int]$MinPasswordLength    = 10,
    [int]$PasswordHistory      = 10,
    [int]$MaxPasswordAgeDays   = 90,
    [int]$MinPasswordAgeDays   = 1,
    [int]$LockoutThreshold     = 5,
    [int]$LockoutMinutes       = 15
)

$ErrorActionPreference = 'Stop'
Import-Module ActiveDirectory
Import-Module GroupPolicy

$domain = Get-ADDomain
$sysvolPolicies = "\\$($domain.DNSRoot)\SYSVOL\$($domain.DNSRoot)\Policies"

function Step-GpoVersion {
    <# Increments the user or computer half of the GPO version in both AD and GPT.INI #>
    param([guid]$GpoId, [ValidateSet('User', 'Computer')][string]$Part)
    $dn  = "CN={$GpoId},CN=Policies,CN=System,$($domain.DistinguishedName)"
    $ver = [int](Get-ADObject -Identity $dn -Properties versionNumber).versionNumber
    $user = $ver -shr 16; $comp = $ver -band 0xFFFF
    if ($Part -eq 'User') { $user++ } else { $comp++ }
    $new = ($user -shl 16) -bor $comp
    Set-ADObject -Identity $dn -Replace @{ versionNumber = $new }

    $ini = Join-Path $sysvolPolicies "{$GpoId}\GPT.INI"
    $content = Get-Content $ini
    if ($content -match '^Version=') { $content = $content -replace '^Version=\d+', "Version=$new" }
    else { $content += "Version=$new" }
    Set-Content -Path $ini -Value $content -Encoding ASCII
    return $new
}

function Add-GpoExtension {
    <# Registers client-side extension GUID pairs on the GPO so clients process the new settings #>
    param([guid]$GpoId, [ValidateSet('User', 'Computer')][string]$Part, [string[]]$Pairs)
    $dn   = "CN={$GpoId},CN=Policies,CN=System,$($domain.DistinguishedName)"
    $attr = if ($Part -eq 'User') { 'gPCUserExtensionNames' } else { 'gPCMachineExtensionNames' }
    $cur  = [string](Get-ADObject -Identity $dn -Properties $attr).$attr
    $set  = [System.Collections.Generic.List[string]]::new()
    foreach ($m in [regex]::Matches($cur, '\[[^\]]+\]')) { $set.Add($m.Value.ToUpper()) }
    foreach ($p in $Pairs) { if (-not $set.Contains($p.ToUpper())) { $set.Add($p.ToUpper()) } }
    $sorted = ($set | Sort-Object) -join ''
    Set-ADObject -Identity $dn -Replace @{ $attr = $sorted }
}

# ======================================================================
# 1. Password + lockout policy in the Default Domain Policy
# ======================================================================
Write-Host "==> Default Domain Policy: password and lockout settings" -ForegroundColor Cyan
$ddp = Get-GPO -Name 'Default Domain Policy'
$inf = Join-Path $sysvolPolicies "{$($ddp.Id)}\Machine\Microsoft\Windows NT\SecEdit\GptTmpl.inf"

$wanted = [ordered]@{
    MinimumPasswordAge  = $MinPasswordAgeDays
    MaximumPasswordAge  = $MaxPasswordAgeDays
    MinimumPasswordLength = $MinPasswordLength
    PasswordComplexity  = 1
    PasswordHistorySize = $PasswordHistory
    LockoutBadCount     = $LockoutThreshold
    ResetLockoutCount   = $LockoutMinutes
    LockoutDuration     = $LockoutMinutes
}

$lines = [System.Collections.Generic.List[string]]::new()
$lines.AddRange([string[]](Get-Content -Path $inf -Encoding Unicode))
$start = $lines.IndexOf('[System Access]')
if ($start -lt 0) { throw "[System Access] section not found in $inf" }
$end = $start + 1
while ($end -lt $lines.Count -and $lines[$end] -notmatch '^\[') { $end++ }

foreach ($key in $wanted.Keys) {
    $line = "$key = $($wanted[$key])"
    $idx = -1
    for ($i = $start + 1; $i -lt $end; $i++) { if ($lines[$i] -match "^$key\s*=") { $idx = $i; break } }
    if ($idx -ge 0) { $lines[$idx] = $line }
    else { $lines.Insert($end, $line); $end++ }
    Write-Host ("    {0,-22} = {1}" -f $key, $wanted[$key]) -ForegroundColor Green
}
Set-Content -Path $inf -Value $lines -Encoding Unicode
$v = Step-GpoVersion -GpoId $ddp.Id -Part Computer
Write-Host "    GPO version -> $v" -ForegroundColor DarkGray

# ======================================================================
# 2. Drive mappings (Group Policy Preferences)
# ======================================================================
Write-Host "==> USR - Drive Mappings: writing Drives.xml" -ForegroundColor Cyan
$dm = Get-GPO -Name 'USR - Drive Mappings'
$drivesDir = Join-Path $sysvolPolicies "{$($dm.Id)}\User\Preferences\Drives"
New-Item -ItemType Directory -Force -Path $drivesDir | Out-Null

$now = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')
function New-DriveXml {
    param([string]$Letter, [string]$Path, [string]$Label, [string]$GroupName)
    $uid = '{' + ([guid]::NewGuid().ToString().ToUpper()) + '}'
    $filter = ''
    if ($GroupName) {
        $sid = (Get-ADGroup -Identity $GroupName).SID.Value
        $filter = "<Filters><FilterGroup bool=`"AND`" not=`"0`" name=`"$($domain.NetBIOSName)\$GroupName`" sid=`"$sid`" userContext=`"1`" primaryGroup=`"0`" localGroup=`"0`"/></Filters>"
    }
    @"
  <Drive clsid="{935D1B74-9CB8-4e3c-9914-7DD559B7A417}" name="${Letter}:" status="${Letter}:" image="2" changed="$now" uid="$uid" bypassErrors="1">
    <Properties action="U" thisDrive="NOCHANGE" allDrives="NOCHANGE" userName="" path="$Path" label="$Label" persistent="1" useLetter="1" letter="$Letter"/>
    $filter
  </Drive>
"@
}

$items = @(New-DriveXml -Letter 'P' -Path "\\$FileServer\Public" -Label 'Public')
Write-Host "    P: -> \\$FileServer\Public (everyone)" -ForegroundColor Green
foreach ($d in $Departments) {
    $items += New-DriveXml -Letter 'S' -Path "\\$FileServer\Departments\$d" -Label "$d Shared" -GroupName "SG-$d-Users"
    Write-Host "    S: -> \\$FileServer\Departments\$d (SG-$d-Users only)" -ForegroundColor Green
}

$xml = @"
<?xml version="1.0" encoding="utf-8"?>
<Drives clsid="{8FDDCC1A-0C3C-43cd-A6B4-71A6DF20DA8C}">
$($items -join "`r`n")
</Drives>
"@
[System.IO.File]::WriteAllText((Join-Path $drivesDir 'Drives.xml'), $xml, (New-Object System.Text.UTF8Encoding($false)))

# Drive Maps client-side extension + its admin tool extension
Add-GpoExtension -GpoId $dm.Id -Part User -Pairs @(
    '[{00000000-0000-0000-0000-000000000000}{2EA1A81B-48E5-45E9-8BB7-A6E3AC170006}]',
    '[{5794DAFD-BE60-433F-88A2-1A31939AC01F}{2EA1A81B-48E5-45E9-8BB7-A6E3AC170006}]'
)
$v = Step-GpoVersion -GpoId $dm.Id -Part User
Write-Host "    GPO version -> $v" -ForegroundColor DarkGray

Write-Host "`n==> Effective domain password policy:" -ForegroundColor Yellow
gpupdate /target:computer /force | Out-Null
Get-ADDefaultDomainPasswordPolicy | Format-List MinPasswordLength, ComplexityEnabled, PasswordHistoryCount, MaxPasswordAge, MinPasswordAge, LockoutThreshold, LockoutDuration
