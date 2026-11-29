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
