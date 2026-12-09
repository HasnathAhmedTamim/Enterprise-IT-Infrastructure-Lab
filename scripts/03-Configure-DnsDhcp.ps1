<#
.SYNOPSIS
    Step 3 - Configure DNS (reverse lookup zone, forwarder) and DHCP on the Domain Controller.

.DESCRIPTION
    DNS:
      - Points the DC's own DNS client at its real IP instead of 127.0.0.1
      - Creates a reverse lookup zone so IP -> name lookups (nslookup 192.168.10.10) work
      - Adds a public DNS forwarder for internet names
    DHCP:
      - Installs the DHCP role, creates the local security groups, authorizes it in AD
      - Creates a scope with exclusions and options 003 (router), 006 (DNS), 015 (domain name)

.EXAMPLE
    .\03-Configure-DnsDhcp.ps1
#>
[CmdletBinding()]
param(
    [string]$InterfaceAlias = 'Ethernet',
    [string]$ServerIP       = '192.168.10.10',
    [string]$ScopeId        = '192.168.10.0',
    [string]$NetworkCidr    = '192.168.10.0/24',
    [string]$SubnetMask     = '255.255.255.0',
    [string]$StartRange     = '192.168.10.100',
    [string]$EndRange       = '192.168.10.200',
    [string]$Router         = '192.168.10.1',
    [string]$Forwarder      = '8.8.8.8'
)

$ErrorActionPreference = 'Stop'
Import-Module ActiveDirectory
$domain = Get-ADDomain
$dcFqdn = "$($env:COMPUTERNAME).$($domain.DNSRoot)"

# ---------------- DNS ----------------
Write-Host "==> DNS: pointing DC at its own IP ($ServerIP)" -ForegroundColor Cyan
Set-DnsClientServerAddress -InterfaceAlias $InterfaceAlias -ServerAddresses $ServerIP

if (-not (Get-DnsServerZone -ErrorAction SilentlyContinue | Where-Object { $_.IsReverseLookupZone -and $_.ZoneName -like '*10.168.192*' })) {
    Write-Host "==> DNS: creating reverse lookup zone for $NetworkCidr" -ForegroundColor Cyan
    Add-DnsServerPrimaryZone -NetworkId $NetworkCidr -ReplicationScope Forest
} else {
    Write-Host "    Reverse zone already exists, skipping." -ForegroundColor DarkGray
}

# Register the DC's PTR record in the new reverse zone
ipconfig /registerdns | Out-Null

Write-Host "==> DNS: setting forwarder $Forwarder" -ForegroundColor Cyan
Set-DnsServerForwarder -IPAddress $Forwarder

# ---------------- DHCP ----------------
Write-Host "==> DHCP: installing role" -ForegroundColor Cyan
Install-WindowsFeature -Name DHCP -IncludeManagementTools | Out-Null

# Creates the 'DHCP Administrators' and 'DHCP Users' local groups
netsh dhcp add securitygroups | Out-Null
Restart-Service -Name DHCPServer

Write-Host "==> DHCP: authorizing server in Active Directory" -ForegroundColor Cyan
if (-not (Get-DhcpServerInDC | Where-Object { $_.IPAddress -eq $ServerIP })) {
    Add-DhcpServerInDC -DnsName $dcFqdn -IPAddress $ServerIP
}

# Tell Server Manager the post-install wizard is complete (removes the yellow warning flag)
Set-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\ServerManager\Roles\12' -Name 'ConfigurationState' -Value 2

if (-not (Get-DhcpServerv4Scope -ErrorAction SilentlyContinue | Where-Object { $_.ScopeId -eq $ScopeId })) {
    Write-Host "==> DHCP: creating scope $StartRange - $EndRange" -ForegroundColor Cyan
    Add-DhcpServerv4Scope -Name 'LabNet - Clients' `
                          -StartRange $StartRange `
                          -EndRange $EndRange `
                          -SubnetMask $SubnetMask `
                          -LeaseDuration (New-TimeSpan -Days 8) `
                          -State Active
} else {
    Write-Host "    Scope $ScopeId already exists, skipping." -ForegroundColor DarkGray
}

# Reserve the top of the scope for printers / static devices
Add-DhcpServerv4ExclusionRange -ScopeId $ScopeId -StartRange '192.168.10.190' -EndRange '192.168.10.200' -ErrorAction SilentlyContinue

Set-DhcpServerv4OptionValue -ScopeId $ScopeId `
                            -Router $Router `
                            -DnsServer $ServerIP `
                            -DnsDomain $domain.DNSRoot

# Let DHCP update DNS records for clients
Set-DhcpServerv4DnsSetting -ScopeId $ScopeId -DynamicUpdates Always -DeleteDnsRRonLeaseExpiry $true

Write-Host "`n==> Done. Summary:" -ForegroundColor Green
Get-DhcpServerv4Scope | Format-Table ScopeId, Name, StartRange, EndRange, State
Get-DhcpServerv4OptionValue -ScopeId $ScopeId | Format-Table OptionId, Name, Value
Get-DnsServerZone | Format-Table ZoneName, ZoneType, IsReverseLookupZone, IsDsIntegrated
