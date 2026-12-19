# ESO（ClusterSecretStore/oci-vault，节点 instance principal）能读的秘密，按名字逐个授权。ansible-* 在
# homelab-vm 删除前两边共用。read vaults 只为 ESO 校验 store（GetVault），不含秘密内容。
locals {
  k0s_secrets = concat(
    ["ansible-gitea", "ansible-outside-watcher"],
    [oci_vault_secret.k0s_juicefs.secret_name, oci_vault_secret.k0s_mysql_admin.secret_name, oci_vault_secret.k0s_gitea_backup.secret_name],
    [for s in oci_vault_secret.k0s_mysql : s.secret_name],
  )
}

resource "oci_identity_policy" "k0s_secrets" {
  compartment_id = var.compartment_ocid
  name           = "k0s-secrets"
  description    = "k0s nodes (ESO) read the secrets of services moved into the cluster"
  statements = [
    "Allow dynamic-group ${oci_identity_dynamic_group.k0s_nodes.name} to read vaults in tenancy where target.vault.id = '${oci_kms_vault.recovery.id}'",
    "Allow dynamic-group ${oci_identity_dynamic_group.k0s_nodes.name} to read secret-bundles in tenancy where all {target.vault.id = '${oci_kms_vault.recovery.id}', any {${join(", ", [for n in local.k0s_secrets : "target.secret.name = '${n}'"])}}}",
  ]
}
