# OCI k0s 集群的 ESO（auth/kubernetes-oci）。按路径逐条授权，不开 kv/k8s/* 通配。

# Cloudflare token：cert-manager 的 DNS-01 和 external-dns 共用 cloudflared Terraform 那把
# （docs/oci-migration-design.md：少一把钥匙）。它还能改 Tunnel、Workers 和 SSL，接受了这个范围。
path "kv/data/infra/terraform/cloudflared" {
  capabilities = ["read"]
}

path "kv/metadata/infra/terraform/cloudflared" {
  capabilities = ["read"]
}

# Renovate（apps/renovate）：renovate-bot 的 Gitea token 能推送它管理的所有仓库。
path "kv/data/k8s/renovate" {
  capabilities = ["read"]
}

path "kv/metadata/k8s/renovate" {
  capabilities = ["read"]
}
