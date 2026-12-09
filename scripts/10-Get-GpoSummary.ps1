<#
.SYNOPSIS
    Step 10 - Document the Group Policy configuration as a single readable HTML page.

.DESCRIPTION
    For every lab GPO: where it is linked, its status, and the registry-based settings it
    applies. Also shows the domain password/lockout policy, fine-grained password policies
    and the drive maps (with their group targeting) from Group Policy Preferences.

    Output: reports\gpo-summary-<timestamp>.html

.EXAMPLE
    .\10-Get-GpoSummary.ps1
#>
[CmdletBinding()]
param(
    [string]$RootOU = 'ITLab',
    [string]$OutDir = (Join-Path $PSScriptRoot '..\reports')
)

$ErrorActionPreference = 'Stop'
Import-Module ActiveDirectory
Import-Module GroupPolicy

$domain = Get-ADDomain
$rootDN = "OU=$RootOU,$($domain.DistinguishedName)"
$sysvol = "\\$($domain.DNSRoot)\SYSVOL\$($domain.DNSRoot)\Policies"

# ---- Where each GPO is linked ----
$targets = @($domain.DistinguishedName) + @(Get-ADOrganizationalUnit -Filter * -SearchBase $rootDN | Select-Object -ExpandProperty DistinguishedName)
$links = foreach ($t in $targets) {
    foreach ($l in (Get-GPInheritance -Target $t).GpoLinks) {
        [pscustomobject]@{
            GPO       = $l.DisplayName
            LinkedTo  = ($t -replace ",$([regex]::Escape($domain.DistinguishedName))$", '') -replace '^DC=.*', "(domain) $($domain.DNSRoot)"
            Enabled   = $l.Enabled
            Enforced  = $l.Enforced
        }
    }
}

# ---- Registry-based settings per GPO ----
function Get-GpoRegistrySettings([string]$Name) {
    $roots = 'HKLM\Software\Policies', 'HKLM\Software\Microsoft\Windows\CurrentVersion\Policies',
             'HKCU\Software\Policies', 'HKCU\Software\Microsoft\Windows\CurrentVersion\Policies'
    foreach ($r in $roots) {
        $stack = New-Object System.Collections.Stack; $stack.Push($r)
        while ($stack.Count) {
            $k = $stack.Pop()
            $vals = Get-GPRegistryValue -Name $Name -Key $k -ErrorAction SilentlyContinue
            foreach ($v in $vals) {
                if ($v.ValueName) { [pscustomobject]@{ GPO = $Name; Key = $v.FullKeyPath; Value = $v.ValueName; Data = "$($v.Value)" } }
                elseif ($v.FullKeyPath -and $v.FullKeyPath -ne $k) { $stack.Push($v.FullKeyPath) }
            }
        }
    }
}
$labGpos  = Get-GPO -All | Where-Object { $_.DisplayName -match '^(COMP|USR) - ' } | Sort-Object DisplayName
$settings = foreach ($g in $labGpos) { Get-GpoRegistrySettings $g.DisplayName }

# ---- Password policies ----
$pp = Get-ADDefaultDomainPasswordPolicy
$pwd = [pscustomobject]@{
    'Min length' = $pp.MinPasswordLength; 'Complexity' = $pp.ComplexityEnabled; 'History' = $pp.PasswordHistoryCount
    'Max age (days)' = $pp.MaxPasswordAge.Days; 'Min age (days)' = $pp.MinPasswordAge.Days
    'Lockout after' = $pp.LockoutThreshold; 'Lockout (min)' = $pp.LockoutDuration.TotalMinutes
}
$pso = Get-ADFineGrainedPasswordPolicy -Filter * | ForEach-Object {
    [pscustomobject]@{
        Name = $_.Name; 'Applies to' = (($_.AppliesTo | ForEach-Object { (Get-ADObject $_).Name }) -join ', ')
        'Min length' = $_.MinPasswordLength; 'Lockout after' = $_.LockoutThreshold; 'Max age (days)' = $_.MaxPasswordAge.Days; Precedence = $_.Precedence
    }
}

# ---- Drive maps (Group Policy Preferences) ----
$drives = foreach ($g in $labGpos) {
    $xmlPath = Join-Path $sysvol "{$($g.Id)}\User\Preferences\Drives\Drives.xml"
    if (Test-Path $xmlPath) {
        foreach ($d in ([xml](Get-Content $xmlPath -Raw)).Drives.Drive) {
            [pscustomobject]@{
                GPO = $g.DisplayName; Drive = $d.name; Path = $d.Properties.path; Label = $d.Properties.label
                'Targeted to' = if ($d.Filters.FilterGroup) { $d.Filters.FilterGroup.name } else { 'Everyone' }
            }
        }
    }
}

$css = @'
<style>
 body { font-family: Segoe UI, Arial, sans-serif; margin: 28px; color: #1f2937; }
 h1 { color: #0a2350; margin-bottom: 4px; } .meta { color: #6b7280; }
 h2 { color: #0a5a8a; border-bottom: 2px solid #e5e7eb; padding-bottom: 4px; margin-top: 26px; }
 table { border-collapse: collapse; width: 100%; font-size: 13px; }
 th { background: #0a2350; color: #fff; text-align: left; padding: 6px 9px; }
 td { border-bottom: 1px solid #e5e7eb; padding: 6px 9px; } tr:nth-child(even) td { background: #f9fafb; }
</style>
'@
function Section([string]$Title, $Data) {
    if (-not $Data) { return "<h2>$Title</h2><p class='meta'>None</p>" }
    "<h2>$Title</h2>" + ($Data | ConvertTo-Html -Fragment)
}
$body = @(
    "<h1>Group Policy Summary - $($domain.DNSRoot)</h1>"
    "<p class='meta'>Generated $(Get-Date -Format 'yyyy-MM-dd HH:mm') on $env:COMPUTERNAME</p>"
    Section 'GPO links' $links
    Section 'Domain password and lockout policy (Default Domain Policy)' $pwd
    Section 'Fine-grained password policies' $pso
    Section 'Drive maps (Group Policy Preferences)' $drives
    Section 'Registry-based settings' $settings
) -join "`n"

if (-not (Test-Path $OutDir)) { New-Item -ItemType Directory -Path $OutDir | Out-Null }
$out = Join-Path $OutDir ("gpo-summary-{0:yyyyMMdd-HHmmss}.html" -f (Get-Date))
ConvertTo-Html -Head $css -Body $body -Title 'GPO Summary' | Set-Content -Path $out -Encoding UTF8
Write-Host "==> GPO summary saved: $out" -ForegroundColor Green
