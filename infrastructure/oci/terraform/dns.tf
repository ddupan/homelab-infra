# 指向 OCI 实例公网 IP 的记录跟实例放在同一个 root（CLAUDE.md：记录跟着创建它所指对象的代码走）。
# 公网 IP 是 ephemeral 的，只有删除重建实例才会变；放在这里，重建时记录随 apply 一起更新，
# 不用再手工改 Cloudflare，也不需要跨 root 引用。

resource "cloudflare_dns_record" "oci_arm" {
  zone_id = var.cloudflare_zone_id
  name    = "oci-arm.ddupan.top"
  type    = "A"
  content = oci_core_instance.vm.public_ip
  proxied = false
  ttl     = 300
}

resource "cloudflare_dns_record" "oci_amd" {
  zone_id = var.cloudflare_zone_id
  name    = "oci-amd.ddupan.top"
  type    = "A"
  content = oci_core_instance.amd.public_ip
  proxied = false
  ttl     = 300
}

# git.ddupan.top 随 Gitea 迁进 k0s，记录改由 external-dns 按 apps/gitea/httproute.yaml 维护。只放手、不删：
# 删掉再由 external-dns 重建会有一段 NXDOMAIN，解析器还会按 SOA 负缓存。external-dns 靠事先补上的
# 所有权 TXT（a-git.ddupan.top）接管这条现有记录，原地改成 NLB 地址。
removed {
  from = cloudflare_dns_record.gitea

  lifecycle {
    destroy = false
  }
}
