# The monitoring cloud-cost CronJob (platform/observability/metrics/exporters/cloud-cost.yaml)
# reads usage details with its own JWT-SVID. A separate identity, not `terraform`: it only
# needs to read costs, and it must not inherit Contributor.
resource "azurerm_user_assigned_identity" "cost_reader" {
  name                = "cost-reader"
  location            = azurerm_resource_group.identity.location
  resource_group_name = azurerm_resource_group.identity.name
}

resource "azurerm_federated_identity_credential" "cost_reader" {
  name                      = "monitoring-cloud-cost"
  user_assigned_identity_id = azurerm_user_assigned_identity.cost_reader.id
  issuer                    = "https://spire-oidc.ddupan.top"
  subject                   = "spiffe://ddupan.top/ns/monitoring/sa/cloud-cost"
  audience                  = ["azure"]
}

# Usage details exist only at subscription scope (or billing scopes, which take billing
# roles rather than RBAC); Cost Management Reader there is read-only.
resource "azurerm_role_assignment" "cost_reader" {
  scope                = "/subscriptions/${var.subscription_id}"
  role_definition_name = "Cost Management Reader"
  principal_id         = azurerm_user_assigned_identity.cost_reader.principal_id
}
