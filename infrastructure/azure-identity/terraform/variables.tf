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

# SPIFFE IDs allowed to act as the identity. Entra matches sub exactly (no globs), so
# each CI job identity is listed. Plan and apply share the identity, as for GCP/OCI:
# a PR plan already runs with whatever the PR's code asks for.
variable "subjects" {
  type = map(string)
  default = {
    dev-panxiao81      = "spiffe://ddupan.top/dev/panxiao81"
    ci-terraform-plan  = "spiffe://ddupan.top/ci/github/ddupan/homelab-infra/terraform-plan"
    ci-terraform-apply = "spiffe://ddupan.top/ci/github/ddupan/homelab-infra/terraform-apply"
  }
}
