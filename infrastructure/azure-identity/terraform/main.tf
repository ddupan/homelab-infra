# Terraform for infrastructure/azure without az login: a JWT-SVID (aud `azure`) is
# exchanged for an Entra token via a federated credential on a user-assigned managed
# identity. Managed identity rather than an app registration: azurerm only, no Graph
# permissions for anyone. Like GCP/OCI, the issuer is the public SPIRE discovery
# endpoint; Entra fetches its JWKS from the internet.

resource "azurerm_resource_group" "identity" {
  name     = "homelab-identity"
  location = var.location
}

resource "azurerm_user_assigned_identity" "terraform" {
  name                = "terraform"
  location            = azurerm_resource_group.identity.location
  resource_group_name = azurerm_resource_group.identity.name
}

resource "azurerm_federated_identity_credential" "spire" {
  for_each                  = var.subjects
  name                      = each.key
  user_assigned_identity_id = azurerm_user_assigned_identity.terraform.id
  issuer                    = "https://spire-oidc.ddupan.top"
  subject                   = each.value
  # Our own audience, like `gcp` and `oci`: a JWT-SVID minted for another service is
  # useless here.
  audience = ["azure"]
}

data "azurerm_resource_group" "workload" {
  name = var.workload_resource_group
}

# Resource-group scope, not subscription: the identity cannot touch homelab-identity,
# so it cannot add subjects to itself. Contributor cannot assign roles either.
resource "azurerm_role_assignment" "terraform" {
  scope                = data.azurerm_resource_group.workload.id
  role_definition_name = "Contributor"
  principal_id         = azurerm_user_assigned_identity.terraform.principal_id
}
