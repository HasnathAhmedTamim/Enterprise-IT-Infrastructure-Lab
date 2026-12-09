<#
.SYNOPSIS
    Helper functions to drive the lab VMs from the Hyper-V host with PowerShell Direct
    (Invoke-Command -VMName ...). No network connection to the VM is needed.

    Dot-source it:   . .\hyperv\LabHelpers.ps1

    LAB ONLY - the password below matches the placeholder in the autounattend.xml files.
#>

$script:LabPassword = 'LabAdmin@2026!'

function Get-LabCredential {
    param([Parameter(Mandatory)][string]$UserName)
    New-Object System.Management.Automation.PSCredential($UserName, (ConvertTo-SecureString $script:LabPassword -AsPlainText -Force))
}

function Wait-LabVM {
    <# Waits until PowerShell Direct can log in to the VM with the given account. #>
    param(
        [Parameter(Mandatory)][string]$VMName,
        [Parameter(Mandatory)][pscredential]$Credential,
        [int]$TimeoutMinutes = 60,
        [scriptblock]$ReadyCheck = { $true }
    )
    $deadline = (Get-Date).AddMinutes($TimeoutMinutes)
    while ((Get-Date) -lt $deadline) {
        try {
            $ok = Invoke-Command -VMName $VMName -Credential $Credential -ScriptBlock $ReadyCheck -ErrorAction Stop
            if ($ok) { Write-Host "[$(Get-Date -f HH:mm:ss)] $VMName is ready ($($Credential.UserName))" -ForegroundColor Green; return }
        } catch { }
        Start-Sleep -Seconds 20
    }
    throw "Timed out waiting for $VMName"
}

function Invoke-LabScript {
    <#
      Runs a script that already exists inside the VM, records a transcript to
      <LabRoot>\evidence\<name>.txt inside the VM, and echoes the output.
    #>
    param(
        [Parameter(Mandatory)][string]$VMName,
        [Parameter(Mandatory)][pscredential]$Credential,
        [Parameter(Mandatory)][string]$Script,          # path relative to the lab root, e.g. scripts\03-Configure-DnsDhcp.ps1
        [hashtable]$Arguments = @{},
        [string]$EvidenceName,
        [string]$LabRoot = 'C:\Lab\enterprise-it-lab'
    )
    if (-not $EvidenceName) { $EvidenceName = [IO.Path]::GetFileNameWithoutExtension($Script) }
    Invoke-Command -VMName $VMName -Credential $Credential -ArgumentList $LabRoot, $Script, $Arguments, $EvidenceName -ScriptBlock {
        param($root, $script, $argsTable, $evName)
        $ErrorActionPreference = 'Stop'
        # Windows 10/11 block scripts by default; allow them for this session only
        Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force
        $evDir = Join-Path $root 'evidence'
        New-Item -ItemType Directory -Force $evDir | Out-Null
        Set-Location (Split-Path (Join-Path $root $script))
        Start-Transcript -Path (Join-Path $evDir "$evName.txt") -Force | Out-Null
        try { & (Join-Path $root $script) @argsTable *>&1 | Out-Host }
        finally { Stop-Transcript | Out-Null }
    }
}

function Copy-LabRepoToVM {
    param(
        [Parameter(Mandatory)][string]$VMName,
        [Parameter(Mandatory)][pscredential]$Credential,
        [string]$RepoPath = (Split-Path $PSScriptRoot),
        [string]$Destination = 'C:\Lab'
    )
    $s = New-PSSession -VMName $VMName -Credential $Credential
    try {
        Invoke-Command -Session $s -ScriptBlock { param($d) New-Item -ItemType Directory -Force $d | Out-Null } -ArgumentList $Destination
        $tmp = Join-Path $env:TEMP 'enterprise-it-lab'
        if (Test-Path $tmp) { Remove-Item $tmp -Recurse -Force }
        robocopy $RepoPath $tmp /E /XD .git hyperv logs reports evidence /NFL /NDL /NJH /NJS | Out-Null
        Copy-Item -ToSession $s -Path $tmp -Destination $Destination -Recurse -Force
        Remove-Item $tmp -Recurse -Force
        Write-Host "Copied lab files to ${VMName}:$Destination\enterprise-it-lab" -ForegroundColor Green
    } finally { Remove-PSSession $s }
}

function Copy-LabEvidenceFromVM {
    param(
        [Parameter(Mandatory)][string]$VMName,
        [Parameter(Mandatory)][pscredential]$Credential,
        [string]$RepoPath = (Split-Path $PSScriptRoot),
        [string]$LabRoot = 'C:\Lab\enterprise-it-lab'
    )
    $s = New-PSSession -VMName $VMName -Credential $Credential
    try {
        $dest = Join-Path $RepoPath 'evidence'
        New-Item -ItemType Directory -Force $dest | Out-Null
        foreach ($sub in 'evidence', 'logs', 'reports') {
            $exists = Invoke-Command -Session $s -ScriptBlock { param($p) Test-Path $p } -ArgumentList (Join-Path $LabRoot $sub)
            if ($exists) { Copy-Item -FromSession $s -Path (Join-Path $LabRoot "$sub\*") -Destination $dest -Recurse -Force }
        }
        Write-Host "Evidence copied to $dest" -ForegroundColor Green
    } finally { Remove-PSSession $s }
}
