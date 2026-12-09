<#
.SYNOPSIS
    Save a PNG screenshot of a Hyper-V VM's screen (same image as the VM thumbnail).

.EXAMPLE
    .\Save-VMScreenshot.ps1 -VMName DC01 -Path ..\screenshots\02-server-manager-domain.png
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$VMName,
    [Parameter(Mandatory)][string]$Path,
    [int]$Width  = 1280,
    [int]$Height = 800
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

$ns   = 'root\virtualization\v2'
$vm   = Get-CimInstance -Namespace $ns -ClassName Msvm_ComputerSystem -Filter "ElementName='$VMName'"
if (-not $vm) { throw "VM '$VMName' not found" }
$vssd = Get-CimAssociatedInstance -InputObject $vm -ResultClassName Msvm_VirtualSystemSettingData |
        Where-Object { $_.VirtualSystemType -eq 'Microsoft:Hyper-V:System:Realized' }
$svc  = Get-CimInstance -Namespace $ns -ClassName Msvm_VirtualSystemManagementService

$r = Invoke-CimMethod -InputObject $svc -MethodName GetVirtualSystemThumbnailImage -Arguments @{
    TargetSystem = $vssd; WidthPixels = [uint16]$Width; HeightPixels = [uint16]$Height
}
if ($r.ReturnValue -ne 0 -or -not $r.ImageData) { throw "Thumbnail failed (code $($r.ReturnValue)). Is the VM running?" }

# ImageData is raw RGB565, 2 bytes per pixel
$bmp  = New-Object System.Drawing.Bitmap $Width, $Height, ([System.Drawing.Imaging.PixelFormat]::Format16bppRgb565)
$rect = New-Object System.Drawing.Rectangle 0, 0, $Width, $Height
$data = $bmp.LockBits($rect, [System.Drawing.Imaging.ImageLockMode]::WriteOnly, $bmp.PixelFormat)
$bytes = [byte[]]$r.ImageData
for ($y = 0; $y -lt $Height; $y++) {
    [System.Runtime.InteropServices.Marshal]::Copy($bytes, $y * $Width * 2, [IntPtr]($data.Scan0.ToInt64() + $y * $data.Stride), $Width * 2)
}
$bmp.UnlockBits($data)

$full = if ([System.IO.Path]::IsPathRooted($Path)) { $Path } else { [System.IO.Path]::GetFullPath((Join-Path (Get-Location) $Path)) }
New-Item -ItemType Directory -Force -Path (Split-Path $full) | Out-Null
$bmp.Save($full, [System.Drawing.Imaging.ImageFormat]::Png)
$bmp.Dispose()
Write-Host "Saved $full"
