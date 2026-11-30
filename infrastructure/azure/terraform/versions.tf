terraform {
  required_version = ">= 1.10"
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
    powerdns = {
      source  = "mmianl/powerdns"
      version = "~> 2.5"
    }
    http = {
      source  = "hashicorp/http"
      version = "~> 3.5"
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

# The VMs register their own lab names (a record lives with whatever creates the
# thing). API key: PDNS_API_KEY from tf.py. LAN address: only reachable from the LAN
# or the tailnet, which is where this root runs.
provider "powerdns" {
  server_url = "http://192.168.10.127:8053"
}
