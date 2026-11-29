# Ayatori LoadBalancer 主机

Ayatori LoadBalancer（ADR-0012）的数据面主机：HAProxy + Data Plane API + Ayatori LB agent。主机配置由
Cinc（`homelab_loadbalancer` cookbook）负责，`lb_*` 配置段由 Ayatori 经 Data Plane API 写入；是否宣告
某个 VIP 由每台主机上的 agent 在本机判断（ADR-0014/0015），agent 内嵌 GoBGP，只主动连 VyOS。网络规则见
[`../network/README.md`](../network/README.md)。

| 主机 | 环境 | PVE | VMID | 地址 |
|---|---|---|---|---|
| lb-prod-1 | prod | pve3 | 160 | 10.60.0.30 |
| lb-prod-2 | prod | pve1 | 161 | 10.60.0.31 |
| lb-dev-1 | dev | pve1 | 162 | 10.60.0.32 |
| lb-dev-2 | dev | pve2 | 163 | 10.60.0.33 |

- 每个环境两台、分在不同 PVE 节点；pve3 按约定放基础设施，Prod 有一台在那里。
- 无特权 LXC，Debian 13，1 核 / 512 MiB / 4 GiB `local-lvm`。主机无状态：Cinc 重建节点配置，
  Ayatori 重新收敛 `lb_*`，所以不用 DRBD，也不进 PVE HA（冗余靠两台主机和 BGP）。
- 放在 labnet；环境由 BGP AS 区分（Prod 65100、Dev 65101），与地址无关。邻居是 VyOS
  `10.60.0.1`，它对内以 AS 65002 出现；VyOS 侧每台主机一条静态邻居。
- 部署时才确定的值（AS、邻居、VIP 段、Basic 哈希、agent 所用的 Ayatori release 版本）在
  `../chef/policies/loadbalancer-{prod,dev}.rb`，不在 cookbook 里。agent 从该 Ayatori release 的附件安装，
  `/status` 与 `/metrics` 在 `<主机地址>:9641`，controller 读 `/status` 判断就绪。

## 部署顺序

1. **建 LXC 并注册 DNS**（需要 `BAO_TOKEN` 读 PowerDNS key，laptop 上 SPIFFE
   `local-development` 登录即可）：
   ```bash
   cd infrastructure/loadbalancer/ansible
   ansible-playbook lxc.yml --check
   ansible-playbook lxc.yml
   ```
2. **Cinc converge**（首次会做 SPIRE enrollment，同样需要 `BAO_TOKEN`）：
   ```bash
   cd infrastructure/chef/ansible
   ansible-playbook converge.yml --check -l 'lb-*,localhost'
   ansible-playbook converge.yml -l 'lb-*,localhost'
   ```
3. **VyOS 接入**：`LB-PROD`/`LB-DEV` peer-group 与每台主机的静态邻居，在
   `infrastructure/proxmox/ansible/roles/vyos_router/defaults/main.yml` 的 LB 邻居列表中加一行。
   （IX 经 BGP 学到 10.62 的汇总后 LAN 才能访问 VIP；OSPF→BGP 已于 2026-10-16 完成。）
4. **Ayatori 侧**：凭据 ExternalSecret，以及部署 inventory 中的 `ayatori_loadbalancer.hosts`（每台主机的
   `name`、`data_plane_url`、`agent_url`），部署 role 据此创建 LoadBalancerHost。Data Plane API 必须以 lab
   名访问：服务端证书经 ACME 签发，没有 IP SAN。
