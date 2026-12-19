# The client API is the only way iam-login clients are managed; the /console UI is for looking and
# for emergencies, and changes made there show up as drift here.

# Gitea sends neither PKCE nor a nonce.
# Adopted as registered by hand on 2026-10-04: its secret cannot be read back, so `secret` stays null in
# state and kv/k8s/gitea-sso keeps the hand-stored value. Setting secret_rotation would issue a new one,
# invalidate the old immediately, and need it written to kv/k8s/gitea-sso plus a Gitea restart.
import {
  to = homelab_oidc_client.gitea
  id = "gitea"
}

resource "homelab_oidc_client" "gitea" {
  id            = "gitea"
  name          = "Gitea"
  redirect_uris = ["https://git.ddupan.top/user/oauth2/sso/callback"]
  scopes        = ["openid", "profile", "email", "groups"]
  pkce_required = false
}

resource "homelab_oidc_client" "grafana" {
  id            = "grafana"
  name          = "Grafana"
  redirect_uris = ["https://grafana.lab.ddupan.top/login/generic_oauth"]
  scopes        = ["openid", "profile", "email", "groups"]
}

resource "vault_kv_secret_v2" "grafana" {
  mount = "kv"
  name  = "k8s/grafana-sso"
  data_json = jsonencode({
    client_id     = homelab_oidc_client.grafana.id
    client_secret = homelab_oidc_client.grafana.secret
  })
}

# Backstage sends no PKCE (plugin-auth-backend-module-oidc-provider), so PKCE is off as for Gitea; it
# authenticates with client_secret_basic and resolves users by preferred_username.
resource "homelab_oidc_client" "backstage" {
  id            = "backstage"
  name          = "Backstage"
  redirect_uris = ["https://backstage.lab.ddupan.top/api/auth/oidc/handler/frame"]
  # The frontend asks for groups too (packages/app/src/App.tsx).
  scopes        = ["openid", "profile", "email", "groups"]
  pkce_required = false
}

resource "vault_kv_secret_v2" "backstage" {
  mount = "kv"
  name  = "k8s/backstage-sso"
  data_json = jsonencode({
    client_id     = homelab_oidc_client.backstage.id
    client_secret = homelab_oidc_client.backstage.secret
  })
}

# Kept whole in this root because OpenBao's client secret is created here: the mount's config can take it
# from state, with no copy through the Ansible vault.
# OpenBao sends PKCE for the code flow and checks the ID token's aud against bound_audiences (= client id).
# AI gateway key UI: it sends PKCE, so PKCE stays required.
resource "homelab_oidc_client" "ai_gateway_keys" {
  id            = "ai-gateway-keys"
  name          = "AI 网关 Key"
  redirect_uris = ["https://ai-keys.lab.ddupan.top/callback"]
  scopes        = ["openid", "profile", "groups"]
}

resource "vault_kv_secret_v2" "ai_gateway_keys" {
  mount = "kv"
  name  = "k8s/ai-gateway-keys-sso"
  data_json = jsonencode({
    client_id     = homelab_oidc_client.ai_gateway_keys.id
    client_secret = homelab_oidc_client.ai_gateway_keys.secret
  })
}

resource "homelab_oidc_client" "openbao" {
  id   = "openbao"
  name = "OpenBao"
  redirect_uris = [
    # The web UI builds the callback from the address it is opened at; bao answers to both names (one cert).
    "https://bao.lab.ddupan.top:8200/ui/vault/auth/oidc-sso/oidc/callback",
    "https://bao.ad.ddupan.top:8200/ui/vault/auth/oidc-sso/oidc/callback",
    "http://localhost:8250/oidc/callback",
  ]
  scopes = ["openid", "profile", "email", "groups"]
}

resource "vault_jwt_auth_backend" "sso" {
  type               = "oidc"
  path               = "oidc-sso"
  description        = "Human login through iam-login (sso.ddupan.top)"
  oidc_discovery_url = "https://sso.ddupan.top"
  oidc_client_id     = homelab_oidc_client.openbao.id
  oidc_client_secret = homelab_oidc_client.openbao.secret
  # A literal, not a reference: the role needs the mount to exist first.
  default_role = "admin"

  # Listed on the UI's sign-in page, so nobody has to type the mount path.
  tune {
    listing_visibility = "unauth"
  }

  # The vault provider reads tune back empty for this resource, so every plan would set it again although
  # it is applied (sys/internal/ui/mounts lists oidc-sso unauthenticated). To change tune, drop this line for
  # that apply.
  lifecycle {
    ignore_changes = [tune]
  }
}

resource "vault_jwt_auth_backend_role" "sso_admin" {
  backend   = vault_jwt_auth_backend.sso.path
  role_name = "admin"
  role_type = "oidc"

  user_claim      = "preferred_username"
  bound_audiences = [homelab_oidc_client.openbao.id]
  bound_claims = {
    groups = "platform-admins"
  }
  groups_claim = "groups"
  oidc_scopes  = ["profile", "email", "groups"]

  allowed_redirect_uris = homelab_oidc_client.openbao.redirect_uris

  token_policies = ["admin"]
  token_ttl      = 3600
  token_max_ttl  = 0
}

# Incus: the web UI's code flow and the CLI's device grant (incus remote add --auth-type=oidc), both without
# a secret. Incus checks the access token's aud against oidc.audience, and authorizes from its groups claim
# (authorization scriptlet, infrastructure/incus/ansible/group_vars/incus_hosts.yml): who may do what is
# Incus's decision, not this client's.
resource "homelab_oidc_client" "incus" {
  id                   = "incus"
  name                 = "Incus"
  redirect_uris        = ["https://incus.lab.ddupan.top/oidc/callback", "https://incus.ad.ddupan.top/oidc/callback"]
  scopes               = ["openid", "offline_access", "groups"]
  public_client        = true
  device_authorization = true
  audiences            = ["https://incus.lab.ddupan.top", "https://incus.ad.ddupan.top"]
}

# The Ayatori API (Ayatori ADR-0016) for people, through kubectl with kubelogin (`kubectl oidc-login`): the
# browser code flow on its default local ports, or the device grant on hosts without a browser. Public, PKCE.
# One client per environment: the apiserver's structured authentication (homelab_ayatori, policy oidc.audiences)
# accepts only its own environment's client as aud, so a Dev token is refused by Prod. Who may do what is the
# API's RBAC (groups prefixed "oidc:"), not this client's.
resource "homelab_oidc_client" "ayatori" {
  for_each = toset(["dev", "prod"])

  id                   = "ayatori-${each.key}"
  name                 = "Ayatori (${each.key})"
  redirect_uris        = ["http://localhost:8000", "http://localhost:18000"]
  scopes               = ["openid", "profile", "groups", "offline_access"]
  public_client        = true
  device_authorization = true
}

# The Ayatori native control plane (Ayatori ADR-0029) in Dev, evaluated beside the Kubernetes one (ddupan/ayatori#111).
# Its own audience: a token for the Kubernetes API is refused there, and the other way round. The ayatori CLI and
# Terraform read issuer and client ID from the API's discovery document.
resource "homelab_oidc_client" "ayatori_native_dev" {
  id                   = "ayatori-native-dev"
  name                 = "Ayatori native (dev)"
  redirect_uris        = ["http://localhost:8000", "http://localhost:18000"]
  scopes               = ["openid", "profile", "groups", "offline_access"]
  public_client        = true
  device_authorization = true
}

# artifact-keeper sends PKCE by default.
resource "homelab_oidc_client" "artifact_keeper" {
  id            = "artifact-keeper"
  name          = "Artifact Keeper"
  redirect_uris = ["https://artifacts.lab.ddupan.top/api/v1/auth/sso/oidc/callback"]
  scopes        = ["openid", "profile", "email", "groups"]
  # Its code exchange sends client_id and secret only in the form (sso.rs), never Basic; with Basic alone
  # registered, iam-login refused the exchange and artifact-keeper reported a missing id_token as a 500.
  token_endpoint_auth_method = "client_secret_post"
}

# zot sends PKCE only when it has no client secret, so with a secret it sends none; it authenticates with
# client_secret_basic.
resource "homelab_oidc_client" "zot" {
  id            = "zot"
  name          = "zot"
  redirect_uris = ["https://zot.lab.ddupan.top/zot/auth/callback/oidc"]
  scopes        = ["openid", "profile", "email", "groups"]
  pkce_required = false
}

resource "vault_kv_secret_v2" "zot" {
  mount = "kv"
  name  = "k8s/zot-sso"
  data_json = jsonencode({
    client_id     = homelab_oidc_client.zot.id
    client_secret = homelab_oidc_client.zot.secret
  })
}

# Envoy's oauth2 filter (SeaweedFS admin UI gateway login) sends PKCE. With the endpoints spelled out in the
# policy (no discovery), Envoy Gateway sends the client secret as HTTP Basic. Stated explicitly: the attribute
# is computed, so dropping it would keep the old value in state.
resource "homelab_oidc_client" "seaweedfs_admin" {
  id                         = "seaweedfs-admin"
  name                       = "SeaweedFS 管理"
  redirect_uris              = ["https://seaweedfs-admin.lab.ddupan.top/oauth2/callback"]
  scopes                     = ["openid", "profile", "groups"]
  token_endpoint_auth_method = "client_secret_basic"
}

resource "vault_kv_secret_v2" "seaweedfs_admin" {
  mount = "kv"
  name  = "k8s/seaweedfs-admin-sso"
  data_json = jsonencode({
    client_id     = homelab_oidc_client.seaweedfs_admin.id
    client_secret = homelab_oidc_client.seaweedfs_admin.secret
  })
}

resource "vault_kv_secret_v2" "artifact_keeper" {
  mount = "kv"
  name  = "k8s/artifact-keeper-sso"
  data_json = jsonencode({
    client_id     = homelab_oidc_client.artifact_keeper.id
    client_secret = homelab_oidc_client.artifact_keeper.secret
  })
}

resource "homelab_machine_client" "dev_panxiao81" {
  id        = "dev-panxiao81"
  name      = "本机开发身份"
  spiffe_id = "spiffe://ddupan.top/dev/panxiao81"
  # rss.lab: the Miniflux API at the gateway (apps/miniflux), for scripts and agents run on the laptop.
  audiences = ["artifact-keeper", "https://rss.lab.ddupan.top"]
}

# agentplane's sandboxed Claude Code runs (github.com/ddupan/agent-plane), each with its own SVID issued by
# agentplane per run (platform/sandbox-agentplane); the MCPRoute lets this client's sub through.
resource "homelab_machine_client" "agentplane_sre" {
  id        = "agentplane-sre"
  name      = "agentplane SRE runs"
  spiffe_id = "spiffe://ddupan.top/agent/hermes/run/*"
  audiences = ["https://ai.lab.ddupan.top/mcp"]
}

# The MCP gateway (apps/ai-gateway/mcp.yaml) for MCP clients such as Claude Code. iam-login has no dynamic
# client registration, so clients are pre-registered: `claude mcp add ... --client-id mcp --callback-port 33418`.
# Public + PKCE, like the other CLI clients. The extra audience is the MCP resource URL, which the MCPRoute
# checks (MCP spec token audience binding); who may call which tool is the MCPRoute's groups rule.
resource "homelab_oidc_client" "mcp" {
  id            = "mcp"
  name          = "MCP gateway"
  redirect_uris = ["http://localhost:33418/callback"]
  scopes        = ["openid", "profile", "groups", "offline_access"]
  public_client = true
  audiences     = ["https://ai.lab.ddupan.top/mcp"]
}

# Miniflux web sign-in (PKCE, client_secret_basic via Go's oauth2 auto-detect). It takes the user from
# preferred_username and makes platform-admins its admins (OAUTH2_GROUP_CLAIM / OAUTH2_ADMIN_GROUP).
# It always asks for openid profile email (internal/oauth2/oidc.go) and adds groups only through
# OAUTH2_ADDITIONAL_SCOPES; a scope missing here fails the whole sign-in with invalid_scope.
# Its API is not this client's: Miniflux accepts only its own API keys, so the gateway checks an iam-login
# token for audience https://rss.lab.ddupan.top and injects the key; callers never hold it.
resource "homelab_oidc_client" "miniflux" {
  id            = "miniflux"
  name          = "Miniflux"
  redirect_uris = ["https://rss.lab.ddupan.top/oauth2/oidc/callback"]
  scopes        = ["openid", "profile", "email", "groups"]
}

resource "vault_kv_secret_v2" "miniflux" {
  mount = "kv"
  name  = "k8s/miniflux-sso"
  data_json = jsonencode({
    client_id     = homelab_oidc_client.miniflux.id
    client_secret = homelab_oidc_client.miniflux.secret
  })
}

# Hermes 的 self-hosted provider 只走 PKCE、不持 secret，故为 public client；回环两条留给经 SSH 隧道访问的形态。
resource "homelab_oidc_client" "hermes_dashboard" {
  id   = "hermes-dashboard"
  name = "Hermes Dashboard"
  redirect_uris = [
    "https://hermes.lab.ddupan.top/auth/callback",
    "http://127.0.0.1:9119/auth/callback",
    "http://localhost:9119/auth/callback",
  ]
  scopes        = ["openid", "profile", "email", "groups"]
  public_client = true
}
