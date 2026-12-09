<#
.SYNOPSIS
    Step 1 - Prepare a fresh Windows Server 2022 VM to become a Domain Controller.

.DESCRIPTION
    - Sets a static IPv4 address, gateway and DNS server
    - Sets the time zone
    - Renames the computer and restarts

    Run this on the new server, in an elevated PowerShell window, BEFORE installing AD DS.

.EXAMPLE
    .\01-Set-ServerBasics.ps1
    .\01-Set-ServerBasics.ps1 -ComputerName DC01 -IPAddress 192.168.10.10 -InterfaceAlias "Ethernet"
#>
[CmdletBinding()]
param(
    [string]$ComputerName   = 'DC01',
    [string]$InterfaceAlias = 'Ethernet',
    [string]$IPAddress      = '192.168.10.10',
    [int]   $PrefixLength   = 24,
    [string]$Gateway        = '192.168.10.1',
    # Before promotion the server points DNS at itself; AD DS installs the DNS role.
    [string]$DnsServer      = '127.0.0.1',
    [string]$TimeZone       = 'Bangladesh Standard Time'
)

$ErrorActionPreference = 'Stop'

Write-Host "==> Configuring network adapter '$InterfaceAlias'" -ForegroundColor Cyan
$adapter = Get-NetAdapter -Name $InterfaceAlias

# Clear any DHCP-assigned address and default route so the static config is clean
Set-NetIPInterface -InterfaceIndex $adapter.ifIndex -Dhcp Disabled
Get-NetIPAddress -InterfaceIndex $adapter.ifIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue |
    Remove-NetIPAddress -Confirm:$false
Get-NetRoute -InterfaceIndex $adapter.ifIndex -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue |
    Remove-NetRoute -Confirm:$false

New-NetIPAddress -InterfaceIndex $adapter.ifIndex `
                 -IPAddress $IPAddress `
                 -PrefixLength $PrefixLength `
                 -DefaultGateway $Gateway | Out-Null

Set-DnsClientServerAddress -InterfaceIndex $adapter.ifIndex -ServerAddresses $DnsServer

Write-Host "==> Setting time zone to '$TimeZone'" -ForegroundColor Cyan
Set-TimeZone -Id $TimeZone

$ipc = Get-NetIPConfiguration -InterfaceIndex $adapter.ifIndex
[pscustomobject]@{
    Interface = $ipc.InterfaceAlias
    IPv4      = ($ipc.IPv4Address.IPAddress -join ', ')
    Gateway   = ($ipc.IPv4DefaultGateway.NextHop -join ', ')
    DNS       = (($ipc.DNSServer | Where-Object AddressFamily -eq 2).ServerAddresses -join ', ')
} | Format-List

if ($env:COMPUTERNAME -ne $ComputerName) {
    Write-Host "==> Renaming computer to '$ComputerName' and restarting..." -ForegroundColor Yellow
    Rename-Computer -NewName $ComputerName -Restart
} else {
    Write-Host "==> Computer is already named '$ComputerName'. Done." -ForegroundColor Green
}
