# k0s 集群节点（docs/oci-migration-design.md）。两台都是 controller+worker，控制面状态在 MySQL.Free
# 的 kine 里，节点本身可重建，所以不设 prevent_destroy。
# 现在只有 k0s-1：k0s-2 要等 homelab-vm（Gitea 等）迁进集群、释放它的 A1 2/12 和 100 GB 启动盘后再加，
# 在下面的 map 里加一行即可。
locals {
  k0s_nodes = {
    "k0s-1" = { private_ip = "10.0.0.11" }
  }
}

resource "oci_core_instance" "k0s" {
  for_each = local.k0s_nodes

  availability_domain = oci_core_instance.vm.availability_domain
  compartment_id      = var.compartment_ocid
  display_name        = each.key
  shape               = "VM.Standard.A1.Flex"

  shape_config {
    ocpus         = 2
    memory_in_gbs = 12
  }

  # 公网 IP 只用于出站（镜像、GitHub）；入站由 security list + NSG 限制，公网入口以后走 NLB。
  create_vnic_details {
    subnet_id        = oci_core_subnet.public.id
    assign_public_ip = true
    hostname_label   = each.key
    display_name     = each.key
    private_ip       = each.value.private_ip
    nsg_ids          = [oci_core_network_security_group.k0s.id]
  }

  metadata = {
    ssh_authorized_keys = var.instance_metadata["ssh_authorized_keys"]
    user_data = base64encode(templatefile("${path.module}/templates/k0s-cloud-init.yaml", {
      # 与 openbao_ssh_ca_trust role 的 openbao_ssh_ca_issuers 一致。
      issuers = "2a23763d-fa0a-7d7f-d74e-f98d6d932066 ed25519-2026"
    }))
  }

  # 镜像写死，不用 data source：新镜像发布不能导致节点被替换。
  # 50 GB 是 OCI 启动盘下限，也是 200 GB 免费块存储里分给每个节点的份额。
  lifecycle {
    # user_data 只在创建时执行。改模板不该替换已有节点（quota 满时替换还会先删后建失败，见 README），
    # 新节点自然用新模板；要让已有节点生效就手动重建它。
    ignore_changes = [metadata["user_data"]]
  }

  source_details {
    source_type             = "image"
    source_id               = "ocid1.image.oc1.ap-osaka-1.aaaaaaaaalrlfvsyljnb3qdc4ri3gh4u7e34ykwemocpzpr7dzjexuqlvrka" # Canonical-Ubuntu-26.04-aarch64-2026.11.05-0
    boot_volume_size_in_gbs = 50
    boot_volume_vpus_per_gb = 10
  }
}

resource "oci_core_network_security_group" "k0s" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.vcn.id
  display_name   = "k0s"
}

# 节点之间：apiserver、konnectivity、kubelet、CNI overlay。subnet 的 security list 不放行 VCN 内部流量。
resource "oci_core_network_security_group_security_rule" "k0s_intra" {
  network_security_group_id = oci_core_network_security_group.k0s.id
  direction                 = "INGRESS"
  protocol                  = "all"
  source                    = oci_core_network_security_group.k0s.id
  source_type               = "NETWORK_SECURITY_GROUP"
  stateless                 = false
  description               = "k0s node to node"
}

# 节点去 LAN（laptop 的 SPIRE server、Bao、lab DNS）经 AMD 转发，要过 AMD 的 NSG。同 arm_routed_home。
resource "oci_core_network_security_group_security_rule" "k0s_routed_home" {
  network_security_group_id = oci_core_network_security_group.wireguard.id
  direction                 = "INGRESS"
  protocol                  = "all"
  source                    = oci_core_network_security_group.k0s.id
  source_type               = "NETWORK_SECURITY_GROUP"
  stateless                 = false
  description               = "k0s traffic routed home via AMD"
}

# OCI CCM（platform/oci-ccm）用 instance principal，集群里不放 API key。节点替换后 instance.id 变，
# 规则随 for_each 自动更新。Pod 到元数据服务的访问在 cloud-init 里挡掉了，只有 hostNetwork 的进程能用这些权限。
resource "oci_identity_dynamic_group" "k0s_nodes" {
  compartment_id = var.compartment_ocid
  name           = "k0s-nodes"
  description    = "OCI k0s cluster nodes (cloud controller manager)"
  matching_rule  = "ANY {${join(", ", [for i in oci_core_instance.k0s : "instance.id = '${i.id}'"])}}"
}

# CCM 文档要求的最小集合：读实例（节点 providerID、地址）、用 VCN（子网、VNIC），
# 管 NLB（LoadBalancer Service，NLB 免费，不用 flexible LB）。
# 管 NSG：Service 用 security-rule-management-mode: NSG，CCM 按 loadBalancerSourceRanges 给每个 NLB 建前端
# NSG，并在后端 NSG（k0s）里加这个 Service 的 NodePort 规则，删 Service 时一起清掉——规则跟着创建 NLB 的
# Service 走。代价：这些节点上的 hostNetwork 进程能增删 tenancy 里任何 NSG（Pod 碰不到 IMDS）。
resource "oci_identity_policy" "k0s_ccm" {
  compartment_id = var.compartment_ocid
  name           = "k0s-ccm"
  description    = "OCI cloud controller manager on the k0s nodes"
  statements = [
    "Allow dynamic-group ${oci_identity_dynamic_group.k0s_nodes.name} to read instance-family in tenancy",
    "Allow dynamic-group ${oci_identity_dynamic_group.k0s_nodes.name} to use virtual-network-family in tenancy",
    "Allow dynamic-group ${oci_identity_dynamic_group.k0s_nodes.name} to manage network-load-balancers in tenancy",
    "Allow dynamic-group ${oci_identity_dynamic_group.k0s_nodes.name} to manage network-security-groups in tenancy",
    # Create/DeleteNetworkSecurityGroup 还要 VCN_ATTACH / VCN_DETACH，只在 manage vcns 里有（没有时 CCM 建 NSG
    # 报 404 NotAuthorizedOrNotFound）。只给这两项，不给删 VCN、改 CIDR。
    # https://docs.oracle.com/en-us/iaas/Content/Identity/Reference/corepolicyreference.htm
    "Allow dynamic-group ${oci_identity_dynamic_group.k0s_nodes.name} to manage vcns in tenancy where any {request.permission = 'VCN_ATTACH', request.permission = 'VCN_DETACH'}",
  ]
}

# LoadBalancer Service 的 oci.oraclecloud.com/oci-backend-network-security-group 注解要用它。
output "k0s_nsg_id" {
  value = oci_core_network_security_group.k0s.id
}

output "k0s_nodes" {
  value = { for k, v in oci_core_instance.k0s : k => { id = v.id, private_ip = v.private_ip, public_ip = v.public_ip } }
}
