# Azure for Students 订阅

独立账号的 Azure for Students 订阅（$100 额度 + 12 个月免费服务）。只放免费额度内的规格；超出部分从额度扣，
额度耗尽订阅即停用、资源全部下线——所以免费额度以外的东西都要在 `main.tf` 里写明。

| 资源 | 免费额度 | 说明 |
|---|---|---|
| `az-arm` B2pts v2（ARM，Ubuntu 24.04） | 750 h/月 | 唯一有公网 IP（`terraform output arm_public_ip`），SSH 入口 |
| `az-amd` B2ats v2（x86，Ubuntu 24.04） | 750 h/月 | 无公网 IP，出网走 default outbound；`ssh -J ubuntu@<arm ip> ubuntu@10.0.1.11` |
| `az-win` B2ats v2（Windows Server 2025 Core smalldisk） | Windows 750 h/月（与 Linux 分开计） | 无公网 IP，10.0.1.12；本地管理员在 Bao `kv/infra/azure/az-win` |
| 2 × P6 64 GB | 2 块 | 两台 Linux 的系统盘 |
| `az-win` 系统盘 StandardSSD 32 GB（E4） | **不免费** | 约 $2.4/月；1 GiB 内存只能跑 Core |
| `ddupanhomelab` blob `backup` / share `files` | 各 5 GB | share 配额硬限 5 GB |
| 公网 IPv4（Standard） | **不免费** | 约 $3.65/月 |

区域：订阅策略只允许 australiaeast、westus2、indiasouthcentral、malaysiawest、indonesiacentral，
只有 australiaeast 两种免费规格都有。B1s 只在 indiasouthcentral，且第三块盘不免费，所以没开。

## 回家的路由

`az-arm` 是到 vyos-rtr 的 WireGuard 端点（NSG 开 UDP 51820，NIC 开 IP forwarding）。子网的 route table
把 `192.168.10.0/24`、`10.60.0.0/14` 指向 `az-arm`（10.0.1.10）。隧道和 BGP 本身不在这个 root。
隧道建好之前，`az-amd`/`az-win` 发往这两个网段的包会被丢弃（本来也不通）。

## 运行

不进 CI（CI 没有 Azure 身份）。登录放在单独的配置目录，不覆盖 ddupan.top 那份：

```bash
export AZURE_CONFIG_DIR=~/.azure-students
az login --use-device-code          # 新账号
# BAO_ADDR/BAO_TOKEN 用 SPIRE local-development 登录取得
python3 .gitea/scripts/tf.py run infrastructure/azure/terraform plan
```

`tf.py` 从 `kv/infra/terraform/azure` 取 `ssh_public_key`（与 OCI 相同的登录公钥）。

`resource_provider_registrations = "none"`：默认会尝试注册约 20 个 RP 并在这个订阅上失败。
新增其他类型的资源前先 `az provider register -n <namespace>`。

## 未做

- 成本告警：按惯例接入 `platform/observability/metrics/exporters/cloud-cost.yaml`，不用 Azure 预算邮件。
- SSH CA 信任、Chef/SPIRE 接入：先确定两台机器的用途。
