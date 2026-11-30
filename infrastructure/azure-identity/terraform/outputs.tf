# Not secret: tf.py hard-codes it (like the GCP service account email).
output "client_id" {
  value = azurerm_user_assigned_identity.terraform.client_id
}

output "tenant_id" {
  value = azurerm_user_assigned_identity.terraform.tenant_id
}
