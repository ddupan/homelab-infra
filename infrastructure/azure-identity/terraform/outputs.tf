# Not secret: tf.py hard-codes it (like the GCP service account email).
output "client_id" {
  value = azurerm_user_assigned_identity.terraform.client_id
}

output "tenant_id" {
  value = azurerm_user_assigned_identity.terraform.tenant_id
}

# Hard-coded in the cloud-cost collector.
output "cost_reader_client_id" {
  value = azurerm_user_assigned_identity.cost_reader.client_id
}
