variable "subscription_id" {
  type    = string
  default = "a94752b6-28cb-431b-9e9a-9b89c362e7d0"
}

variable "location" {
  type    = string
  default = "australiaeast"
}

# The resource group infrastructure/azure/terraform manages; the identity's whole scope.
variable "workload_resource_group" {
  type    = string
  default = "homelab"
}

# SPIFFE IDs allowed to act as the identity. Entra matches sub exactly. CI subjects
# (spiffe://ddupan.top/ci/github/ddupan/homelab-infra/terraform-{plan,apply}) go here
# when the azure root joins TF_ROOTS, together with `azure` in
# platform/sandbox-identity-exchange mintAudiences.
variable "subjects" {
  type = map(string)
  default = {
    dev-panxiao81 = "spiffe://ddupan.top/dev/panxiao81"
  }
}
