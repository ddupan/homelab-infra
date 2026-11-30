# MySQL.Free（每个 tenancy 只能有一个）：k0s 的 kine datastore、JuiceFS 元数据、Gitea、iam-login、
# SPIRE 下游 server。它是 OCI 集群的单点，见 docs/oci-migration-design.md「MySQL.Free 的坑」。
#
# 它自带的备份不是恢复路径：免费实例存在时，备份只能恢复成付费实例。各租户自己导出到 Object Storage。
# 只有 VCN 私网端点；LAN 经 AMD 路由过来，subnet security list 已放行 home 前缀。
resource "oci_mysql_mysql_db_system" "free" {
  compartment_id      = var.compartment_ocid
  availability_domain = oci_core_instance.vm.availability_domain
  display_name        = "homelab-mysql"
  shape_name          = "MySQL.Free"
  subnet_id           = oci_core_subnet.public.id
  nsg_ids             = [oci_core_network_security_group.mysql.id]

  admin_username = "admin"
  # CI 由 tf.py 从 Bao kv/infra/terraform/oci 注入；会进入 state（state 在 OCI bucket，备份另有 GPG 加密）。
  admin_password = var.mysql_admin_password

  data_storage_size_in_gb = 50
  is_highly_available     = false
  hostname_label          = "mysql"

  depends_on = [oci_identity_policy.mysql_nsg]

  lifecycle {
    prevent_destroy = true
    # 免费实例的版本固定为最新、备份策略固定，provider 读回的值不由我们决定。
    ignore_changes = [mysql_version, backup_policy]
  }
}

resource "oci_core_network_security_group" "mysql" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.vcn.id
  display_name   = "mysql"
}

resource "oci_core_network_security_group_security_rule" "mysql_from_k0s" {
  network_security_group_id = oci_core_network_security_group.mysql.id
  direction                 = "INGRESS"
  protocol                  = "6"
  source                    = oci_core_network_security_group.k0s.id
  source_type               = "NETWORK_SECURITY_GROUP"
  stateless                 = false
  description               = "MySQL classic protocol from k0s nodes"
  tcp_options {
    destination_port_range {
      min = 3306
      max = 3306
    }
  }
}

output "mysql_endpoint" {
  value = { ip = oci_mysql_mysql_db_system.free.ip_address, port = oci_mysql_mysql_db_system.free.port }
}

# DB system 以自己的 resource principal 把 VNIC 挂进 NSG，不借用调用者（CI 的 manage all-resources）
# 的权限。缺这两条时 API 照样接受 create，几分钟后工作请求才以 AuthorizationFailed 失败（2026-11-30）。
# https://docs.oracle.com/en-us/iaas/mysql-database/doc/mandatory-policies-permissions.html
resource "oci_identity_policy" "mysql_nsg" {
  compartment_id = var.compartment_ocid
  name           = "mysql-dbsystem-nsg"
  description    = "Let MySQL DB systems attach their VNICs to NSGs"
  statements = [
    "Allow any-user to {NETWORK_SECURITY_GROUP_UPDATE_MEMBERS} in tenancy where all {request.principal.type='mysqldbsystem', request.resource.compartment.id='${var.compartment_ocid}'}",
    "Allow any-user to {VNIC_CREATE, VNIC_UPDATE, VNIC_ASSOCIATE_NETWORK_SECURITY_GROUP, VNIC_DISASSOCIATE_NETWORK_SECURITY_GROUP} in tenancy where all {request.principal.type='mysqldbsystem', request.resource.compartment.id='${var.compartment_ocid}'}",
  ]
}
