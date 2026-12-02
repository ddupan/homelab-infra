terraform {
  required_version = ">= 1.10"
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 5.0"
    }
  }
}

# Human-applied only, with `az login` (AZURE_CONFIG_DIR=~/.azure-students). This root
# decides which SPIFFE IDs may act in the subscription, so the identity it creates must
# never be able to change it: never add it to CI, and keep the identity's own resource
# group outside its role scope.
provider "azurerm" {
  subscription_id                 = var.subscription_id
  resource_provider_registrations = "none"
  features {}
}
