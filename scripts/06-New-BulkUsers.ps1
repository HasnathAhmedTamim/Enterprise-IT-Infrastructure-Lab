<#
.SYNOPSIS
    Step 6 - Onboarding automation: bulk-create AD users from a CSV file.

.DESCRIPTION
    For every row in the CSV:
      - Builds a username as firstname.lastname (adds a number if it's already taken)
      - Creates the account in the correct department OU
      - Sets an initial password and forces a change at first logon
      - Adds the user to the department security group (SG-<Dept>-Users)
      - IT department users are also added to SG-IT-Admins
    Every result is written to logs\onboarding-<timestamp>.csv for record keeping.

    Supports -WhatIf to preview changes without touching AD.

    CSV columns: FirstName,LastName,Department,Title,Office,Phone

.EXAMPLE
    .\06-New-BulkUsers.ps1 -CsvPath ..\data\users.csv -WhatIf
    .\06-New-BulkUsers.ps1 -CsvPath ..\data\users.csv
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)]
    [ValidateScript({ Test-Path $_ })]
    [string]$CsvPath,

    [string]$RootOU  = 'ITLab',
    [string]$LogDir  = (Join-Path $PSScriptRoot '..\logs'),

    # Optional - if omitted you are prompted for it
    [SecureString]$InitialPassword
)

$ErrorActionPreference = 'Stop'
Import-Module ActiveDirectory

$domain   = Get-ADDomain
$deptBase = "OU=Departments,OU=$RootOU,$($domain.DistinguishedName)"
$upnSuffix = $domain.DNSRoot

if (-not $InitialPassword) {
    $InitialPassword = Read-Host -AsSecureString "Initial password for new users (must meet the domain password policy)"
}

function Get-UniqueSamAccountName {
    param([string]$First, [string]$Last)
    # Keep letters only, lowercase; sAMAccountName max length is 20 characters
    $clean = { param($s) ($s -replace '[^a-zA-Z]', '').ToLower() }
    $base  = "$(& $clean $First).$(& $clean $Last)"
    if ($base.Length -gt 20) { $base = $base.Substring(0, 20) }

    $candidate = $base
    $n = 1
    while (Get-ADUser -Filter "SamAccountName -eq '$candidate'" -ErrorAction SilentlyContinue) {
        $n++
        $suffix = "$n"
        $trim   = [Math]::Min($base.Length, 20 - $suffix.Length)
        $candidate = $base.Substring(0, $trim) + $suffix
    }
    return $candidate
}

if (-not (Test-Path $LogDir)) { New-Item -ItemType Directory -Path $LogDir | Out-Null }
$logFile = Join-Path $LogDir ("onboarding-{0:yyyyMMdd-HHmmss}.csv" -f (Get-Date))

$users   = Import-Csv -Path $CsvPath
$results = New-Object System.Collections.Generic.List[object]

Write-Host "==> Processing $($users.Count) users from $CsvPath" -ForegroundColor Cyan

foreach ($u in $users) {
    $first = $u.FirstName.Trim()
    $last  = $u.LastName.Trim()
    $dept  = $u.Department.Trim()
    $ouDN  = "OU=$dept,$deptBase"
    $group = "SG-$dept-Users"

    $status  = 'Created'
    $message = ''
    $sam     = ''

    try {
        if (-not (Get-ADOrganizationalUnit -Filter "DistinguishedName -eq '$ouDN'" -ErrorAction SilentlyContinue)) {
            throw "Department OU not found: $ouDN (run 04-New-OUStructure.ps1 or fix the CSV)"
        }

        $sam = Get-UniqueSamAccountName -First $first -Last $last

        # CN (Name) must be unique inside the OU; add the username if two people share a full name
        $cn = "$first $last"
        if (Get-ADUser -Filter "Name -eq '$cn'" -SearchBase $ouDN -SearchScope OneLevel -ErrorAction SilentlyContinue) {
            $cn = "$first $last ($sam)"
        }

        if ($PSCmdlet.ShouldProcess("$sam in $ouDN", 'Create AD user')) {
            $newUser = @{
                Name                  = $cn
                GivenName             = $first
                Surname               = $last
                DisplayName           = "$first $last"
                SamAccountName        = $sam
                UserPrincipalName     = "$sam@$upnSuffix"
                EmailAddress          = "$sam@$upnSuffix"
                Department            = $dept
                Title                 = $u.Title
                Office                = $u.Office
                OfficePhone           = $u.Phone
                Company               = 'ITLab Corporation'
                Path                  = $ouDN
                AccountPassword       = $InitialPassword
                ChangePasswordAtLogon = $true
                Enabled               = $true
            }
            New-ADUser @newUser

            Add-ADGroupMember -Identity $group -Members $sam
            if ($dept -eq 'IT') { Add-ADGroupMember -Identity 'SG-IT-Admins' -Members $sam }

            Write-Host ("    [OK]   {0,-20} -> {1}" -f $sam, $group) -ForegroundColor Green
        } else {
            $status = 'WhatIf'
        }
    }
    catch {
        $status  = 'Failed'
        $message = $_.Exception.Message
        Write-Host ("    [FAIL] {0} {1}: {2}" -f $first, $last, $message) -ForegroundColor Red
    }

    $results.Add([pscustomobject]@{
        Timestamp      = (Get-Date).ToString('s')
        FirstName      = $first
        LastName       = $last
        Department     = $dept
        SamAccountName = $sam
        Group          = $group
        Status         = $status
        Message        = $message
    })
}

$results | Export-Csv -Path $logFile -NoTypeInformation -Encoding UTF8

$created = @($results | Where-Object Status -eq 'Created').Count
$failed  = @($results | Where-Object Status -eq 'Failed').Count
Write-Host "`n==> Done. Created: $created  Failed: $failed  Log: $logFile" -ForegroundColor Cyan
$results | Format-Table SamAccountName, Department, Group, Status -AutoSize
