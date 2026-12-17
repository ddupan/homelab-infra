# Secrets for the oci-arm Ansible roles (gitea, outside_watcher), read on the instance itself via
# instance principal. They replace host_vars/oci_arm/vault.yml: that file shared its password with
# every other ansible-vault in the repo, so whoever could deploy oci-arm (e.g. CI) could also decrypt
# Bao's own secrets. Not in Bao on purpose: Gitea and the watcher must be rebuildable with the lab down
# (infrastructure/oci/ansible/README.md), and this vault is already the out-of-lab recovery store.
#
# Terraform owns the secret objects, not their values: it creates them with a placeholder and ignores
# content afterwards, so values never pass through state or CI. Write a value with
#   oci vault secret update-base64 --secret-id <id> --secret-content-content <base64 JSON>
# where the JSON keys are the Ansible variable names (see infrastructure/oci/ansible/README.md).
locals {
  ansible_secrets = {
    "ansible-gitea"           = "Gitea app keys, origin TLS key, SMTP, Entra client secret, signing key"
    "ansible-outside-watcher" = "Telegram bot token of the outside watcher"
  }
}

resource "oci_vault_secret" "ansible" {
  for_each       = local.ansible_secrets
  compartment_id = var.compartment_ocid
  vault_id       = oci_kms_vault.recovery.id
  key_id         = oci_kms_key.recovery.id
  secret_name    = each.key
  description    = "${each.value} — read by oci-arm (roles/oci_secrets)"

  secret_content {
    content_type = "BASE64"
    content      = base64encode("{}")
  }

  lifecycle {
    ignore_changes = [secret_content]
  }
}

# Its own group rather than gitea_backup's: that one is named for and scoped to the backup bucket.
resource "oci_identity_dynamic_group" "oci_arm_secrets" {
  compartment_id = var.compartment_ocid
  name           = "homelab-vm-ansible-secrets"
  description    = "oci-arm (homelab-vm) reading its Ansible secrets"
  matching_rule  = "instance.id = '${oci_core_instance.vm.id}'"
}

resource "oci_identity_policy" "oci_arm_secrets" {
  compartment_id = var.compartment_ocid
  name           = "homelab-vm-ansible-secrets"
  description    = "oci-arm reads only its own Ansible secrets, not the other recovery secrets in the vault"
  statements = [
    "Allow dynamic-group ${oci_identity_dynamic_group.oci_arm_secrets.name} to read secret-bundles in tenancy where any {${join(", ", [for n in keys(local.ansible_secrets) : "target.secret.name = '${n}'"])}}",
  ]
}

output "ansible_secrets_vault_id" {
  value = oci_kms_vault.recovery.id
}

output "ansible_secret_ids" {
  value = { for k, s in oci_vault_secret.ansible : k => s.id }
}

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
