terraform {
  required_version = ">= 1.10.0"
  required_providers {
    incus = {
      source  = "lxc/incus"
      version = "1.2.1"
    }
    powerdns = { source = "mmianl/powerdns", version = "~> 2.5" }
  }
}

# laptop 上默认走本机 Unix socket；CI 由 .github/scripts/tf.py 改为 HTTPS，并给出
# 临时 config_dir：内含 Bao pki-incus 签发的 30 分钟客户端证书，以及 server.crt
# （servercerts/local.crt，固定校验 Incus 自签服务器证书，不做首次信任）。
variable "incus_address" {
  type    = string
  default = "unix://"
}

variable "incus_config_dir" {
  type    = string
  default = null
}

# API key from PDNS_API_KEY (tf.py in CI, run.py locally), as in the dns root.
provider "powerdns" {
  server_url = "http://192.168.10.127:8053"
}

provider "incus" {
  default_remote = "local"
  config_dir     = var.incus_config_dir
  remote {
    name    = "local"
    address = var.incus_address
  }
  remote {
    name     = "images"
    address  = "https://images.linuxcontainers.org"
    protocol = "simplestreams"
    public   = true
  }
}

# 专用子 dataset，不接管整个宿主 data 池。
resource "incus_storage_pool" "ayatori" {
  name   = "ayatori"
  driver = "zfs"
  config = {
    source = "data/incus-ayatori"
  }
  lifecycle {
    prevent_destroy = true
  }
}

resource "incus_storage_volume" "ayatori_backup" {
  for_each = toset(["dev", "prod"])
  name     = "ayatori-${each.key}-backup"
  pool     = incus_storage_pool.ayatori.name
  config = {
    size = "2GiB"
  }
  lifecycle {
    prevent_destroy = true
  }
}

# 地址在此声明，并由本 root 注册 lab.ddupan.top 记录：谁创建资源谁注册名字。
# 须位于 NEC IX DHCP 池之外，池由路由器手工维护，无法声明 reservation。
# 新地址先用 infrastructure/dns/generate.py --next-free 查空闲。
locals {
  ayatori_ipv4 = {
    dev  = "192.168.10.11"
    prod = "192.168.10.12"
  }
}

resource "powerdns_record" "ayatori" {
  for_each = local.ayatori_ipv4
  zone     = "lab.ddupan.top."
  name     = "ayatori-${each.key}.lab.ddupan.top."
  type     = "A"
  ttl      = 300
  records  = [each.value]
}

# Ayatori native 控制面（ADR-0029 PoC，ddupan/ayatori#111）与 Kubernetes 控制面同在 ayatori-dev，
# 以自己的名字提供 HTTPS API（证书由 Bao pki 签发给这个名字）。
resource "powerdns_record" "ayatori_native_dev" {
  zone    = "lab.ddupan.top."
  name    = "ayatori-native-dev.lab.ddupan.top."
  type    = "CNAME"
  ttl     = 300
  records = [powerdns_record.ayatori["dev"].name]
}

# 镜像不含 openssh-server。不设 ssh_pwauth：它会在装包前写出残缺的 sshd_config，
# 使包自带的默认配置（UsePAM yes、Include sshd_config.d）无法落地，锁定密码的账号随即被拒。
# 改为装包后（defer）再写 drop-in，只覆盖需要收紧的项。
locals {
  base_cloud_config = {
    manage_etc_hosts = true
    disable_root     = true
    users = [{
      name                = "panxiao81"
      groups              = ["sudo"]
      shell               = "/bin/bash"
      sudo                = ["ALL=(ALL) NOPASSWD:ALL"]
      lock_passwd         = true
      ssh_authorized_keys = [trimspace(file("${path.module}/../ansible/files/panxiao81.pub"))]
    }]
    apt            = { conf = "Acquire::Retries \"5\";" }
    package_update = true
    packages       = ["openssh-server"]
    write_files = [{
      path    = "/etc/ssh/sshd_config.d/60-homelab.conf"
      defer   = true
      content = <<-EOT
        PasswordAuthentication no
        KbdInteractiveAuthentication no
        PermitRootLogin no
      EOT
    }]
  }
}

resource "incus_instance" "ayatori" {
  for_each    = toset(["dev", "prod"])
  name        = "ayatori-${each.key}"
  description = "Ayatori ${each.key} 基础容器；应用由独立部署流程管理"
  # 跟随 24.04 cloud 最新构建：同一发行版的构建只差安全更新，固定指纹会随上游下架而无法重建。
  image    = "images:ubuntu/24.04/cloud"
  type     = "container"
  profiles = []
  running  = true
  config = {
    "boot.autostart"      = "true"
    "security.privileged" = "false"
    # 非特权容器内创建容器需要嵌套。该键不经 cloud-init，修改后重启实例即生效，无需重建。
    "security.nesting"   = "true"
    "limits.cpu"         = "2"
    "limits.memory"      = "2GiB"
    "limits.memory.swap" = "false"
    # 整机快照只防误操作并支持快速回滚，与实例同池，不能代替 k0s backup。
    "snapshots.schedule" = "@daily"
    "snapshots.expiry"   = "7d"
    # ⚠ 镜像模板只在 create/copy 时渲染 cloud-init seed（when: [create, copy]），
    # 对已有实例修改此键不会生效，重启或 cloud-init clean 也不会；改地址须重建实例。
    "cloud-init.network-config" = yamlencode({
      version = 2
      ethernets = {
        eth0 = {
          addresses   = ["${local.ayatori_ipv4[each.key]}/24"]
          routes      = [{ to = "default", via = "192.168.10.1" }]
          nameservers = { addresses = ["192.168.10.127", "192.168.10.1"] }
        }
      }
    })
    "cloud-init.user-data" = "#cloud-config\n${yamlencode(merge(local.base_cloud_config, {
      hostname = "ayatori-${each.key}"
    }))}"
  }
  device {
    name = "root"
    type = "disk"
    properties = {
      path = "/"
      pool = incus_storage_pool.ayatori.name
      size = "20GiB"
    }
  }
  # k0s backup 写入独立 custom volume：离开容器 rootfs，重建实例不丢失；与实例同池，不是离机备份。
  device {
    name = "backup"
    type = "disk"
    properties = {
      path   = "/var/backups/ayatori"
      pool   = incus_storage_pool.ayatori.name
      source = incus_storage_volume.ayatori_backup[each.key].name
    }
  }
  device {
    name = "eth0"
    type = "nic"
    properties = {
      name    = "eth0"
      nictype = "bridged"
      parent  = "br0"
      hwaddr  = each.key == "dev" ? "02:16:3e:aa:00:01" : "02:16:3e:aa:00:02"
    }
  }
  wait_for {
    type = "ipv4"
    nic  = "eth0"
  }
  lifecycle {
    # 镜像只在创建时使用；provider 按字符串比较，改写它不应触发重建现有实例。
    ignore_changes  = [image]
    prevent_destroy = true
  }
}

# Hermes Agent：个人 agent 的 gateway 与工具执行宿主。用 VM 而不是容器：agent 会按模型的决定执行
# 任意 shell 命令，容器与 laptop 共享内核，越界即触及 k3s/NFS/libvirt 所在的宿主；VM 把爆炸半径
# 限制在自己的内核里。独立存储池同 ayatori：不占用对方的专用 dataset，也可单独加配额。
resource "incus_storage_pool" "hermes" {
  name   = "hermes"
  driver = "zfs"
  config = {
    source = "data/incus-hermes"
  }
  lifecycle {
    prevent_destroy = true
  }
}

locals {
  hermes_ipv4 = "192.168.10.14"
  hermes_mac  = "02:16:3e:aa:00:03"

  # 首次启动即信任 Bao 的 SSH user CA，agent 才能用短期证书登录。ayatori 的同一信任由 homelab_base
  # 在 converge 时落地；hermes 尚未纳入 Chef，等它补就只能靠静态公钥登录。机制照抄
  # infrastructure/oci/terraform/templates/k0s-cloud-init.yaml：公钥启动时从 Bao 的免认证端点取、
  # 不写死，CA 轮换不必重建实例。只在实例创建时生效（seed 只渲染一次），改了要手动补或重建。
  # issuer 列表与 infrastructure/openbao/ansible/roles/openbao_ssh_ca_trust/defaults/main.yml 保持一致。
  # 只追加到 hermes：base_cloud_config 两台共用，改它会让 ayatori 的 user-data 跟着变。
  hermes_ssh_ca_issuers = ["2a23763d-fa0a-7d7f-d74e-f98d6d932066", "ed25519-2026"]
  hermes_cloud_config = merge(local.base_cloud_config, {
    hostname = "hermes"
    # merge 整体替换列表，所以带上 base 的条目再追加。defer 同 60-homelab.conf：装包后再写。
    write_files = concat(local.base_cloud_config.write_files, [{
      path        = "/etc/ssh/sshd_config.d/50-openbao-ca.conf"
      permissions = "0644"
      defer       = true
      content     = <<-EOT
        # OpenBao SSH CA (https://bao.lab.ddupan.top:8200) — accept short-lived user certs it signs.
        TrustedUserCAKeys /etc/ssh/openbao_user_ca.pub
      EOT
    }])
    # hermes 在 LAN 内、DNS 指向 .127，能解析 lab.ddupan.top，不需要 k0s 模板的 --resolve。
    runcmd = [<<-EOT
      set -eu
      tmp=$(mktemp)
      for issuer in ${join(" ", local.hermes_ssh_ca_issuers)}; do
        # Bao 或网络可能尚未就绪：一直重试，直到拿到为止，sshd 在此之前仍可用 ssh_authorized_keys 登录。
        until curl -fsS --max-time 20 \
            "https://bao.lab.ddupan.top:8200/v1/ssh-client-signer/issuer/$issuer/public_key" >> "$tmp"; do
          sleep 15
        done
        echo >> "$tmp"
      done
      grep -E '^(ssh-(rsa|ed25519)|ecdsa-sha2-)' "$tmp" > /etc/ssh/openbao_user_ca.pub
      chmod 0644 /etc/ssh/openbao_user_ca.pub
      rm -f "$tmp"
      # 24.04 的 sshd 由 ssh.socket 按需拉起，首次启动时 ssh.service 不在运行，reload 会失败；
      # 新连接本来就会读到新配置。
      systemctl try-reload-or-restart ssh
    EOT
    ]
  })
}

resource "powerdns_record" "hermes" {
  zone    = "lab.ddupan.top."
  name    = "hermes.lab.ddupan.top."
  type    = "A"
  ttl     = 300
  records = [local.hermes_ipv4]
}

resource "incus_instance" "hermes" {
  name        = "hermes"
  description = "Hermes Agent 专用 VM；应用按安装计划在实例内安装，不由本 root 管理"
  image       = "images:ubuntu/24.04/cloud"
  type        = "virtual-machine"
  profiles    = []
  running     = true
  config = {
    "boot.autostart" = "true"
    # 规格依据见 PR：推理在远端 API，本机只跑 gateway、agent loop 与工具（含本地 Chromium）。
    # laptop 内存是全 lab 最紧的资源；VM 内存被 QEMU 占用后不会自动归还宿主，所以不预留富余，
    # 不够时调大此值并重启实例即可，无需重建。
    "limits.cpu"    = "2"
    "limits.memory" = "4GiB"
    # 快照只防误操作（agent 自己改坏系统）并支持回滚，与实例同池，不是离机备份。
    "snapshots.schedule" = "@daily"
    "snapshots.expiry"   = "7d"
    # ⚠ 同 ayatori：cloud-init seed 只在 create/copy 时渲染，改地址须重建实例。
    # VM 内网卡名不保证等于 Incus 设备名（默认按 PCI 位置命名，如 enp5s0）；按 MAC 匹配并
    # 固定为 eth0，下面 wait_for 才能按 eth0 找到地址。
    "cloud-init.network-config" = yamlencode({
      version = 2
      ethernets = {
        eth0 = {
          match       = { macaddress = local.hermes_mac }
          set-name    = "eth0"
          addresses   = ["${local.hermes_ipv4}/24"]
          routes      = [{ to = "default", via = "192.168.10.1" }]
          nameservers = { addresses = ["192.168.10.127", "192.168.10.1"] }
        }
      }
    })
    "cloud-init.user-data" = "#cloud-config\n${yamlencode(local.hermes_cloud_config)}"
  }
  device {
    name = "root"
    type = "disk"
    properties = {
      path = "/"
      pool = incus_storage_pool.hermes.name
      size = "20GiB"
    }
  }
  device {
    name = "eth0"
    type = "nic"
    properties = {
      name    = "eth0"
      nictype = "bridged"
      parent  = "br0"
      hwaddr  = local.hermes_mac
    }
  }
  wait_for {
    type = "ipv4"
    nic  = "eth0"
  }
  lifecycle {
    ignore_changes  = [image]
    prevent_destroy = true
  }
}

output "hermes" {
  value = {
    name = incus_instance.hermes.name
    ipv4 = incus_instance.hermes.ipv4_address
    mac  = incus_instance.hermes.mac_address
  }
}

output "containers" {
  value = { for env, instance in incus_instance.ayatori : env => {
    name = instance.name
    ipv4 = instance.ipv4_address
    mac  = instance.mac_address
  } }
}
