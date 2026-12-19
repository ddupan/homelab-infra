# agentplane's control plane on the hermes VM (github.com/ddupan/agent-plane; identity in
# platform/spire/agentplane-identity.yaml). Reads its own secrets only: the Claude Code token, the
# OpenSandbox tenant key and the sandbox cluster token, all under kv/infra/agent-plane. Its database
# credential joins this policy once the Tenant has a UID (clusters/ayatori-prod/agent-plane.yaml).
resource "vault_policy" "agent_plane" {
  name   = "agent-plane"
  policy = <<-EOT
    path "kv/data/infra/agent-plane/*" {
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
