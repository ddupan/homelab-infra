# OCI k0s 集群

设计见 `docs/oci-migration-design.md`。节点、NSG、MySQL.Free 由 `../terraform`（CI）管；集群本身由
`k0sctl.yaml` 声明，**在 laptop 上用 `run.py` 执行**（目前不在 CI 里）：

```bash
infrastructure/oci/k0s/run.py apply --dry-run   # 先看
infrastructure/oci/k0s/run.py apply
```

`run.py` 用 SPIRE 登 Bao，临时取凭据：kine 的 MySQL 密码（`kv/infra/oci-k0s`，缺失或不满足 MySQL
密码策略时生成）、MySQL 管理员密码（`kv/infra/terraform/oci`）、15 分钟的 `ai-agent` SSH 证书
（写在 `/run/user/<uid>` 的临时 ssh 配置里，给 k0sctl 的 `openSSH`）。apply 成功后 admin kubeconfig
写入 `kv/infra/oci-k0s` 的 `kubeconfig`。`known_hosts` 是节点主机密钥（首次连接 accept-new 写入，提交）。

## 现状

- `k0s-1`（10.0.0.11）、`k0s-2`（10.0.0.12），Ubuntu 26.04，都是 controller+worker；kine → MySQL.Free
  （10.0.0.136，库 `kine`，用户 `kine`，每个 controller 连接池上限 20；MySQL `max_connections` 是 200），CNI kube-router。
- 集群内部经 NLLB（每个节点本机的 Envoy）连两个 controller；集群外只用 `https://10.0.0.11:6443`
  （经 VyOS → WireGuard → AMD），k0s-1 挂了时 kubeconfig 手动改到 10.0.0.12。Pod 出站到 LAN 被
  kube-router MASQUERADE 成节点地址，已验证能访问 Bao。

## 坑

- **Oracle 镜像的 iptables** 在 INPUT/FORWARD 末尾 `REJECT --reject-with icmp-host-prohibited`，只放 22：
  apiserver 从 LAN 表现为 `no route to host`。cloud-init 已删掉这两条（`../terraform/templates/k0s-cloud-init.yaml`）；
  169.254 元数据的 REJECT 是 Oracle 有意保留的，不动。
- **MySQL.Free 开着 validate_password**：用户密码要有大小写、数字和特殊字符，否则 `1819`。
  特殊字符只用 `_`（DSN 不用转义，envsubst 不会当变量）。
- **quota 满时替换节点**：先删后建，新启动盘创建会因旧盘尚未回收报 `400-QuotaExceeded bootVolumeQuota`，
  等旧盘从列表消失后重跑失败的 job。
- **换镜像（`source_id`）是原地更新**：OCI 先建新启动盘再删旧盘，quota 满时直接 `bootVolumeQuota` 失败。
  做法：`oci compute instance terminate --preserve-boot-volume false`，等启动盘回收，重跑 apply（refresh 发现实例
  没了就新建）；新节点是新的 k0s CA，先 `DROP DATABASE kine` 再 `run.py apply`。2026-11-30 换 26.04 时这样做的。
- **Pod 不能访问元数据服务（169.254.0.0/16:80）**：节点有 instance principal（CCM 用），Oracle 的
  InstanceServices 链只管 OUTPUT，Pod 走 FORWARD 不受限。cloud-init 在 raw 表 PREROUTING 挡掉 Pod 网段，
  DNS（:53）不挡。k0s-1 早于这条规则创建，是手动补的（同样写进了 `/etc/iptables/rules.v4`）。
  有意的例外：ESO controller 跑 host network，用 instance principal 读 OCI Vault（`platform/oci-external-secrets`）。
- **providerID 由 kubelet 注册时带上，不靠 CCM**：OCI CCM 遍历所有节点取 IP family / compartment，
  任何一个节点 providerID 为空它就报错，连带正在初始化的节点也起不来。k0sctl 的 `apply.before` hook 从 IMDS
  取实例 OCID 写 `/etc/k0s/kubelet.d/10-oci-provider-id.conf`。kubelet 不会改已注册节点的 providerID：
  k0s-1 是开 cloud provider 前注册的，手动 `kubectl patch node` 补的（空值只能设一次）。
- busybox 的 `wget` 连 Bao 的 TLS 会失败，测网络用 `curlimages/curl`。
