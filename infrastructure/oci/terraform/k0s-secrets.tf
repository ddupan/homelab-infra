# 迁入 k0s 的服务由 ESO（ClusterSecretStore/oci-vault，节点 instance principal）读同一批秘密。只授已迁入的；
# homelab-vm 删除前两边共用。read vaults 只为 ESO 校验 store（GetVault），不含秘密内容。
locals {
  k0s_secrets = ["ansible-gitea"]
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
