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
| **Client** | Windows 10/11 joined to the domain; policies verified with `gpresult` |

### Part 2 — Network (Cisco Packet Tracer)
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
│   ├── 08-Disable-OffboardedUser.ps1  # offboarding / technical clearance
│   ├── 09-Get-ADReport.ps1            # HTML audit report
│   └── client/Join-LabDomain.ps1      # domain join with DNS pre-checks
├── data/users.csv                     # sample employees
├── network/
│   ├── configs/                       # R-HQ, R-BRANCH, R-ISP, SW-HQ, SW-BRANCH
│   └── ITLab-TwoBranch.pkt            # Packet Tracer file (add after building)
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
```

## Screenshots

<!-- Replace each line with your image once captured, e.g. ![ADUC](screenshots/03-aduc-ou-tree.png) -->
| | |
|---|---|
| AD OU structure | `screenshots/03-aduc-ou-tree.png` |
| Bulk user creation | `screenshots/04-bulk-users-output.png` |
| GPOs linked | `screenshots/06-gpmc-links.png` |
| `gpresult /r` on client | `screenshots/08-gpresult.png` |
| USB blocked | `screenshots/09-usb-denied.png` |
| Packet Tracer topology | `screenshots/20-pt-topology.png` |
| VPN up (`show crypto ipsec sa`) | `screenshots/24-crypto-ipsec-sa.png` |

## Tools

Windows Server 2022 · Active Directory · DNS · DHCP · Group Policy · PowerShell · Windows 11 · VirtualBox · Cisco Packet Tracer · Cisco IOS

> ⚠️ Lab only. Passwords in the network configs are placeholders for a closed simulation. Never reuse them on real equipment.
