# Policy bodies live in policies/*.hcl so they stay readable and diffable.
#
# OVERLAP WARNING: ../ansible (role openbao_bootstrap) also writes these — hence
# the "# Ansible managed" header still inside each file. Gate those Ansible tasks
# off before applying, or the two will overwrite each other on alternate runs.
resource "vault_policy" "admin" {
  name   = "admin"
  policy = file("${path.module}/policies/admin.hcl")
}

resource "vault_policy" "ai_agent_ssh" {
  name   = "ai-agent-ssh"
  policy = file("${path.module}/policies/ai-agent-ssh.hcl")
}

resource "vault_policy" "local_development" {
  name   = "local-development"
  policy = file("${path.module}/policies/local-development.hcl")
}

resource "vault_policy" "spire_poc" {
  name   = "spire-poc"
  policy = file("${path.module}/policies/spire-poc.hcl")
}

resource "vault_policy" "snapshot" {
  name   = "snapshot"
  policy = file("${path.module}/policies/snapshot.hcl")
}

# Unlike the three above this one is NOT also written by Ansible, so there is no
# overlap to gate off.
resource "vault_policy" "external_secrets" {
  name   = "external-secrets"
  policy = file("${path.module}/policies/external-secrets.hcl")
}

# The sandbox cluster has its own Kubernetes auth backend and a deliberately
# narrower KV view than the homelab ESO instance.
resource "vault_policy" "sandbox_external_secrets" {
  name   = "sandbox-external-secrets"
  policy = file("${path.module}/policies/sandbox-external-secrets.hcl")
}

resource "vault_policy" "ci_techdocs_publisher" {
  name   = "ci-techdocs-publisher"
  policy = file("${path.module}/policies/ci-techdocs-publisher.hcl")
}

resource "vault_policy" "ayatori_dev_controller" {
  name   = "ayatori-dev-controller"
  policy = file("${path.module}/policies/ayatori-dev-controller.hcl")
}

resource "vault_policy" "ayatori_dev_api" {
  name   = "ayatori-dev-api"
  policy = file("${path.module}/policies/ayatori-dev-api.hcl")
}

resource "vault_policy" "ayatori_dev_external_secrets" {
  name   = "ayatori-dev-external-secrets"
  policy = file("${path.module}/policies/ayatori-dev-external-secrets.hcl")
}

resource "vault_policy" "ayatori_prod_controller" {
  name   = "ayatori-prod-controller"
  policy = file("${path.module}/policies/ayatori-prod-controller.hcl")
}

resource "vault_policy" "ayatori_prod_api" {
  name   = "ayatori-prod-api"
  policy = file("${path.module}/policies/ayatori-prod-api.hcl")
}

resource "vault_policy" "ayatori_prod_external_secrets" {
  name   = "ayatori-prod-external-secrets"
  policy = file("${path.module}/policies/ayatori-prod-external-secrets.hcl")
}

resource "vault_policy" "iam_login_database" {
  name   = "iam-login-database"
  policy = file("${path.module}/policies/iam-login-database.hcl")
}

resource "vault_policy" "ci_terraform_registry_publisher" {
  name   = "ci-terraform-registry-publisher"
  policy = file("${path.module}/policies/ci-terraform-registry-publisher.hcl")
}

resource "vault_policy" "ci_chef_supermarket_publisher" {
  name   = "ci-chef-supermarket-publisher"
  policy = file("${path.module}/policies/ci-chef-supermarket-publisher.hcl")
}

resource "vault_policy" "ci_converge" {
  name   = "ci-converge"
  policy = file("${path.module}/policies/ci-converge.hcl")
}

resource "vault_policy" "ci_host_deploy" {
  name   = "ci-host-deploy"
  policy = file("${path.module}/policies/ci-host-deploy.hcl")
}

resource "vault_policy" "ci_upgrade_review" {
  name   = "ci-upgrade-review"
  policy = file("${path.module}/policies/ci-upgrade-review.hcl")
}

resource "vault_policy" "ai_gateway_keys" {
  name   = "ai-gateway-keys"
  policy = file("${path.module}/policies/ai-gateway-keys.hcl")
}

resource "vault_policy" "renovate" {
  name   = "renovate"
  policy = file("${path.module}/policies/renovate.hcl")
}

# OCI k0s 集群的 ESO，与 sandbox 一样只给按路径列出的读权限。
resource "vault_policy" "oci_external_secrets" {
  name   = "oci-external-secrets"
  policy = file("${path.module}/policies/oci-external-secrets.hcl")
}
