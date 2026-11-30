terraform {
  required_version = ">= 1.11.0"

  required_providers {
    homelab = {
      source  = "terraform.lab.ddupan.top/ddupan/homelab"
      version = "~> 0.4"
    }
    vault = {
      source  = "hashicorp/vault"
      version = "~> 5.0"
    }
  }
}

# No credentials: every call carries a JWT-SVID (audience iam-login) of whoever runs Terraform.
provider "homelab" {
  iam_login              = { endpoint = "https://sso.ddupan.top" }
  spiffe_endpoint_socket = "unix:///run/spire/agent-sockets/spire-agent.sock"
}

# Token from the environment. By hostname: the cert has no IP SAN.
provider "vault" {
  address = "https://bao.lab.ddupan.top:8200"
}
