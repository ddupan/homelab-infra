# OCI 集群的 MySQL 租户

MySQL.Free（`infrastructure/oci/terraform/mysql.tf`）上给集群里的服务建库和用户。密码由 Terraform 生成并写进
OCI Vault（`k0s-mysql-<租户>`），这里的 CronJob 每 15 分钟用 `k0s-mysql-admin` 把库、用户、密码、连接上限对齐一次。

- **为什么在集群里做**：CI 连不到 MySQL 的 VCN 私网端点；值也不经 Bao，迁入的服务要能在 lab 停机时重建。
- **kine 不在这里**：集群起来之前就要它，由 `infrastructure/oci/k0s/run.py` 建，密码在 Bao。
- **加租户**：`mysql.tf` 的 `k0s_mysql_tenants`、`external-secret.yaml` 一条、`tenants` 一行（带连接上限）。
- **立刻对齐**（不等下一轮）：`kubectl -n mysql-tenants create job --from=cronjob/ensure-tenants ensure-tenants-now`。
- **MySQL 自己的备份不是恢复路径**（免费实例存在时只能恢复成付费实例），各租户自己导出，见
  `docs/oci-migration-design.md`「MySQL.Free 的坑」。
