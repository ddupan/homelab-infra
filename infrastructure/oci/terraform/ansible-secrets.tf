# Secrets of the services in the k0s cluster that must not live in Bao: Gitea and the outside watcher have
# to be rebuildable with the lab down (docs/oci-migration-design.md), and this vault is already the
# out-of-lab recovery store. ESO reads them by name (k0s-secrets.tf). The ansible- prefix is from their
# first consumer, the homelab-vm Ansible roles; renaming would mean recreating the secrets.
#
# Terraform owns the secret objects, not their values: it creates them with a placeholder and ignores
# content afterwards, so values never pass through state or CI. Write a value with
#   oci vault secret update-base64 --secret-id <id> --secret-content-content <base64 JSON>
# where the JSON keys are the old Ansible variable names (see infrastructure/oci/README.md).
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
  description    = "${each.value} — read by the k0s cluster (ESO)"

  secret_content {
    content_type = "BASE64"
    content      = base64encode("{}")
  }

  lifecycle {
    ignore_changes = [secret_content]
  }
}

output "ansible_secrets_vault_id" {
  value = oci_kms_vault.recovery.id
}

output "ansible_secret_ids" {
  value = { for k, s in oci_vault_secret.ansible : k => s.id }
}
