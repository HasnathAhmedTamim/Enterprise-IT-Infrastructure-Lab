# Interview Prep — Questions This Lab Prepares You For

Practise answering each one **out loud, in your own words**, and tie it back to something you did in the lab.

## Active Directory

**1. What is Active Directory?**
A directory service from Microsoft that stores users, computers and groups centrally, and handles authentication (Kerberos) and authorization for a Windows network. In my lab, DC01 is the domain controller for `itlab.local`.

**2. What's the difference between an OU and a security group?**
An **OU** is a container for *organizing* objects and *applying GPOs* or delegating admin rights. A **security group** is used to *grant permissions* (file shares, printers). In my lab, users sit in department OUs so department GPOs apply, and they're also in `SG-<Dept>-Users` groups that control access to their department folder.

**3. Group scopes: Domain Local, Global, Universal?**
- Global: members from the same domain; usually used to group users by role.
- Domain Local: used to assign permissions to resources in that domain.
- Universal: members from any domain in the forest.
Best practice is **AGDLP**: Accounts → Global groups → Domain Local groups → Permissions.

**4. What are FSMO roles?**
Five special single-master roles. Forest-wide: Schema Master and Domain Naming Master. Domain-wide: RID Master, PDC Emulator and Infrastructure Master. Check them with `netdom query fsmo`.

**5. Why does AD depend on DNS?**
Clients find domain controllers by looking up SRV records such as `_ldap._tcp.dc._msdcs.itlab.local`. If a client's DNS points to Google instead of the DC, the domain join fails.

**6. A user is locked out. What do you do?**
Check with `Search-ADAccount -LockedOut`, unlock with `Unlock-ADAccount`, then find the cause: an old saved password on a phone or mapped drive. Event ID **4740** on the PDC emulator shows which machine caused the lockout.

**7. A user forgot their password.**
Verify their identity first. Then reset it in ADUC or with `Set-ADAccountPassword -Reset`, and tick "User must change password at next logon".

## Group Policy

**8. What is a GPO and in what order are they applied?**
A set of settings applied to users or computers. The order is **LSDOU**: Local → Site → Domain → OU, and the last one applied wins. Exceptions are *Enforced* links and *Block Inheritance*.

**9. Computer Configuration vs User Configuration?**
Computer settings apply at startup to computer objects in the OU, like my USB block on the Workstations OU. User settings apply at logon to user objects, like the wallpaper on the Departments OU.

**10. A GPO is not applying. How do you troubleshoot?**
- Is the object in the linked OU?
- Is the link enabled?
- Check security filtering and WMI filters.
- Run `gpupdate /force`, then `gpresult /r` or `gpresult /h report.html`.
- Computer settings may need a reboot.
- Check the Event Viewer → GroupPolicy log.

**11. Why can't you set different password policies per OU?**
The domain password policy only applies when it's linked at the domain level. For different rules you use a **Fine-Grained Password Policy (PSO)** on a group. I did this for `SG-IT-Admins` (14 characters, lockout after 3 attempts).

**12. What's the difference between Group Policy Preferences and Policies?**
Policies are enforced and the user can't change them. Preferences, like my drive maps, set a starting value that the user can sometimes change, and they support item-level targeting.

## DNS & DHCP

**13. Explain the DHCP process.**
**DORA**: Discover (broadcast) → Offer → Request → Acknowledge.

**14. A PC has a 169.254.x.x address. What does that mean?**
That's an APIPA address, so the PC didn't get an answer from a DHCP server. Check the cable or Wi-Fi, the switch port VLAN, whether the DHCP server is up and authorized, whether the scope is full, and whether an `ip helper-address` is needed if DHCP is on another subnet.

**15. What are the most common DNS record types?**
- A: name → IPv4
- AAAA: name → IPv6
- CNAME: alias
- PTR: IP → name, which lives in the reverse zone I created
- MX: mail server
- SRV: services, which is how clients find domain controllers

**16. What are the most important DHCP options?**
003 Router (gateway), 006 DNS servers, 015 DNS domain name.

## Networking

**17. OSI model in one line each, and where do L2 and L3 switching sit?**
1. Physical
2. Data Link: MAC addresses and switches
3. Network: IP and routers
4. Transport: TCP/UDP
5. Session
6. Presentation
7. Application

L2 switching forwards by MAC address within a VLAN. L3 routes between subnets and VLANs by IP address.

**18. What is a VLAN and why use one?**
It splits one physical switch into separate broadcast domains. That gives you security (HR isolated from Ops), smaller broadcast domains, and organization by department.

**19. How do VLANs talk to each other?**
They need a Layer 3 device. I used **router-on-a-stick**: one trunk to the router, with a subinterface per VLAN (`encapsulation dot1Q 10`). The alternative is SVIs on a Layer 3 switch.

**20. Access port vs trunk port?**
An access port carries one VLAN, untagged, and connects to an end device. A trunk carries many VLANs tagged with **802.1Q** between switches and routers.

**21. TCP vs UDP?**
TCP is connection-oriented and reliable, using a three-way handshake (SYN, SYN-ACK, ACK). Examples are HTTP, SSH and SMB. UDP is connectionless and faster, with no delivery guarantee. Examples are DNS queries, DHCP and VoIP.

**22. What is NAT/PAT?**
It translates private IPs to a public IP. **PAT (overload)** lets many devices share one public IP by using different port numbers. In my lab, I excluded VPN traffic from NAT with a `deny` line, otherwise the tunnel breaks.

**23. Site-to-site vs remote-access VPN?**
Site-to-site connects two whole networks router-to-router, always on, like my HQ ⇄ Branch link. Remote-access lets a single user connect from a laptop with a VPN client.

**24. How does IPsec work, briefly?**
- **Phase 1 (IKE/ISAKMP):** the two peers authenticate each other (pre-shared key in my lab) and build a secure management channel.
- **Phase 2:** they agree how to encrypt the data itself (ESP with AES, SHA for integrity).
- "Interesting traffic" is defined by an ACL.

## Scenario / helpdesk questions

**25. "My internet isn't working." Walk me through it.**
1. Is it just this user or everyone? That tells you whether it's the PC or the network/ISP.
2. Check the cable or Wi-Fi.
3. Run `ipconfig`. A 169.254 address means a DHCP problem.
4. Ping the gateway, which tests the LAN.
5. Ping `8.8.8.8`, which tests internet routing.
6. Ping `google.com` or run `nslookup`. If the IP ping works but the name doesn't, it's DNS.
7. Check the proxy and firewall.
8. If it's everyone, check the router, then call the ISP.

**26. A new employee joins tomorrow. What do you set up?**
- AD account in the correct OU and groups (my `06-New-BulkUsers.ps1` does this)
- Email, laptop imaged and recorded in the asset register
- Domain join, required software, VPN if needed, password handover
- Log the ticket

**27. An employee leaves. What's the technical clearance?**
- Disable the account immediately and reset the password
- Remove group memberships and revoke VPN and SaaS access
- Collect the laptop and update the asset register
- Handle the mailbox
- Confirm with HR

My `08-Disable-OffboardedUser.ps1` automates the AD part and writes a clearance record.

**28. How would you use AI or automation in IT operations?**
- PowerShell scripts for repetitive tasks, like bulk onboarding and audit reports
- AI to auto-categorize helpdesk tickets and suggest fixes from past tickets
- Alerting on stale accounts or failed logons
- Chatbot for password reset FAQs

**29. How do you prioritize tickets under an SLA?**
By **impact × urgency**. For example, a whole floor with no internet is P1, and a single printer issue is P3. Communicate with the user, update the ticket, and escalate before the SLA breaches.

## Quick commands to know

| Windows | Purpose |
|---|---|
| `ipconfig /all`, `/release`, `/renew`, `/flushdns` | IP and DNS info |
| `ping`, `tracert`, `nslookup`, `pathping` | Connectivity |
| `gpupdate /force`, `gpresult /r` | Group Policy |
| `whoami /groups` | Current user's groups |
| `netstat -ano` | Open connections and ports |
| `net use` | Mapped drives |
| `dcdiag`, `repadmin /replsummary` | DC health |

| Cisco | Purpose |
|---|---|
| `show ip interface brief` | Interface status |
| `show vlan brief`, `show interfaces trunk` | VLANs and trunks |
| `show ip route` | Routing table |
| `show ip dhcp binding` | DHCP leases |
| `show ip nat translations` | NAT table |
| `show crypto isakmp sa`, `show crypto ipsec sa` | VPN status |
| `show running-config` | Current config |
