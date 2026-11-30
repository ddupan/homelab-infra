# Azure for Students 订阅

独立账号的 Azure for Students 订阅（$100 额度 + 12 个月免费服务）。只放免费额度内的规格；超出部分从额度扣，
额度耗尽订阅即停用、资源全部下线——所以免费额度以外的东西都要在 `main.tf` 里写明。

| 资源 | 免费额度 | 说明 |
|---|---|---|
| `az-arm` B2pts v2（ARM，Ubuntu 24.04） | 750 h/月 | 唯一有公网 IP（`terraform output arm_public_ip`），SSH 入口 |
| `az-amd` B2ats v2（x86，Ubuntu 24.04） | 750 h/月 | 无公网 IP，出网走 default outbound；`ssh -J panxiao81@<arm ip> panxiao81@10.63.0.11` |
| 2 × P6 64 GB | 2 块 | 两台的系统盘 |
| `ddupanhomelab` blob `backup` / share `files` | 各 5 GB | share 配额硬限 5 GB |
| 公网 IPv4（Standard） | **不免费** | 约 $3.65/月 |

区域：订阅策略只允许 australiaeast、westus2、indiasouthcentral、malaysiawest、indonesiacentral，
只有 australiaeast 两种免费规格都有。B1s 只在 indiasouthcentral，且第三块盘不免费，所以没开。

定位：订阅只有 12 个月，这里只放没了也不心疼、不需要迁移的东西（外部探针、ARM64 测试、实验节点）。
不放 DC 或任何要长期保留的服务；dc2 去 OCI（永久免费）。

Windows（2026-11-30 试过后移除）：Windows 有独立的免费 meter（账单里 `Basv2 Series Windows - B2ats v2 - Free`，
与 Linux 的 `Basv2 Series` 分开），但两块免费 P6 已被 Linux 占用，系统盘要付费（E4 加 IO 约 730 JPY/月，
是整个 root 最贵的一项）；B2ats v2 只有 1 GiB 内存，桌面版不可用，Core 又没价值。要用 Windows 用家里的 winadmin。

## 回家的路由

`az-arm` 是到 vyos-rtr 的 WireGuard 端点（NSG 开 UDP 51820，NIC 开 IP forwarding）。子网的 route table
把 `192.168.10.0/24`、`10.60.0.0/14` 指向 `az-arm`（10.63.0.10）。隧道和 BGP 本身不在这个 root。

隧道是 vyos-rtr `wg43`（`infrastructure/proxmox` 的 `vyos_router`，主动连 az-arm UDP 51820）↔ az-arm
`wg-vyos`（`../ansible` 的 `site.yml`），其上 eBGP 65002↔65004：VyOS 只收 `10.63.0.0/24`，只发 LAN 与
`10.60.0.0/14`。`10.63.0.0/24` 落在 /14 内，IX 收到的仍只是那条汇总。两端私钥各自在本机生成；公钥写在
`vyos_router` 的 `vyos_azure_public_key` 和 `../ansible/group_vars/all.yml` 的 `azure_vyos_public_key`。
重建 az-arm 会换钥，要同步改前者。

检查：vyos-rtr 上 `show bgp summary`（`10.63.255.2` Established，PfxRcd 1）、`show ip route 10.63.0.0/24`；
az-arm 上 `sudo wg show wg-vyos latest-handshakes`、`sudo vtysh -c 'show bgp summary'`。az-arm 的 WireGuard
刚重启时 VyOS 还在用旧会话发包，一个 rekey 周期（2 分钟内）后自行恢复。

## 运行

不进 CI（CI 没有 Azure 身份）。登录放在单独的配置目录，不覆盖 ddupan.top 那份：

```bash
export AZURE_CONFIG_DIR=~/.azure-students
az login --use-device-code          # 新账号
# BAO_ADDR/BAO_TOKEN 用 SPIRE local-development 登录取得
python3 .github/scripts/tf.py run infrastructure/azure/terraform plan
```

`tf.py` 从 `kv/infra/terraform/azure` 取 `ssh_public_key`（与 OCI 相同的登录公钥）。

`resource_provider_registrations = "none"`：默认会尝试注册约 20 个 RP 并在这个订阅上失败。
新增其他类型的资源前先 `az provider register -n <namespace>`。

## 未做

- 成本告警：按惯例接入 `platform/observability/metrics/exporters/cloud-cost.yaml`，不用 Azure 预算邮件。
- SSH CA 信任、Chef/SPIRE 接入：先确定两台机器的用途。
