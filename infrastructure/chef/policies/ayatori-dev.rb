# 部署时的值在这里，不在 cookbook 里：漂移检查按最后一次 apply 的 policy why-run，
# policy 就是记录。
name 'ayatori-dev'
# adopt 接管原 Ansible 部署（停用它的 node_exporter），必须在 homelab_base 之前。
run_list 'homelab_ayatori::adopt', 'homelab_base::default', 'homelab_ayatori::default'
default_source :supermarket, 'https://s3.lab.ddupan.top/chef-supermarket'
cookbook 'homelab_base', '= 0.6.0'
cookbook 'homelab_ayatori', '= 0.6.1'

default['homelab_ayatori']['environment'] = 'dev'
default['homelab_ayatori']['release'] = 'v0.6.1'
default['homelab_ayatori']['image'] = 'zot.lab.ddupan.top/panxiao81/ayatori-manager@sha256:28e72388f36c5d14d6a5f8574b07336c40040a4989f4e49b0c09ae11f1ade655'
default['homelab_ayatori']['postgresql_instance'] = {
  'name' => 'homelab-dev',
  'host' => 'pg-dev.lab.ddupan.top',
  'port' => 5433,
}
default['homelab_ayatori']['gitops'] = {
  'url' => 'https://github.com/ddupan/homelab-infra.git',
  'path' => './clusters/ayatori-dev',
}
# VIP 池见 infrastructure/network/ipam.yml。
default['homelab_ayatori']['loadbalancer']['address_pool'] = '10.62.1.0/24'
# ADR-0022：节点 agent 加入控制面（首次签发见 ../ansible/join.yml）；LB 主机在本机收敛，manager
# 只汇总报告。与 policies/loadbalancer-dev.rb 的 agent.converge 一起按环境切换。
default['homelab_ayatori']['node_agents'] = true
default['homelab_ayatori']['loadbalancer']['agent_convergence'] = true
# Hostname 写入 Ayatori 独占的 zone（infrastructure/dns/terraform/lb-zones.tf）。
default['homelab_ayatori']['loadbalancer']['dns'] = {
  'url' => 'http://192.168.10.127:8053',
  'zone' => 'dev-lb.lab.ddupan.top',
}
# audiences 只有本环境的客户端（apps/iam-login/terraform/clients.tf 的 ayatori-dev），Prod 的
# token 进不来；admin_groups 绑定 cluster-admin。
default['homelab_ayatori']['oidc'] = {
  'issuer' => 'https://sso.ddupan.top',
  'audiences' => ['ayatori-dev'],
  'admin_groups' => ['platform-admins'],
}
# audience 与 oidc 相同（Ayatori ADR-0027）。
default['homelab_ayatori']['spiffe_issuer'] = 'https://spire-oidc.ddupan.top'
# OpenBao role ayatori-dev-api 见 ../../openbao/terraform/auth.tf。
default['homelab_ayatori']['ayatori_api'] = true
