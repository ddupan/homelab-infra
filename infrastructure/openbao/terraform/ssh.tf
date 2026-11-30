# The CA KEYPAIR itself is NOT managed here (see mounts.tf) — only this role,
# which is what actually constrains what a signed cert may do.
resource "vault_ssh_secret_backend_role" "ai_agent" {
  backend  = vault_mount.ssh_client_signer.path
  name     = "ai-agent"
  key_type = "ca"

  allow_user_certificates = true
  default_user            = "ansible"
  allowed_users           = "*"

  # Deliberately short: access is scoped by TTL + principals rather than by
  # source IP, so a leaked cert expires in minutes.
  ttl     = 300
  max_ttl = 900

  default_extensions = {
    "permit-pty" = ""
  }
}

# A separate role from ai-agent so CI can never sign for any other principal — ai-agent's
# "*" is acceptable for a human-supervised agent, not for anything a pull request can trigger.
#
# All principals are root-equivalent, so this widens nothing; the cost is that CI logins
# on those hosts are logged under the non-root name.
resource "vault_ssh_secret_backend_role" "ci_converge" {
  backend  = vault_mount.ssh_client_signer.path
  name     = "ci-converge"
  key_type = "ca"

  allow_user_certificates = true
  default_user            = "root"
  allowed_users           = "root,panxiao81,ansible"

  # sshd checks validity only at authentication, so this bounds how long a run may
  # take to *start* its connections, not how long a converge may last.
  ttl     = 1800
  max_ttl = 1800

  default_extensions = {
    "permit-pty" = ""
  }
}

# Certs are principal-scoped, not host-scoped, so keep this list to what the
# .github/host-deploy.yml allowlist actually needs.
resource "vault_ssh_secret_backend_role" "ci_host_deploy" {
  backend  = vault_mount.ssh_client_signer.path
  name     = "ci-host-deploy"
  key_type = "ca"

  allow_user_certificates = true
  default_user            = "ubuntu"
  allowed_users           = "ubuntu,panxiao81,ansible"

  # Bounds when connections may start, not how long a run lasts (as ci-converge).
  ttl     = 1800
  max_ttl = 1800

  default_extensions = {
    "permit-pty" = ""
  }
}

# Separate from ai-agent/ci-converge so human sessions get a workday TTL plus
# agent/port forwarding (needed for VS Code Remote-SSH and remote Git signing)
# without widening machine/CI roles.
resource "vault_ssh_secret_backend_role" "human_dev" {
  backend  = vault_mount.ssh_client_signer.path
  name     = "human-dev"
  key_type = "ca"

  allow_user_certificates = true
  default_user            = "panxiao81"
  allowed_users           = "root,panxiao81,ansible,ubuntu"

  # 12h default for a workday; up to 7d when traveling away from LAN.
  ttl     = 43200
  max_ttl = 604800

  allowed_extensions = "permit-pty,permit-agent-forwarding,permit-port-forwarding,permit-user-rc"
  default_extensions = {
    "permit-pty"              = ""
    "permit-agent-forwarding" = ""
    "permit-port-forwarding"  = ""
    "permit-user-rc"          = ""
  }
}
