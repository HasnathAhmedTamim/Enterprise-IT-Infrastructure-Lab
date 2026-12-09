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

## Packet Tracer — to do
- [ ] `20-pt-topology.png` — full topology with labels
- [ ] `21-show-vlan-trunk.png` — `show vlan brief` + `show interfaces trunk`
- [ ] `22-intervlan-ping.png` — ping between VLANs
- [ ] `23-nat-translations.png` — `show ip nat translations`
- [ ] `24-crypto-ipsec-sa.png` — `show crypto ipsec sa` with encaps/decaps counters
- [ ] `25-vpn-ping.png` — HQ PC → Branch PC ping succeeding
- [ ] `26-esp-simulation.png` — Simulation mode showing the ESP-encrypted packet
