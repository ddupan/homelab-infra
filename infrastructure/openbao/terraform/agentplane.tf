# agentplane's control plane on the hermes VM (github.com/ddupan/agent-plane; identity in
# platform/spire/agentplane-identity.yaml). Reads its own secrets (Claude Code token, sandbox cluster
# token, under kv/infra/agent-plane) and the OpenSandbox tenant `hermes` key, whose one home stays
# kv/k8s/opensandbox-hermes. Its database credential's path is fixed by the Tenant's Database UID
# (clusters/ayatori-prod/agent-plane.yaml; `kubectl --context ayatori-prod -n agent-plane get
# postgresqltenant agent-plane -o jsonpath='{.status.credentialRef}'`).
resource "vault_policy" "agent_plane" {
  name   = "agent-plane"
  policy = <<-EOT
    path "kv/data/infra/agent-plane/*" {
      capabilities = ["read"]
    }
    path "kv/data/k8s/opensandbox-hermes" {
      capabilities = ["read"]
    }
    path "kv/data/ayatori/prod/applications/55ecde49-6f5b-4c58-ba88-ffe6a26641ed" {
      capabilities = ["read"]
    }
  EOT
}

resource "vault_jwt_auth_backend_role" "agent_plane" {
  backend   = vault_jwt_auth_backend.spire.path
  role_name = "agent-plane"
  role_type = "jwt"

  user_claim        = "sub"
  bound_audiences   = ["openbao"]
  bound_claims_type = "string"
  bound_claims = {
    sub = "spiffe://ddupan.top/agent/hermes/control-plane"
  }

  token_policies          = [vault_policy.agent_plane.name]
  token_no_default_policy = true
  token_ttl               = 300
  token_max_ttl           = 900
}
