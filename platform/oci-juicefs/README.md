# OCI 集群的 JuiceFS

默认 StorageClass `juicefs`：每个 PVC 是 JuiceFS 文件系统 `k0s` 的一个子目录（`<namespace>-<pvc>`）。元数据在
MySQL.Free 的 `juicefs` 库，数据块在 Object Storage 的 `k0s-juicefs` bucket，客户端 RSA 加密。凭据都在 OCI Vault
（`infrastructure/oci/terraform/juicefs.tf`、`mysql.tf`），ESO 经 `ClusterSecretStore/oci-vault` 合成 `juicefs/juicefs-k0s`。

- **不放这里**：Raft、PostgreSQL、SQLite、LevelDB、Bleve（`docs/oci-migration-design.md`）。
- **元数据丢了，数据块就读不出来。** JuiceFS 客户端每小时把元数据备份到同一 bucket 的 `meta/`（默认开启，文件数超过
  100 万时自动跳过）。加密私钥丢了同样读不出，它在 OCI Vault 的 `k0s-juicefs` 和 Terraform state 里，`prevent_destroy`。
- **首次 format** 由 CSI 在第一个 PVC 创建时做（凭据里带 `storage`/`bucket`）。
- `kubeletDir` 必须是 `/var/lib/k0s/kubelet`；dashboard 不装（它能经 HTTP 读卷的 Secret）。
