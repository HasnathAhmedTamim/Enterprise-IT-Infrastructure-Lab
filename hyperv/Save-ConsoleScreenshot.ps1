<#
.SYNOPSIS
    Open an MMC console inside a lab VM, expand it to a given tree path and save a screenshot.

.DESCRIPTION
    Runs guest\Show-MmcPath.ps1 in the VM's logged-on desktop session through an elevated
    interactive scheduled task, waits until the tree is expanded, captures the VM screen
    with Save-VMScreenshot.ps1 and then closes the console.

    The VM must have an interactive logon for -UserName (e.g. auto-logon).

.EXAMPLE
    .\Save-ConsoleScreenshot.ps1 -VMName DC01 -Console dsa.msc `
        -TreePath itlab.local,ITLab,Departments,Ops -Path ..\screenshots\03-aduc-ou-tree.png
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]  $VMName,
    [Parameter(Mandatory)][string]  $Console,
    [Parameter(Mandatory)][string[]]$TreePath,
    [Parameter(Mandatory)][string]  $Path,
    [switch]  $ExpandRootFirst,
    [int]     $ExpandWaitMs = 2500,
    [string]  $FinalKeys = '',
    [string]  $UserName = 'ITLAB\Administrator',
    [int]     $TimeoutSeconds = 90
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'LabHelpers.ps1')
$cred = Get-LabCredential $UserName

$s = New-PSSession -VMName $VMName -Credential $cred
try {
    Invoke-Command -Session $s { New-Item -ItemType Directory -Force C:\Lab\guest | Out-Null }
    Copy-Item -ToSession $s -Path (Join-Path $PSScriptRoot 'guest\Show-MmcPath.ps1') -Destination C:\Lab\guest\ -Force

    $ready = Invoke-Command -Session $s -ArgumentList $Console, ($TreePath -join ','), [bool]$ExpandRootFirst, $UserName, $TimeoutSeconds, $ExpandWaitMs, $FinalKeys {
        param($c, $p, $root, $u, $timeout, $waitMs, $final)
        Get-Process mmc -ErrorAction SilentlyContinue | Stop-Process -Force
        Remove-Item C:\Lab\guest\ui-ready.txt -ErrorAction SilentlyContinue
        $rootArg = if ($root) { '-ExpandRootFirst' } else { '' }
        if ($final) { $rootArg += " -FinalKeys `"$final`"" }
        $cmd = "/c powershell -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File C:\Lab\guest\Show-MmcPath.ps1 -Console $c -TreePath `"$p`" $rootArg -ExpandWaitMs $waitMs -HoldSeconds 120 > C:\Lab\guest\ui.log 2>&1"
        $act = New-ScheduledTaskAction -Execute 'cmd.exe' -Argument $cmd
        $pr  = New-ScheduledTaskPrincipal -UserId $u -LogonType Interactive -RunLevel Highest
        Register-ScheduledTask -TaskName 'LabConsoleShot' -Action $act -Principal $pr -Force | Out-Null
        Start-ScheduledTask -TaskName 'LabConsoleShot'
        $deadline = (Get-Date).AddSeconds($timeout)
        while (-not (Test-Path C:\Lab\guest\ui-ready.txt) -and (Get-Date) -lt $deadline) {
            if ((Get-ScheduledTask -TaskName 'LabConsoleShot').State -ne 'Running') { break }
            Start-Sleep 2
        }
        if (Test-Path C:\Lab\guest\ui-ready.txt) { $true } else { Get-Content C:\Lab\guest\ui.log -ErrorAction SilentlyContinue | Select-Object -First 6 | Out-String }
    }
    if ($ready -ne $true) { Write-Warning "Tree not fully expanded: $ready" }

    & (Join-Path $PSScriptRoot 'Save-VMScreenshot.ps1') -VMName $VMName -Path $Path -Width 1024 -Height 768

    Invoke-Command -Session $s {
        Stop-ScheduledTask -TaskName 'LabConsoleShot' -ErrorAction SilentlyContinue
        Get-Process mmc -ErrorAction SilentlyContinue | Stop-Process -Force
    }
} finally { Remove-PSSession $s }
