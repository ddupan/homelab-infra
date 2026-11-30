# Manual registration: hosts whose parent resource no code creates (bare metal,
# hand-built VMs, a VIP). Where code does create the thing a name points at, the
# record lives with that code instead; move a record there if its host later gains one.

resource "powerdns_record" "laptop_a" {
  zone    = powerdns_zone.lab.name
  name    = "laptop.lab.ddupan.top."
  type    = "A"
  ttl     = 300
  records = ["192.168.10.127"]
}

resource "powerdns_record" "incus_a" {
  zone    = powerdns_zone.lab.name
  name    = "incus.lab.ddupan.top."
  type    = "A"
  ttl     = 300
  records = ["192.168.10.127"]
}

# 资源地址保留 pg_prod_a：A 改 CNAME 必须在同一地址上替换才有先删后建的顺序，换地址会与旧 A
# 冲突并留下 NXDOMAIN。
resource "powerdns_record" "pg_prod_a" {
  zone    = powerdns_zone.lab.name
  name    = "pg-prod.lab.ddupan.top."
  type    = "CNAME"
  ttl     = 300
  records = ["pg-prod.shared-postgresql.lb.lab.ddupan.top."]
}

resource "powerdns_record" "pg_dev_a" {
  zone    = powerdns_zone.lab.name
  name    = "pg-dev.lab.ddupan.top."
  type    = "A"
  ttl     = 300
  records = ["192.168.10.127"]
}

resource "powerdns_record" "pve1_a" {
  zone    = powerdns_zone.lab.name
  name    = "pve1.lab.ddupan.top."
  type    = "A"
  ttl     = 300
  records = ["192.168.10.4"]
}

resource "powerdns_record" "pve2_a" {
  zone    = powerdns_zone.lab.name
  name    = "pve2.lab.ddupan.top."
  type    = "A"
  ttl     = 300
  records = ["192.168.10.7"]
}

resource "powerdns_record" "linstor_controller_a" {
  zone    = powerdns_zone.lab.name
  name    = "linstor-controller.lab.ddupan.top."
  type    = "A"
  ttl     = 300
  records = ["192.168.10.3"]
}

resource "powerdns_record" "pve3_a" {
  zone    = powerdns_zone.lab.name
  name    = "pve3.lab.ddupan.top."
  type    = "A"
  ttl     = 300
  records = ["192.168.10.9"]
}

resource "powerdns_record" "bao_a" {
  zone    = powerdns_zone.lab.name
  name    = "bao.lab.ddupan.top."
  type    = "A"
  ttl     = 300
  records = ["192.168.10.8"]
}

# bao's lab hostname, the CN its SPIRE node certificate is issued for
# (homelab_base: <hostname>.lab.ddupan.top); bao.lab.ddupan.top stays the service name.
resource "powerdns_record" "bao1_a" {
  zone    = powerdns_zone.lab.name
  name    = "bao1.lab.ddupan.top."
  type    = "A"
  ttl     = 300
  records = ["192.168.10.8"]
}

# The CN dc1's SPIRE node certificate is issued for (homelab_base: <hostname>.lab.ddupan.top).
resource "powerdns_record" "dc1_a" {
  zone    = powerdns_zone.lab.name
  name    = "dc1.lab.ddupan.top."
  type    = "A"
  ttl     = 300
  records = ["192.168.10.5"]
}

resource "powerdns_record" "retrolab_a" {
  zone    = powerdns_zone.lab.name
  name    = "retrolab.lab.ddupan.top."
  type    = "A"
  ttl     = 300
  records = ["10.60.0.10"]
}

resource "powerdns_record" "sandbox1_a" {
  zone    = powerdns_zone.lab.name
  name    = "sandbox1.lab.ddupan.top."
  type    = "A"
  ttl     = 300
  records = ["10.60.0.11"]
}

resource "powerdns_record" "sandbox2_a" {
  zone    = powerdns_zone.lab.name
  name    = "sandbox2.lab.ddupan.top."
  type    = "A"
  ttl     = 300
  records = ["10.60.0.12"]
}

# 只把客户端用的名字指向 LoadBalancer 发布的 Hostname，证书 SAN 与客户端都不随 VIP 改。
resource "powerdns_record" "pg_sandbox_cname" {
  zone    = powerdns_zone.lab.name
  name    = "pg-sandbox.lab.ddupan.top."
  type    = "CNAME"
  ttl     = 300
  records = ["postgresql.sandbox.lb.lab.ddupan.top."]
}

resource "powerdns_record" "sandbox_k8s_cname" {
  zone    = powerdns_zone.lab.name
  name    = "sandbox-k8s.lab.ddupan.top."
  type    = "CNAME"
  ttl     = 300
  records = ["k8s.sandbox.lb.lab.ddupan.top."]
}

resource "powerdns_record" "spire_server_a" {
  zone    = powerdns_zone.lab.name
  name    = "spire-server.lab.ddupan.top."
  type    = "A"
  ttl     = 300
  records = ["192.168.10.127"]
}

resource "powerdns_record" "nats_a" {
  zone    = powerdns_zone.lab.name
  name    = "nats.lab.ddupan.top."
  type    = "A"
  ttl     = 300
  records = ["192.168.10.127"]
}

resource "powerdns_record" "spire_bundle_a" {
  zone    = powerdns_zone.lab.name
  name    = "spire-bundle.lab.ddupan.top."
  type    = "A"
  ttl     = 300
  records = ["192.168.10.127"]
}

# Bao's resolver follows this CNAME to the public zone, where lego writes the TXT via
# Cloudflare; the target name needs no records of its own in this zone.
resource "powerdns_record" "acme_challenge_muse_cname" {
  zone    = powerdns_zone.lab.name
  name    = "_acme-challenge.muse.lab.ddupan.top."
  type    = "CNAME"
  ttl     = 300
  records = ["muse-acme.ddupan.top."]
}

resource "powerdns_record" "pdx206jp_a" {
  zone    = powerdns_zone.lab.name
  name    = "pdx206jp.lab.ddupan.top."
  type    = "A"
  ttl     = 300
  records = ["192.168.10.13"]
}
