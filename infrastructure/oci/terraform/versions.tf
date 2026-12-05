terraform {
  required_version = ">= 1.15.8, < 2.0.0"
  required_providers {
    oci = {
      source  = "oracle/oci"
      version = "9.15.0"
    }
    cloudflare = {
      source  = "cloudflare/cloudflare"
      version = "5.30.0"
    }
  }
  backend "oci" {
    bucket              = "oci-k8s-free-tier-tfstate"
    namespace           = "axckv9ylwqxr"
    key                 = "terraform.tfstate"
    region              = "ap-osaka-1"
    auth                = "APIKey"
    config_file_profile = "DEFAULT"
  }
}
