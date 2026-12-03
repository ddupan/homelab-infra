# OCI External Secrets Operator

OCI k0s 集群的 ESO，结构照 `platform/sandbox-external-secrets`（operator 与配置分两个 Flux Kustomization，
先装 CRD 再建 `ClusterSecretStore`）。

`ClusterSecretStore/openbao` 经 Tailscale/WireGuard 读 LAN 的 Bao（`docs/oci-migration-design.md`：OCI 上不部署 Bao，
laptop 停机时已同步的 Secret 留在集群里）。认证用 `auth/kubernetes-oci`，mount、role、CA 在
`infrastructure/openbao/terraform`（`auth.tf`、`certs/oci-kubernetes-ca.crt`）；不存 reviewer JWT，
`external-secrets` SA 只多绑 `system:auth-delegator`。

能读哪些路径由 Bao policy 按路径逐条授权，第一个消费者进来时一起加，不开 `kv/k8s/*` 通配。

不 Ready 时先查 `auth/kubernetes-oci`（Bao 到 `10.0.0.11:6443` 的路由、CA 是否随集群重建更新），
不要临时放静态 Bao token。
