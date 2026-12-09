<#
.SYNOPSIS
    Runs INSIDE a lab VM (interactive, elevated session - MMC requires elevation).
    Opens an MMC console, maximizes it and walks its tree with the keyboard
    (type-ahead to select a node, Right arrow to expand it), so a screenshot shows
    the configured objects instead of a collapsed tree.

.EXAMPLE
    .\Show-MmcPath.ps1 -Console dsa.msc -TreePath 'itlab.local,ITLab,Departments,Ops'
#>
param(
    [Parameter(Mandatory)][string]  $Console,
    [Parameter(Mandatory)][string[]]$TreePath,
    [string]$WindowTitle,                 # kept for compatibility; the window is found by process
    [string[]]$AlsoExpand = @(),          # kept for compatibility; not used with keyboard navigation
    [switch]$ExpandRootFirst,
    [int]$ExpandWaitMs = 2500,           # GPMC needs longer: expanding a domain queries AD and SYSVOL
    # Extra keys sent after the path, e.g. '{MULTIPLY}' (numpad *) expands every node below the selection
    [string]$FinalKeys,
    # Task Scheduler ends every process a task started when the task exits, so keep
    # running (and the console open) long enough for the host to take its screenshot
    [int]$HoldSeconds = 60,
    [string]$ReadyFile = 'C:\Lab\guest\ui-ready.txt'
)
Remove-Item $ReadyFile -ErrorAction SilentlyContinue
# Accept "a,b,c" as well as an array (powershell.exe -File passes arrays as one string)
$TreePath = @($TreePath | ForEach-Object { $_ -split ',' } | Where-Object { $_ })

Add-Type @'
using System; using System.Runtime.InteropServices;
public static class LabWin {
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int n);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
}
'@

Get-Process mmc -ErrorAction SilentlyContinue | Stop-Process -Force
$proc = Start-Process mmc.exe -ArgumentList $Console -PassThru

# Wait for the console's main window
$h = [IntPtr]::Zero
for ($i = 0; $i -lt 60 -and $h -eq [IntPtr]::Zero; $i++) {
    Start-Sleep -Milliseconds 500
    $p = Get-Process -Id $proc.Id -ErrorAction SilentlyContinue
    if ($p) { $p.Refresh(); $h = $p.MainWindowHandle }
}
if ($h -eq [IntPtr]::Zero) { throw "MMC window for $Console not found" }
[LabWin]::ShowWindow($h, 3) | Out-Null          # SW_MAXIMIZE
[LabWin]::SetForegroundWindow($h) | Out-Null
Start-Sleep 4                                    # let the snap-in load its tree

$ws = New-Object -ComObject WScript.Shell
function Send([string]$keys, [int]$waitMs = 1500) {
    [LabWin]::SetForegroundWindow($h) | Out-Null
    $ws.SendKeys($keys); Start-Sleep -Milliseconds $waitMs
}
function Escape-Keys([string]$s) { ($s.ToCharArray() | ForEach-Object { if ('+^%~(){}[]'.Contains([string]$_)) { "{$_}" } else { [string]$_ } }) -join '' }

if ($ExpandRootFirst) { Send '{HOME}'; Send '{RIGHT}' }
for ($i = 0; $i -lt $TreePath.Count; $i++) {
    Send (Escape-Keys $TreePath[$i]) 1200        # type-ahead selects the next visible node with this name
    if ($i -lt $TreePath.Count - 1) { Send '{RIGHT}' $ExpandWaitMs }   # expand it (AD/DNS/DHCP lookups take a moment)
}
if ($FinalKeys) { Send $FinalKeys $ExpandWaitMs }
Start-Sleep 3
Set-Content -Path $ReadyFile -Value (Get-Date -Format s)
Start-Sleep $HoldSeconds
