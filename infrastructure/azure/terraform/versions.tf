terraform {
  required_version = ">= 1.10"
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.7"
    }
  }
}

# Azure CLI auth. Not in CI's TF_ROOTS: like ddupan-entra, CI has no Azure identity.
# This subscription belongs to a separate account, so its login lives in its own
# AZURE_CONFIG_DIR (~/.azure-students) and does not replace the ddupan.top login.
provider "azurerm" {
  subscription_id = var.subscription_id
  # The default ("core") tries to register ~20 resource providers and fails on this
  # subscription. Register only what this root uses, once, by hand:
  #   az provider register -n Microsoft.Compute / Microsoft.Network / Microsoft.Storage
  resource_provider_registrations = "none"
  features {}
}
