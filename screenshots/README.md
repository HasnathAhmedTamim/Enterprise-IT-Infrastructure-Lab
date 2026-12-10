# Screenshot checklist

## Windows Server / client — captured from the Hyper-V lab
- [x] `03-aduc-ou-tree.png` — ADUC with ITLab > Departments > Ops and its users
- [x] `05-dhcp-leases.png` — DHCP address lease for WS-OPS-01
- [x] `05-dns-zones.png` — DNS forward zone with the client's dynamic A record
- [x] `06-gpo-summary.png` — GPO links, password policies, drive maps, registry settings
- [x] `08-gpresult-user.png` — `gpresult /r` for an Ops user on the client
- [x] `09-client-desktop-wallpaper.png` — corporate wallpaper applied by GPO
- [x] `10-mapped-drives.png` — `P:` and `S:` mapped by Group Policy Preferences
- [x] `11-access-based-enumeration.png` — Ops user only sees the Ops department folder
- [x] `12-control-panel-blocked.png` — Control Panel blocked for Ops users
- [x] `13-ad-report.png` — HTML Active Directory audit report

USB blocking can't be shown with a real USB stick in Hyper-V. The proof is in [`../evidence/client-computer-policies.txt`](../evidence/client-computer-policies.txt): the policy is applied and `Deny_All = 1`.

## Packet Tracer — captured from `network/ITLab-TwoBranch.pkt`
- [x] `20-pt-topology.png` — full topology with labels
- [x] `21-show-vlan-trunk.png` — `show vlan brief` + `show interfaces trunk`
- [x] `22-intervlan-ping.png` — ping between VLANs
- [x] `23-nat-translations.png` — `show ip nat translations`
- [x] `24-crypto-ipsec-sa.png` — `show crypto ipsec sa` with encaps/decaps counters
- [x] `25-vpn-ping.png` — HQ PC → Branch PC ping succeeding
- [x] `26-esp-simulation.png` — Simulation mode showing the ESP-encrypted packet
- [x] `27-sw-branch-vlan-trunk.png` — SW-BRANCH `show vlan brief` + `show interfaces trunk`
- [x] `28-pc-dhcp-ipconfig.png` — HQ PC-OPS `ipconfig` with a DHCP address (10.10.10.11)
- [x] `29-nat-ping-internet.png` — HQ PC → `ping 8.8.8.8` through PAT
- [x] `30-isp-route-table.png` — `show ip route` on R-ISP: no 10.x routes
- [x] `31-ssh-login-prompt.png` — `ssh -l admin 10.10.30.1` from HQ PC-IT reaches the password prompt
- [x] `32-port-security.png` — `show port-security` with sticky MACs learned on SW-HQ
