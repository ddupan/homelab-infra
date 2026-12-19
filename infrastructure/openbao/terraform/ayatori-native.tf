# Ayatori native control plane in Dev (Ayatori ADR-0029 PoC, ddupan/ayatori#111). A root timer on ayatori-dev
# (homelab_ayatori, native recipe) logs in with the node's SPIFFE ID, signs the API's serving certificate
# from a CSR (the key stays on the node) and reads the PowerDNS API key into tmpfs. Root already owns the
# node and both files, so its unix:uid:0 identity grants nothing new (platform/spire/ayatori-native.yaml).

resource "vault_pki_secret_backend_role" "ayatori_native_dev" {
  backend = vault_mount.pki.path
  name    = "ayatori-native-dev-server"

  allowed_domains             = ["ayatori-native-dev.lab.ddupan.top"]
  allow_bare_domains          = true
  allow_subdomains            = false
  allow_glob_domains          = false
  allow_any_name              = false
  allow_localhost             = false
  allow_wildcard_certificates = false
  allow_ip_sans               = false
  server_flag                 = true
  client_flag                 = false
  key_type                    = "ec"
  key_bits                    = 256
  # 60d, renewed with 30 days left.
  ttl                 = 5184000
  max_ttl             = 5184000
  use_csr_common_name = true
  use_csr_sans        = true
}

resource "vault_policy" "ayatori_native_dev" {
  name   = "ayatori-native-dev"
  policy = <<-EOT
    path "${vault_mount.pki.path}/sign/${vault_pki_secret_backend_role.ayatori_native_dev.name}" {
      capabilities = ["update"]
    }
    # The one pdns key, read in place like the Kubernetes control plane's ESO (policies/ayatori-dev-external-secrets.hcl).
    path "kv/data/k8s/powerdns" {
      capabilities = ["read"]
    }
    path "auth/token/revoke-self" {
      capabilities = ["update"]
    }
  EOT
}

resource "vault_jwt_auth_backend_role" "ayatori_native_dev" {
  backend   = vault_jwt_auth_backend.spire.path
  role_name = "ayatori-native-dev"
  role_type = "jwt"

  user_claim      = "sub"
  bound_audiences = ["openbao"]
  bound_claims = {
    sub = "spiffe://ddupan.top/node/ayatori-dev/ayatori-native-credentials"
  }

  token_policies          = [vault_policy.ayatori_native_dev.name]
  token_no_default_policy = true
  token_ttl               = 600
  token_max_ttl           = 600
}
