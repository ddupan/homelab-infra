# 部署时的值在这里，不在 cookbook 里：漂移检查按最后一次 apply 的 policy why-run，
# policy 就是记录。
name 'ayatori-prod'
# adopt 接管原 Ansible 部署（停用它的 node_exporter），必须在 homelab_base 之前。
run_list 'homelab_ayatori::adopt', 'homelab_base::default', 'homelab_ayatori::default'
default_source :supermarket, 'https://s3.lab.ddupan.top/chef-supermarket'
cookbook 'homelab_base', '= 0.4.6'
cookbook 'homelab_ayatori', '= 0.5.0'

default['homelab_ayatori']['environment'] = 'prod'
# 只经 promotion 改为 Dev（policies/ayatori-dev.rb）已验收的 release。
default['homelab_ayatori']['release'] = 'v0.6.0'
default['homelab_ayatori']['image'] = 'zot.lab.ddupan.top/panxiao81/ayatori-manager@sha256:8d8862ebda156fdfb364b6fa0fa7c9fa1939a2a56491d0aa340a5bbf96810bad'
default['homelab_ayatori']['postgresql_instance'] = {
  'name' => 'homelab-prod',
  'host' => 'pg-prod.lab.ddupan.top',
  'port' => 5432,
}
default['homelab_ayatori']['gitops'] = {
  'url' => 'https://github.com/ddupan/homelab-infra.git',
  'path' => './clusters/ayatori-prod',
}
# VIP 池见 infrastructure/network/ipam.yml；LB 主机在 clusters/ayatori-prod/loadbalancer-hosts.yaml。
default['homelab_ayatori']['loadbalancer']['address_pool'] = '10.62.0.0/24'
# ADR-0022：节点 agent 加入控制面（首次签发见 ../ansible/join.yml）。
default['homelab_ayatori']['node_agents'] = true
# ADR-0022：LB 主机的 agent 自己收敛 HAProxy，manager 停止远端写入。
default['homelab_ayatori']['loadbalancer']['agent_convergence'] = true
# Hostname 写入 Ayatori 独占的 zone（infrastructure/dns/terraform/lb-zones.tf）。
default['homelab_ayatori']['loadbalancer']['dns'] = {
  'url' => 'http://192.168.10.127:8053',
  'zone' => 'lb.lab.ddupan.top',
}
# audiences 只有本环境的客户端（apps/iam-login/terraform/clients.tf 的 ayatori-prod），Dev 的
# token 进不来；admin_groups 绑定 cluster-admin。
default['homelab_ayatori']['oidc'] = {
  'issuer' => 'https://sso.ddupan.top',
  'audiences' => ['ayatori-prod'],
  'admin_groups' => ['platform-admins'],
}
# audience 与 oidc 相同（Ayatori ADR-0027）。
default['homelab_ayatori']['spiffe_issuer'] = 'https://spire-oidc.ddupan.top'
# OpenBao role ayatori-prod-api 见 ../../openbao/terraform/auth.tf。
default['homelab_ayatori']['ayatori_api'] = true
