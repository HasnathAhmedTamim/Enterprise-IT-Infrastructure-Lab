# Enterprise IT Infrastructure Lab

A hands-on lab that simulates the IT infrastructure of a small company with a head office and a branch office. It covers **Active Directory, DNS, DHCP, Group Policy, file shares and PowerShell automation** on Windows Server 2022, plus a **two-branch Cisco network with VLANs, inter-VLAN routing, NAT and a site-to-site IPsec VPN** in Packet Tracer.

Built to practise the day-to-day work of an IT support / system administration role: onboarding and offboarding users, enforcing security policies, managing shared resources, and keeping the LAN/WAN running.

---

## What's inside

### Part 1 — Windows Server 2022 (VirtualBox)
| Area | What was done |
|---|---|
| **AD DS** | New forest `itlab.local`; DC01 promoted as Domain Controller |
| **OU design** | `ITLab` → `Departments (Ops, HR, IT)`, `Groups`, `Workstations`, `Servers`, `Disabled Users`; new computers redirected to `Workstations` |
| **Security groups** | `SG-Ops-Users`, `SG-HR-Users`, `SG-IT-Users`, `SG-IT-Admins`, `SG-All-Staff` (nested) |
| **DNS** | AD-integrated forward zone, reverse lookup zone, forwarder |
| **DHCP** | Authorized scope with exclusions and options 003/006/015, dynamic DNS updates |
| **GPO** | Password and lockout policy, USB storage block, 10-minute screen lock, corporate wallpaper, Control Panel restriction for Ops, drive mapping with item-level targeting |
| **Fine-Grained Password Policy** | Stricter rules for IT admins (14 chars, 3-attempt lockout) |
| **File shares** | Department folders with NTFS permissions per group and Access-Based Enumeration |
| **Onboarding automation** | PowerShell bulk user creation from CSV: unique usernames, correct OU, group membership, forced password change, CSV log |
| **Offboarding automation** | Disable, random password reset, strip groups, move to `Disabled Users`, write a technical clearance record |
| **Reporting** | HTML audit report: users per department, disabled, locked-out and stale accounts, computers, GPOs |
| **Client** | Windows 10 joined to the domain; policies verified with `gpresult` |
| **GPO documentation** | HTML summary of every GPO link, password policy, drive map and registry setting |

### Part 2 — Network (Cisco Packet Tracer)

> Built and tested in Packet Tracer 9.0.1. Open [`network/ITLab-TwoBranch.pkt`](network/ITLab-TwoBranch.pkt); device configs are in [`network/configs`](network/configs) and the build/test guide in [`docs/02-packet-tracer-guide.md`](docs/02-packet-tracer-guide.md).

| Area | What was done |
|---|---|
| **L2** | VLANs per department, 802.1Q trunks, port security (sticky MAC), PortFast + BPDU Guard, unused ports shut down |
| **L3** | Router-on-a-stick inter-VLAN routing, default routes to ISP |
| **Services** | DHCP pools per VLAN on the routers |
| **Internet** | NAT/PAT overload, with VPN traffic exempted |
| **VPN** | Site-to-site IPsec (IKE phase 1: AES-256 / SHA / PSK / DH group 5; phase 2: ESP-AES / SHA-HMAC) |
| **Management** | Management VLAN 99, SSH v2 only, local users, encrypted passwords, login banners |

```
   HQ: VLAN 10/20/30 ── SW-HQ ── R-HQ ──┐                ┌── R-BRANCH ── SW-BRANCH ── Branch: VLAN 10/20
                                        └──── R-ISP ─────┘
                                    ═══ IPsec VPN tunnel HQ ⇄ Branch ═══
```

---

## Repository structure

```
enterprise-it-lab/
├── scripts/
│   ├── 01-Set-ServerBasics.ps1        # static IP, time zone, rename
│   ├── 02-Install-ADDS.ps1            # install AD DS, promote to DC
│   ├── 03-Configure-DnsDhcp.ps1       # reverse zone, forwarder, DHCP scope
│   ├── 04-New-OUStructure.ps1         # OUs, security groups, redircmp
│   ├── 05-New-FileShares.ps1          # shares, NTFS permissions, wallpaper
│   ├── 06-New-BulkUsers.ps1           # onboarding: bulk users from CSV
│   ├── 07-Configure-GPOs.ps1          # GPOs + fine-grained password policy
│   ├── 07b-Configure-PasswordPolicyAndDriveMaps.ps1  # domain password policy + GPP drive maps
│   ├── 08-Disable-OffboardedUser.ps1  # offboarding / technical clearance
│   ├── 09-Get-ADReport.ps1            # HTML audit report
│   ├── 10-Get-GpoSummary.ps1          # HTML documentation of all GPO settings
│   └── client/Join-LabDomain.ps1      # domain join with DNS pre-checks
├── hyperv/                            # unattended VM build + PowerShell Direct automation
├── evidence/                          # transcripts and reports from the real lab run
├── data/users.csv                     # sample employees
├── network/
│   ├── configs/                       # R-HQ, R-BRANCH, R-ISP, SW-HQ, SW-BRANCH
│   └── ITLab-TwoBranch.pkt            # built Packet Tracer network
├── docs/
│   ├── 01-windows-server-guide.md     # step-by-step build guide
│   ├── 02-packet-tracer-guide.md      # topology, IP plan, tests
│   └── 03-interview-prep.md           # Q&A
└── screenshots/                       # evidence (see screenshots/README.md)
```

## Quick start

1. Build the Windows lab by following **[docs/01-windows-server-guide.md](docs/01-windows-server-guide.md)**.
2. Build the network by following **[docs/02-packet-tracer-guide.md](docs/02-packet-tracer-guide.md)**.

```powershell
# On DC01, elevated PowerShell, from the scripts folder
.\01-Set-ServerBasics.ps1           # reboots
.\02-Install-ADDS.ps1               # reboots
.\03-Configure-DnsDhcp.ps1
.\04-New-OUStructure.ps1
.\05-New-FileShares.ps1
.\06-New-BulkUsers.ps1 -CsvPath ..\data\users.csv
.\07-Configure-GPOs.ps1
.\07b-Configure-PasswordPolicyAndDriveMaps.ps1
.\08-Disable-OffboardedUser.ps1 -SamAccountName farhan.ahmed -Ticket INC-1042
.\09-Get-ADReport.ps1
.\10-Get-GpoSummary.ps1
```

## Lab results

The Windows part was built end-to-end on Hyper-V and every policy was verified on a domain-joined client. Full script transcripts are in [`evidence/`](evidence/).

| Check | Result |
|---|---|
| Domain `itlab.local` created, DC01 promoted | ✅ `Operation completed successfully` |
| DHCP lease to client | ✅ WS-OPS-01 received `192.168.10.100`, DNS `192.168.10.10`, dynamic A record registered |
| Bulk onboarding from CSV | ✅ 12 created, 0 failed — duplicate name handled as `rahim.uddin2` |
| Client joined domain | ✅ landed in `OU=Workstations` automatically (redircmp) |
| Computer GPOs on client | ✅ `COMP - Block USB Storage` (`Deny_All = 1`), `COMP - Screen Lock 10 min` (`600`), `Default Domain Policy` |
| User GPOs for an Ops user | ✅ `USR - Ops Restrictions`, `USR - Corporate Wallpaper`, `USR - Drive Mappings` |
| Drive maps with group targeting | ✅ `P:` → Public, `S:` → `Departments\Ops` only |
| Access-based enumeration | ✅ Ops user sees only the `Ops` folder in `\\DC01\Departments` |
| Domain password policy | ✅ 10 chars, complexity, history 10, lockout after 5 |
| Fine-grained policy for IT admins | ✅ `PSO-IT-Admins`: 14 chars, lockout after 3 |
| Offboarding | ✅ account disabled, groups removed, moved to `Disabled Users`, clearance record written |

The network part was built in Packet Tracer and all tests from the guide pass:

| Check | Result |
|---|---|
| VLANs and 802.1Q trunks | ✅ PCs in the right VLANs on both switches, Gi0/1 trunking |
| DHCP per VLAN | ✅ PCs received 10.10.10.11, 10.10.20.11, 10.10.30.11, 10.20.10.11, 10.20.20.11 |
| Inter-VLAN routing | ✅ HQ Ops → HQ HR ping succeeds |
| Internet via NAT/PAT | ✅ `ping 8.8.8.8` succeeds, PAT entries on R-HQ |
| Site-to-site IPsec VPN | ✅ HQ → Branch ping succeeds once the tunnel is up; `QM_IDLE`, encaps/decaps counters rise |
| Encryption on the wire | ✅ Simulation mode shows ESP (protocol 50) between the public IPs at R-ISP |
| ISP isolation | ✅ R-ISP has no routes to any 10.x network |
| SSH v2 management, port security | ✅ SSH reaches the login prompt; sticky MACs learned |

## Screenshots

**Active Directory — department OUs and users**
![ADUC](screenshots/03-aduc-ou-tree.png)

**Group Policy summary — links, password policies, drive maps, registry settings**
![GPO summary](screenshots/06-gpo-summary.png)

**DHCP lease and dynamic DNS record for the client**
| DHCP address leases | DNS forward zone |
|---|---|
| ![DHCP](screenshots/05-dhcp-leases.png) | ![DNS](screenshots/05-dns-zones.png) |

**Policies applied on the domain-joined Windows 10 client (logged on as an Ops user)**
| `gpresult` for the user | Corporate wallpaper (GPO) |
|---|---|
| ![gpresult](screenshots/08-gpresult-user.png) | ![Wallpaper](screenshots/09-client-desktop-wallpaper.png) |

| Mapped drives P: and S: | Only the Ops folder is visible | Control Panel blocked for Ops |
|---|---|---|
| ![Drives](screenshots/10-mapped-drives.png) | ![ABE](screenshots/11-access-based-enumeration.png) | ![Restriction](screenshots/12-control-panel-blocked.png) |

**Active Directory audit report**
![AD report](screenshots/13-ad-report.png)

**Packet Tracer — two-branch network**
![Topology](screenshots/20-pt-topology.png)

| VPN ping HQ → Branch (tunnel builds, then replies) | ESP-encrypted packet crossing the ISP |
|---|---|
| ![VPN ping](screenshots/25-vpn-ping.png) | ![ESP](screenshots/26-esp-simulation.png) |

| VLANs and trunk | IPsec SA counters | NAT translations |
|---|---|---|
| ![VLAN](screenshots/21-show-vlan-trunk.png) | ![IPsec](screenshots/24-crypto-ipsec-sa.png) | ![NAT](screenshots/23-nat-translations.png) |

All Packet Tracer screenshots are listed in [`screenshots/README.md`](screenshots/README.md).

## Automated build on Hyper-V

The whole Windows lab can be rebuilt without clicking through installers:

```powershell
cd hyperv
# Creates the private 'LabNet' switch, builds an answer-file ISO and installs Windows unattended
.\New-LabVM.ps1 -VMName DC01      -IsoPath <Server2022_Eval.iso> -MemoryGB 3
.\New-LabVM.ps1 -VMName WS-OPS-01 -IsoPath <Win10Ent_Eval.iso>   -MemoryGB 2.5

# Run the lab scripts inside the VMs over PowerShell Direct (no network needed)
. .\LabHelpers.ps1
Copy-LabRepoToVM -VMName DC01 -Credential (Get-LabCredential 'Administrator')
Invoke-LabScript -VMName DC01 -Credential (Get-LabCredential 'Administrator') -Script scripts\01-Set-ServerBasics.ps1

# Capture evidence
.\Save-VMScreenshot.ps1 -VMName WS-OPS-01 -Path ..\screenshots\client.png
.\Save-ConsoleScreenshot.ps1 -VMName DC01 -Console dsa.msc -TreePath itlab.local,ITLab,Departments,Ops -Path ..\screenshots\aduc.png
```

Lessons learned while building it:
- **Dynamic Memory starved the guests** (they shrank to 1 GB and stopped responding during role installs and first logon). Static memory fixed it.
- **MMC consoles need an elevated, interactive session**, and Task Scheduler closes everything a task started when the task ends. The screenshot helper keeps the task alive until the capture is done.
- The Windows 10 evaluation ISO from Microsoft is a 2022 build, so it shows *"Windows License is expired"*. This doesn't affect domain join or Group Policy.

## Tools

Windows Server 2022 · Active Directory · DNS · DHCP · Group Policy · PowerShell · Windows 11 · VirtualBox · Cisco Packet Tracer · Cisco IOS

> ⚠️ Lab only. Passwords in the network configs are placeholders for a closed simulation. Never reuse them on real equipment.
