# Part 1 — Windows Server, Active Directory, DNS, DHCP & GPO

Estimated time: 2–3 days (most of it is waiting for installs).

## 1. What you need

| Item | Where to get it | Notes |
|---|---|---|
| VirtualBox | virtualbox.org | Free |
| Windows Server 2022 Evaluation ISO | Microsoft Evaluation Center | Free 180-day trial |
| Windows 10/11 Enterprise Evaluation ISO | Microsoft Evaluation Center | Free 90-day trial. **Use Enterprise or Pro, not Home** — Home cannot join a domain |
| RAM | — | 8 GB minimum, 16 GB comfortable |
| Disk | — | ~80 GB free |

## 2. Create the VMs

| VM | RAM | CPU | Disk | Network adapter 1 |
|---|---|---|---|---|
| DC01 (Windows Server 2022, **Desktop Experience**) | 2–4 GB | 2 | 50 GB | Internal Network, name `LabNet` |
| WS-OPS-01 (Windows 10/11) | 2–4 GB | 2 | 50 GB | Internal Network, name `LabNet` |

> **Why Internal Network?** The VMs talk only to each other, just like an office LAN, and your home router's DHCP can't interfere with the lab DHCP server.
>
> Need internet inside the VMs for updates? Add a temporary **Adapter 2 = NAT** to DC01, then disable it when done.

📸 Screenshot: VirtualBox showing both VMs and the `LabNet` network setting.

## 3. Lab addressing

| Item | Value |
|---|---|
| Domain | `itlab.local` (NetBIOS `ITLAB`) |
| DC01 | `192.168.10.10/24` |
| Gateway (option 003) | `192.168.10.1` |
| DNS for clients | `192.168.10.10` |
| DHCP scope | `192.168.10.100 – 192.168.10.200` (excluded `.190–.200`) |

## 4. Copy the scripts to the server

The easiest way is a VirtualBox **Shared Folder** (Devices → Shared Folders) pointing at this repo's folder. You can also make an ISO of the folder, or paste the scripts into Notepad.

On the server, open **PowerShell as Administrator**:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force
cd C:\Lab\enterprise-it-lab\scripts     # wherever you copied it
Get-NetAdapter                          # note the adapter name, usually "Ethernet"
```

## 5. Run the scripts in order

### Step 1 — Static IP, time zone, rename → reboots
```powershell
.\01-Set-ServerBasics.ps1
```

### Step 2 — Install AD DS and promote to Domain Controller → reboots
```powershell
.\02-Install-ADDS.ps1
```
After the reboot, log in as `ITLAB\Administrator`.

📸 Screenshot: Server Manager → Local Server showing the domain `itlab.local`.

### Step 3 — DNS reverse zone + DHCP
```powershell
.\03-Configure-DnsDhcp.ps1
```
📸 Screenshot: DNS Manager (forward + reverse zones) and the DHCP console showing the scope and options.

### Step 4 — OUs and security groups
```powershell
.\04-New-OUStructure.ps1
```
📸 Screenshot: Active Directory Users and Computers (ADUC) with the `ITLab` OU tree expanded.

### Step 5 — File shares and wallpaper
```powershell
.\05-New-FileShares.ps1
```

### Step 6 — Bulk create users from CSV (onboarding)
Preview first, then run for real:
```powershell
.\06-New-BulkUsers.ps1 -CsvPath ..\data\users.csv -WhatIf
.\06-New-BulkUsers.ps1 -CsvPath ..\data\users.csv
```
Use an initial password like `Welcome@2026!` (it must meet the password policy). The CSV deliberately contains **two people named Rahim Uddin**. The script gives the second one the username `rahim.uddin2`, which is a good detail to mention in an interview.

📸 Screenshot: the script output table, plus ADUC showing users inside `Ops`, `HR`, `IT`.

### Step 7 — Group Policy
```powershell
.\07-Configure-GPOs.ps1
```

Then set the domain password policy and the drive maps. These two have no built-in PowerShell cmdlet. **Either** run the script, which writes the same SYSVOL files the editor would:

```powershell
.\07b-Configure-PasswordPolicyAndDriveMaps.ps1
```

**or** do these **two GUI steps** in **Group Policy Management** (`gpmc.msc`). Doing them once by hand is worth it, because interviewers ask how:

**a) Domain password policy** — right-click **Default Domain Policy** → Edit →
`Computer Configuration > Policies > Windows Settings > Security Settings > Account Policies`

| Password Policy | Value |
|---|---|
| Enforce password history | 10 |
| Maximum password age | 90 days |
| Minimum password age | 1 day |
| Minimum password length | 10 |
| Password must meet complexity requirements | Enabled |

| Account Lockout Policy | Value |
|---|---|
| Account lockout threshold | 5 invalid attempts |
| Account lockout duration | 15 minutes |
| Reset account lockout counter after | 15 minutes |

> Domain password policy can **only** come from a GPO linked at the domain level. That's why the IT admins get their stricter rules through a **Fine-Grained Password Policy** (`PSO-IT-Admins`, created by the script). This is a common interview question.

**b) Drive mappings** — right-click **USR - Drive Mappings** → Edit →
`User Configuration > Preferences > Windows Settings > Drive Maps` → New → Mapped Drive

| Drive | Location | Action | Item-level targeting |
|---|---|---|---|
| `P:` | `\\DC01\Public` | Update | none (everyone) |
| `S:` | `\\DC01\Departments\Ops` | Update | Security Group = `ITLAB\SG-Ops-Users` |
| `S:` | `\\DC01\Departments\HR` | Update | Security Group = `ITLAB\SG-HR-Users` |
| `S:` | `\\DC01\Departments\IT` | Update | Security Group = `ITLAB\SG-IT-Users` |

(Common tab → tick **Item-level targeting** → Targeting… → New Item → Security Group.)

📸 Screenshot: GPMC showing all GPOs linked to their OUs, plus the Drive Maps window.

## 6. Join the Windows client to the domain

On **WS-OPS-01**, set the network adapter to DHCP. Then in an admin PowerShell:
```powershell
ipconfig /all          # should show IP 192.168.10.1xx and DNS 192.168.10.10
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force
.\client\Join-LabDomain.ps1 -NewName WS-OPS-01
```
After the reboot, log in as an Ops user, e.g. `ITLAB\rahim.uddin`, with the initial password. You'll be forced to change it.

📸 Screenshot: the DHCP console → Address Leases showing the client lease.

## 7. Prove the policies work (best screenshots)

On the client, logged in as an Ops user:
```cmd
gpupdate /force
gpresult /r
whoami /groups
net use
```

| Test | Expected result |
|---|---|
| `gpresult /r` | Lists the COMP and USR policies as applied |
| Desktop | Corporate wallpaper, user can't change it |
| Plug in a USB stick (VirtualBox → Devices → USB) | Access denied |
| Open Control Panel (Ops user) | Blocked by policy |
| File Explorer | `P:` and `S:` drives mapped; `S:` shows only the Ops folder |
| Try `\\DC01\Departments\HR` | Access denied (HR folder not even visible, thanks to Access-Based Enumeration) |
| Leave the PC idle 10 min | Screen locks |
| Type the wrong password 5 times | Account locks. Unlock it in ADUC or with `Unlock-ADAccount` |

📸 Screenshot: `gpresult /r` output, the wallpaper, the mapped drives, and the USB "access denied" message.

## 8. Offboarding and the audit report

```powershell
.\08-Disable-OffboardedUser.ps1 -SamAccountName farhan.ahmed -Ticket INC-1042
.\09-Get-ADReport.ps1
.\10-Get-GpoSummary.ps1
```
📸 Screenshot: the clearance record in `logs\`, the user inside `Disabled Users`, the AD report and the GPO summary.

> **Prefer Hyper-V?** Everything above can also be run unattended from the host. See "Automated build on Hyper-V" in the README and the scripts in `hyperv/`.

## 9. Troubleshooting

| Problem | Likely cause / fix |
|---|---|
| Client: "An Active Directory Domain Controller could not be contacted" | Client DNS isn't `192.168.10.10`. Check `ipconfig /all` and `nslookup itlab.local` |
| Client gets a `169.254.x.x` address | No DHCP. Check both VMs are on Internal Network `LabNet`, scope is active, server is authorized |
| GPO not applying | Is the user/computer in the OU where the GPO is linked? Run `gpresult /r` and `gpupdate /force`. Computer policies may need a reboot |
| Wallpaper not changing | Log off and on again. The wallpaper policy doesn't work on Windows Home editions |
| `New-ADUser` password error | Initial password doesn't meet the policy. Use a longer, complex one |
| Script "cannot be loaded because running scripts is disabled" | `Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force` |
