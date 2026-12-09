<#
.SYNOPSIS
    Create a Hyper-V lab VM that installs Windows with no clicks.

.DESCRIPTION
    - Creates the Private virtual switch 'LabNet' (isolated lab LAN) if missing
    - Packs hyperv\unattend\<VMName>\autounattend.xml into a small ISO
      (Windows Setup automatically reads autounattend.xml from any CD drive)
    - Creates a Generation 1 VM with a dynamic VHDX, fixed memory, 2 vCPUs
    - Attaches the Windows ISO + the answer ISO and starts the VM

    Run on the Hyper-V host as a member of 'Hyper-V Administrators'.

.EXAMPLE
    .\New-LabVM.ps1 -VMName DC01      -IsoPath D:\lab-vms\iso\Server2022_Eval.iso
    .\New-LabVM.ps1 -VMName WS-OPS-01 -IsoPath D:\lab-vms\iso\Win10Ent_Eval.iso -MemoryGB 2.5
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$VMName,
    [Parameter(Mandatory)][string]$IsoPath,
    [string]$VMRoot       = 'D:\asit\lab-vms',
    [string]$SwitchName   = 'LabNet',
    [int]   $DiskGB       = 60,
    [double]$MemoryGB     = 3,
    [int]   $CpuCount     = 2
)

$ErrorActionPreference = 'Stop'

$unattendDir = Join-Path $PSScriptRoot "unattend\$VMName"
if (-not (Test-Path (Join-Path $unattendDir 'autounattend.xml'))) { throw "No answer file at $unattendDir\autounattend.xml" }
if (-not (Test-Path $IsoPath)) { throw "Windows ISO not found: $IsoPath" }
if (Get-VM -Name $VMName -ErrorAction SilentlyContinue) { throw "VM '$VMName' already exists." }

# ---- 1. Private switch ----
if (-not (Get-VMSwitch -Name $SwitchName -ErrorAction SilentlyContinue)) {
    New-VMSwitch -Name $SwitchName -SwitchType Private | Out-Null
    Write-Host "==> Created private switch '$SwitchName'" -ForegroundColor Green
}

# ---- 2. Build the answer-file ISO with the built-in IMAPI2 COM API ----
function New-IsoFromFolder {
    param([string]$SourceDir, [string]$IsoFile, [string]$Label = 'UNATTEND')
    if (-not ('LabIsoWriter' -as [type])) {
        Add-Type -TypeDefinition @'
using System;
using System.IO;
using System.Runtime.InteropServices;
using IStream = System.Runtime.InteropServices.ComTypes.IStream;
public static class LabIsoWriter {
    public static void Write(object comStream, string path) {
        IStream s = (IStream)comStream;
        System.Runtime.InteropServices.ComTypes.STATSTG st; s.Stat(out st, 1);
        long remaining = st.cbSize;
        byte[] buf = new byte[65536];
        IntPtr pRead = Marshal.AllocHGlobal(sizeof(int));
        try {
            using (FileStream fs = File.Create(path)) {
                while (remaining > 0) {
                    s.Read(buf, buf.Length, pRead);
                    int n = Marshal.ReadInt32(pRead);
                    if (n <= 0) break;
                    fs.Write(buf, 0, n);
                    remaining -= n;
                }
            }
        } finally { Marshal.FreeHGlobal(pRead); }
    }
}
'@
    }
    $fsi = New-Object -ComObject IMAPI2FS.MsftFileSystemImage
    $fsi.FileSystemsToCreate = 3          # ISO9660 + Joliet
    $fsi.VolumeName = $Label
    $fsi.Root.AddTree($SourceDir, $false)
    $img = $fsi.CreateResultImage()
    [LabIsoWriter]::Write($img.ImageStream, $IsoFile)
}

$vmDir = Join-Path $VMRoot $VMName
New-Item -ItemType Directory -Force -Path $vmDir | Out-Null
$answerIso = Join-Path $vmDir "$VMName-answer.iso"
New-IsoFromFolder -SourceDir $unattendDir -IsoFile $answerIso
Write-Host "==> Answer ISO: $answerIso" -ForegroundColor Green

# ---- 3. VM ----
$vhd = Join-Path $vmDir "$VMName.vhdx"
New-VHD -Path $vhd -SizeBytes ([int64]$DiskGB * 1GB) -Dynamic | Out-Null

New-VM -Name $VMName -Generation 1 -Path $VMRoot -VHDPath $vhd `
       -MemoryStartupBytes ([int64]($MemoryGB * 1GB)) -SwitchName $SwitchName | Out-Null
# Static memory: with Dynamic Memory the guests were squeezed down to 1 GB and became
# unresponsive during role installs and first logon, so give each VM a fixed amount.
Set-VM -Name $VMName -ProcessorCount $CpuCount -StaticMemory `
       -MemoryStartupBytes ([int64]($MemoryGB * 1GB)) `
       -AutomaticCheckpointsEnabled $false -CheckpointType Production

# Gen 1 already has one DVD drive at IDE 1:0 - use it for Windows, add a second for the answer file
Set-VMDvdDrive -VMName $VMName -ControllerNumber 1 -ControllerLocation 0 -Path $IsoPath
Add-VMDvdDrive -VMName $VMName -ControllerNumber 1 -ControllerLocation 1 -Path $answerIso
Set-VMBios -VMName $VMName -StartupOrder @('CD', 'IDE', 'LegacyNetworkAdapter', 'Floppy')
Enable-VMIntegrationService -VMName $VMName -Name 'Guest Service Interface'

Start-VM -Name $VMName
Write-Host "==> $VMName started - Windows is installing unattended (15-30 min)." -ForegroundColor Cyan
Get-VM -Name $VMName | Format-Table Name, State, CPUUsage, MemoryAssigned, Uptime
