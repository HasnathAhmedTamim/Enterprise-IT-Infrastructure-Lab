# Part 2 — Two-Branch Network in Cisco Packet Tracer

Estimated time: 1–2 days.

Packet Tracer is free. Sign up at Cisco Networking Academy (netacad.com) and download it from the resources section.

## 1. Topology

```
        HQ (Mirpur)                                          Branch
 ┌──────────────────────┐                           ┌──────────────────────┐
 │ PC-OPS  PC-HR  PC-IT │                           │   PC-OPS    PC-HR    │
 │ VLAN10  VLAN20 VLAN30│                           │   VLAN10    VLAN20   │
 │    \      |      /   │                           │      \        /      │
 │      [ SW-HQ 2960 ]  │                           │  [ SW-BRANCH 2960 ]  │
 │           │ Gi0/1    │                           │         │ Gi0/1      │
 │        trunk         │                           │      trunk           │
 │           │ G0/0     │                           │         │ G0/0       │
 │      [ R-HQ 2911 ]   │                           │   [ R-BRANCH 2911 ]  │
 └───────────┼──────────┘                           └─────────┼────────────┘
             │ G0/1  203.0.113.1/30          198.51.100.1/30   │ G0/1
             │                                                 │
             │ G0/0  203.0.113.2       198.51.100.2   G0/1     │
             └──────────────[ R-ISP 2911 ]─────────────────────┘
                              Lo0 8.8.8.8  ("internet")

        ════════════ IPsec site-to-site VPN tunnel (HQ ⇄ Branch) ════════════
```

## 2. IP plan

| Site | VLAN | Name | Subnet | Gateway | DHCP range |
|---|---|---|---|---|---|
| HQ | 10 | OPS | 10.10.10.0/24 | 10.10.10.1 | .11 – .254 |
| HQ | 20 | HR | 10.10.20.0/24 | 10.10.20.1 | .11 – .254 |
| HQ | 30 | IT | 10.10.30.0/24 | 10.10.30.1 | .11 – .254 |
| HQ | 99 | MGMT | 10.10.99.0/24 | 10.10.99.1 | static: SW-HQ = .2 |
| Branch | 10 | OPS | 10.20.10.0/24 | 10.20.10.1 | .11 – .254 |
| Branch | 20 | HR | 10.20.20.0/24 | 10.20.20.1 | .11 – .254 |
| Branch | 99 | MGMT | 10.20.99.0/24 | 10.20.99.1 | static: SW-BRANCH = .2 |
| WAN | — | HQ ⇄ ISP | 203.0.113.0/30 | — | — |
| WAN | — | Branch ⇄ ISP | 198.51.100.0/30 | — | — |

> **Design choice:** HQ uses `10.10.x.x` and Branch uses `10.20.x.x`, so each site can be matched with a single `/16` in the VPN and NAT ACLs. Clean summarization like this is worth mentioning in an interview.

## 3. Build it

1. Place devices: **3× 2911 routers** (R-HQ, R-BRANCH, R-ISP), **2× 2960-24TT switches**, **5 PCs** (3 at HQ, 2 at Branch).
2. Cable the devices. Router ↔ router links need **Copper Cross-Over** (Packet Tracer keeps them down with straight-through); everything else is **Copper Straight-Through**:

| From | To | Cable |
|---|---|---|
| R-HQ G0/0 | SW-HQ Gi0/1 | Straight-through |
| R-HQ G0/1 | R-ISP G0/0 | **Cross-over** |
| R-BRANCH G0/0 | SW-BRANCH Gi0/1 | Straight-through |
| R-BRANCH G0/1 | R-ISP G0/1 | **Cross-over** |
| HQ PC-OPS | SW-HQ Fa0/1 | Straight-through |
| HQ PC-HR | SW-HQ Fa0/9 | Straight-through |
| HQ PC-IT | SW-HQ Fa0/17 | Straight-through |
| Branch PC-OPS | SW-BRANCH Fa0/1 | Straight-through |
| Branch PC-HR | SW-BRANCH Fa0/13 | Straight-through |

3. **Enable the security license on R-HQ and R-BRANCH first** (see the top of their config files), then `reload`. Without it the `crypto` commands don't exist. This is the step people most often get stuck on.
4. Open each device → **CLI** tab and paste its config from `network/configs/`:
   - `R-ISP.txt`, `R-HQ.txt`, `R-BRANCH.txt`, `SW-HQ.txt`, `SW-BRANCH.txt`
   - Paste in chunks if the CLI drops lines.
   - If `crypto key generate rsa general-keys modulus 1024` is rejected, type `crypto key generate rsa` and answer `1024` at the prompt.
5. On every PC: **Desktop → IP Configuration → DHCP**. Each PC should receive an address in its VLAN.

## 4. Tests (and what to screenshot)

| # | Test | Command / action | Expected |
|---|---|---|---|
| 1 | VLANs exist | `show vlan brief` on switches | Ports in the right VLANs |
| 2 | Trunk is up | `show interfaces trunk` | Gi0/1 trunking, VLANs allowed |
| 3 | DHCP works | PC → IP Configuration; `show ip dhcp binding` on router | PC gets 10.x.x.11+ |
| 4 | Inter-VLAN routing (L3) | HQ PC-OPS → `ping 10.10.20.11` (PC-HR) | Replies |
| 5 | Internet via NAT | Any PC → `ping 8.8.8.8`; `show ip nat translations` on its router | Replies; PAT entries shown |
| 6 | **VPN** | HQ PC-OPS → `ping 10.20.10.11` (Branch PC-OPS) | First 1–2 pings may time out while the tunnel builds, then replies |
| 7 | VPN is encrypting | `show crypto isakmp sa` and `show crypto ipsec sa` on R-HQ | `QM_IDLE`; `#pkts encaps/decaps` increase each time you ping |
| 8 | ISP can't see private nets | `show ip route` on R-ISP | Only 203.0.113.0, 198.51.100.0 and 8.8.8.8, no 10.x routes |
| 9 | SSH management | HQ PC-IT → Desktop → Command Prompt → `ssh -l admin 10.10.30.1` | Login prompt |
| 10 | Port security | `show port-security` | Sticky MACs learned |

**Bonus screenshot:** switch to **Simulation mode**, filter on ICMP, and ping HQ → Branch. Click the packet at R-ISP: the PDU (outer IPs 203.0.113.1 → 198.51.100.1, protocol 50) shows the **ESP** header, which proves the traffic is encrypted.

## 5. Save your work

`File → Save As` → `network/ITLab-TwoBranch.pkt`. Commit the `.pkt` file to GitHub too, so an interviewer can open it.

## 6. Troubleshooting

| Problem | Fix |
|---|---|
| `crypto` command not recognized | Security license not enabled or router not reloaded |
| PC gets `169.254.x.x` | Port in the wrong VLAN, trunk down, or subinterface missing `encapsulation dot1Q` |
| Inter-VLAN ping fails | Check `show ip interface brief` on the router: subinterfaces up? PCs' gateway correct? |
| VPN ping fails forever | ACL 110 must mirror on both sides; pre-shared key and peer IPs must match; NAT ACL 120 must **deny** VPN traffic first |
| `ping 8.8.8.8` fails | `ip nat inside` / `ip nat outside` on the wrong interfaces, or missing default route |
| WAN link stays red between routers | Use a Copper Cross-Over cable for router ↔ router links |
