variable "subscription_id" {
  description = "Azure for Students subscription."
  type        = string
  default     = "a94752b6-28cb-431b-9e9a-9b89c362e7d0"
}

# The policy "Allowed resource deployment regions" allows only australiaeast, westus2,
# indiasouthcentral, malaysiawest and indonesiacentral. australiaeast is the only one
# that offers both free sizes (B2pts_v2 and B2ats_v2) to this subscription;
# malaysiawest/indonesiacentral lack B2pts_v2.
variable "location" {
  type    = string
  default = "australiaeast"
}

variable "ssh_public_key" {
  description = "Admin login key, same as OCI. Comes from kv/infra/terraform/azure via tf.py."
  type        = string
}

# Bao SSH CA issuers the VMs trust. One of the lists kept in step during a CA rotation
# (infrastructure/openbao/README.md "Rotating the SSH CA"). First boot only: after that
# Cinc's homelab_base owns /etc/ssh/openbao_user_ca.pub.
variable "ssh_ca_issuers" {
  type = list(string)
  default = [
    "2a23763d-fa0a-7d7f-d74e-f98d6d932066", # ssh-rsa, the original CA — remove after the rotation
    "ed25519-2026",
  ]
}
