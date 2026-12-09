<#
.SYNOPSIS
    Run on the Windows 10/11 client VM to join it to the lab domain.

.DESCRIPTION
    - Renames the PC (optional)
    - Checks that DNS points to the DC and the domain can be resolved
      (the #1 cause of "domain could not be contacted" errors)
    - Joins the domain and restarts

    The client should get its IP and DNS from the DC's DHCP server.
    Run in an elevated PowerShell window.

.EXAMPLE
    .\Join-LabDomain.ps1
    .\Join-LabDomain.ps1 -NewName WS-OPS-01
#>
[CmdletBinding()]
param(
    [string]$DomainName = 'itlab.local',
    [string]$NewName    = 'WS-OPS-01',
    [string]$DcIP       = '192.168.10.10',
    # Optional - if omitted you are prompted for it
    [PSCredential]$Credential
)

$ErrorActionPreference = 'Stop'

Write-Host "==> Current IP configuration" -ForegroundColor Cyan
Get-NetIPConfiguration | Where-Object { $_.IPv4Address } | ForEach-Object {
    [pscustomobject]@{
        Interface = $_.InterfaceAlias
        IPv4      = ($_.IPv4Address.IPAddress -join ', ')
        Gateway   = ($_.IPv4DefaultGateway.NextHop -join ', ')
        DNS       = (($_.DNSServer | Where-Object AddressFamily -eq 2).ServerAddresses -join ', ')
    }
} | Format-List

Write-Host "==> Pre-flight checks" -ForegroundColor Cyan
if (-not (Test-Connection -ComputerName $DcIP -Count 2 -Quiet)) {
    throw "Cannot ping the DC at $DcIP. Check the VirtualBox network (both VMs on Internal Network 'LabNet')."
}
Write-Host "    [OK] DC reachable at $DcIP" -ForegroundColor Green

try {
    $srv = Resolve-DnsName -Name "_ldap._tcp.dc._msdcs.$DomainName" -Type SRV -ErrorAction Stop
    Write-Host "    [OK] Domain controller SRV record found: $($srv[0].NameTarget)" -ForegroundColor Green
} catch {
    throw "Cannot resolve $DomainName SRV records. Make sure this PC's DNS server is $DcIP (ipconfig /all)."
}

$cred = $Credential
if (-not $cred) { $cred = Get-Credential -Message "Domain admin to join $DomainName (e.g. ITLAB\Administrator)" }

Write-Host "==> Joining $DomainName as $NewName - the PC will restart" -ForegroundColor Yellow
if ($env:COMPUTERNAME -ne $NewName) {
    Add-Computer -DomainName $DomainName -NewName $NewName -Credential $cred -Restart
} else {
    Add-Computer -DomainName $DomainName -Credential $cred -Restart
}
