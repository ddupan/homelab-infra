# OCI 迁移设计：k0s + dc2 + SSO 上云

状态：**设计，未实施**（2026-11-30 定稿）。实施顺序见文末，每一步单独 PR。

## 目标

**防的是 laptop 挂掉，不是 WAN 抖动。** laptop 是 Bao、k3s、NFS、dc1 的单点；目标是 laptop 停机
**数小时**（重启、修复）期间，人类入口（SSO、Gitea）在 OCI 上照常可用。数周级的停机（重装）不在
本设计范围：那时 Bao 和 SPIRE 根也一起没了，见「不做的事」。

代价已接受：SSO 搬上 OCI 后，LAN 上每次 OIDC 登录都要过 WAN。WAN 抖动时人本来也干不了什么，
所以不做 LAN/公网双活。`docs/gitea-oci-migration-plan.md` 当时「iam-login 不跟着迁」的理由就是这条，
现在明确推翻。

## 资源账

A1 已实测：PAYG 账户仍按旧额度免费（11 月 1528 OCPU·h / 9171 GB·h 越过新规则 1500/9000 后费用为 0，
#79/#115）。免费池是**月度累计**，不是每小时速率。

| 资源 | 用途 | 免费额度 |
|---|---|---|
| A1 2/12 × 2 | k0s 两个节点，都是 controller+worker | 4 OCPU / 24 GB，用满 |
| E2.1.Micro（现有） | `homelab-amd`，LAN↔OCI 路由（WireGuard/BGP） | 2 台中的 1 |
| E2.1.Micro（新增） | dc2 | 2 台中的 2 |
| 启动盘 50 GB × 4 | 上面四台 | 200 GB，用满 |
| MySQL.Free | k0s 的 kine datastore、JuiceFS 元数据、Gitea、iam-login、SPIRE 下游 datastore | 每 tenancy 1 个，50 GB |
| Object Storage | JuiceFS 数据、备份 | 20 GB（现用约 3.7 GB） |
| Network Load Balancer | Envoy Gateway 的公网入口 | 免费 |

**块存储已经没有免费余量。** OCI 块存储卷最小 50 GB（CSI PVC 申请更小也会被取整到 50 GB），
每个有状态 PVC 都是一整块付费卷（约 2 美元/月，未核价）。所以默认存储是 JuiceFS，块存储 PVC
只给 JuiceFS 扛不住的东西，单独评审。

`homelab-vm`（现 oci-arm，100 GB 启动盘）在 Gitea 迁入集群后删除，否则启动盘装不下。

## 决定

| 项 | 选择 | 理由 |
|---|---|---|
| 编排 | 自建 k0s，2 × A1 2/12，两台都跑 controller+worker；Terraform 建 VM，`k0sctl` 声明集群 | 生态（Flux/ESO/cert-manager）与 LAN 一致。k3s 的开箱组件（Traefik、ServiceLB、local-path）本来就用不上，k0s 更干净。不选 OKE Basic：不支持外部 OIDC 认证和 OIDC Discovery（要收费的 Enhanced 集群）；节点池升级会换实例，surge 节点又会被 200 GB / 4·24 的 quota 挡住。k0s 原地升级（autopilot 或 `k0sctl apply`），实例 OCID 不变 |
| 控制面存储 | kine → MySQL.Free | 两台 controller 都无状态，避开两节点 etcd 凑不成 quorum。单点挪到 Oracle 托管的 MySQL 上。⚠ kine 连接池默认不设上限，sandbox k3s 就是这样把 PG 连接打满的，必须显式限住 |
| apiserver 认证 | 结构化认证配置，issuer 为 iam-login（日常）+ Google（break-glass） | 接 `k8s-oidc-workstream` 的设计；iam-login 跑在这个集群上，所以必须有不依赖它的第二个 issuer |
| 云集成 | 自装 OCI cloud-controller-manager 和 CSI，instance principal 授权 | NLB 由 CCM 创建；CSI 只给单独评审过的块存储 PVC |
| CNI | overlay（k0s 默认 kube-router 或 flannel，实施时定） | Pod 网段不进 VCN 路由，不用和 LAN 的 `10.60.0.0/14`、`192.168.10.0/24`、Tailscale 网段一起规划。代价是 NSG 管不到单个 Pod |
| 存储 | JuiceFS CSI：元数据 MySQL.Free，数据 Object Storage，加密 | 免费。**Raft、PostgreSQL、SQLite、LevelDB、Bleve 一律不放 JuiceFS** |
| 入口 | Envoy Gateway（Gateway API），Service 用 OCI NLB（`oci.oraclecloud.com/load-balancer-type: "nlb"`） | 与 LAN 同一套 HTTPRoute 写法；NLB 免费 |
| 公网 DNS | 集群里的 external-dns 管 Cloudflare 记录 | NLB 由 CCM 创建，IP 不归 Terraform；「记录跟创建者走」。reserved public IP 印象是付费，不用。Cloudflare token 共用 `kv/infra/terraform/cloudflared`（少一把钥匙） |
| 源站防护 | 记录开 Cloudflare 代理，NLB 443 只放 Cloudflare IP 段 | 同 Gitea 现状，爬虫绕不过 WAF |
| SSH | 不暴露 | 现在不用 git over SSH |
| SPIRE | 嵌套：集群里一个下游 server，`UpstreamAuthority "spire"` 挂到 laptop 的 server；trust domain 仍为 `ddupan.top`；节点用 `k8s_psat` 认证；datastore MySQL.Free；下游 CA TTL ≥ 24 h | ID 不变；laptop 停机数小时内 OCI 上的 SVID 仍能续签。联邦（新 trust domain）对这个目标没有好处。节点实例固定，`oci_instance` 认证也可用；集群内 agent 用 `k8s_psat` 更简单 |
| Bao | OCI 上不部署 | Tailscale 长期在线，ESO 读 LAN 的 Bao；laptop 停机时已同步的 Secret 留在集群里，数小时内够用 |
| AD | dc2：Samba `domain join … DC`，私有子网，无公网 IP；FSMO 留在 dc1 | SSO 上云就要求 LDAP 不随 laptop 一起倒。多主复制能扛 WAN 断开；SYSVOL 不由 Samba 复制（GPO 改动要手动同步） |
| iam-login | 改 JPA，同时支持 PG 和 MySQL；迁到 OCI 集群后用 MySQL.Free | ORM 解决方言；切换前 LAN 照旧跑 PG，可回滚 |
| Gitea | 迁入集群；数据库 SQLite → MySQL.Free；仓库和附件放 JuiceFS | 还有仓库退不了役。见下文注意点 |

### Gitea 注意点

- `ISSUE_INDEXER_TYPE=db`，关闭代码索引（Bleve 不能放 JuiceFS）；队列放 emptyDir，重启丢的是待处理任务，
  Gitea 会重新排。
- **恢复根不能依赖 lab 里的 Bao**（`docs/gitea-oci-migration-plan.md`）：Gitea 的秘密现在在 OCI Vault，
  迁入集群后 ESO 用 OCI Vault provider 读（`ClusterSecretStore/oci-vault`，节点 instance principal，
  controller 走 host network；Workload 认证只支持 OKE），不走 LAN 的 Bao。
- Entra ID 登录源保留：iam-login 也在 OCI 上了，但它仍依赖 dc1/dc2。
- 备份继续 `gitea dump` → Object Storage。dump 包含数据库，时间点与仓库一致；不依赖 MySQL.Free 自己的备份。

### MySQL.Free 的坑

- **每个 tenancy 只有一个。** 它的备份只能恢复成新实例，而新实例在原实例存在时不能是免费的。
  所以 MySQL 自身的备份不是恢复路径，各租户自己导出：Gitea 靠 dump，iam-login 和 SPIRE 定时
  `mysqldump` 到 Object Storage。
- **JuiceFS 元数据丢了，对象存储里的数据块就读不出来。** 开 JuiceFS 自带的元数据自动备份（写回同一个
  bucket），并演练一次从备份恢复元数据。
- 只有 VCN 私网端点。LAN 侧需要访问时走 WireGuard，不开公网。
- **它是整个 OCI 集群的单点**：kine、JuiceFS、Gitea、iam-login、SPIRE 全在上面，它挂了全部停。上面的导出和恢复演练要比平时更认真。

## 不做的事

- **Bao 和 SPIRE 根离开 laptop**：laptop 数周级停机仍会让整个信任链停摆，以后单独设计。
- **应急内网入口**：laptop 起不来时，在别的节点上起 Tailscale 子网路由先恢复内网访问；
  现在 laptop 是唯一的子网路由（memory `tailscale-subnet-router`），以后单独做。
- **Bao 上 OCI**、**SPIRE 联邦**、**SSO 双活**：见上面的理由。

## 实施顺序

1. **k0s + MySQL.Free + Flux + 嵌套 SPIRE**（`infrastructure/oci/terraform` 建两台 A1 和 MySQL；`k0sctl` 配置
   放 `infrastructure/oci/k0s/`；`clusters/oci/` 引导 Flux）。先验证：kine 接 MySQL.Free 的连接上限、OCI CCM 在自建集群上
   创建 NLB 和限源（`loadBalancerSourceRanges`）、JuiceFS 元数据自动备份、apiserver 两个 issuer。
   谁来跑 `k0sctl apply`（手动还是 CI）实施时定。
2. **Gitea 迁入集群**：`gitea dump` → MySQL + JuiceFS，切换 external-dns 记录，验收后删 `homelab-vm`
   和 `platform/spire/oci-arm.yaml`，`dns.tf` 里的 `oci_arm`、`gitea` 记录随之移除。
   （2026-12-19 完成：Gitea、Renovate、外部看守都已迁入，homelab-vm 删除，腾出的份额给 k0s-2。）
3. **dc2**：先在 Incus 上用 1 GB 内存上限演练 `domain join … DC`（加 zram），过了再上 OCI；
   Samba role 加 join 分支。集群的 CoreDNS 把 `ad.ddupan.top` 转给 dc2。
4. **iam-login 改 JPA**（iam-login 自己的仓库）：Spring Authorization Server 有官方 JPA 核心服务 how-to；
   DDL 用数据库无关的 migration（Liquibase changelog，或 Flyway 按 vendor 分目录），不用 `ddl-auto`。
   与 1–3 并行。
5. **iam-login 切到 OCI 集群**：停写 → 导 PG 数据到 MySQL.Free → 切 DNS（含 Blocky 的 split-horizon
   `sso.ddupan.top` 指向）→ LDAPS 改连 dc2（或 dc1/dc2 列表）。会话和 token 作废，重新登录。

## 待核实

- 12 月初的 11 月发票上没有 A1 费用（Usage API 显示 0，发票才是最终结果）。
- JuiceFS CSI、Envoy Gateway、external-dns 的 arm64 镜像。
- Samba DC 在 1 GB 上的实际常驻内存。
- k0s 升级时 JuiceFS 挂载与本地缓存的行为。
- OCI CCM / CSI 对自建 k0s 集群的支持范围（Oracle 主要按 OKE 测试）。
