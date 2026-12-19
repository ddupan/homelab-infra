# 部署时的值在这里，不在 cookbook 里：漂移检查按最后一次 apply 的 policy why-run，
# policy 就是记录。
name 'ayatori-dev'
# adopt 接管原 Ansible 部署（停用它的 node_exporter），必须在 homelab_base 之前。
run_list 'homelab_ayatori::adopt', 'homelab_base::default', 'homelab_ayatori::default', 'homelab_ayatori::native'
default_source :supermarket, 'https://s3.lab.ddupan.top/chef-supermarket'
cookbook 'homelab_base', '= 0.6.0'
cookbook 'homelab_ayatori', '= 0.8.0'
cookbook 'homelab_postgresql', '= 0.1.0'

default['homelab_ayatori']['environment'] = 'dev'
default['homelab_ayatori']['release'] = 'v0.6.2'
default['homelab_ayatori']['image'] = 'zot.lab.ddupan.top/panxiao81/ayatori-manager@sha256:077d254c5b88d24f1e06a793481bb2489373316bd629fe7215c6083f04e7bd74'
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

# Ayatori ADR-0029 PoC（ddupan/ayatori#111）：native 控制面与 k0s 并存，PostgreSQL 在本机。名字、iam
# 客户端、zone、Bao 角色与 SPIRE 条目见 homelab-infra#253；lb-dev 的 agent 加入的是它
# （policies/loadbalancer-dev.rb），不再是上面的 k0s 控制面。镜像是 dev/native-api 的开发构建。
default['homelab_ayatori']['native'] = {
  'image' => 'zot.lab.ddupan.top/panxiao81/ayatori-controlplane:dev-native-ce7ddc3@sha256:31cf63faf3be5a72c5510e0e41397fc31fbcab5628c6bff3ec50b23dfb42eeb0',
  'hostname' => 'ayatori-native-dev.lab.ddupan.top',
  'audience' => 'ayatori-native-dev',
  'oidc_issuer' => 'https://sso.ddupan.top',
  'spiffe_trust_domain' => 'ddupan.top',
  # 本机（laptop）的 SPIFFE 身份：在 Dev 上建测试 LB、测延迟（ddupan/ayatori#111，维护者选择）。只在 Dev。
  'admins' => ['group:platform-admins', 'spiffe://ddupan.top/dev/panxiao81'],
  'vip_pool' => '10.62.1.0/24',
  # LB 主机由 agent 自行注册（Ayatori ADR-0029）；准入是 platform/spire/ayatori-native.yaml 的条目。
  'lb_host_agent_id' => 'spiffe://ddupan.top/node/{host}/ayatori-lb-agent',
  'dns' => {
    'url' => 'http://192.168.10.127:8053',
    'zone' => 'native-dev-lb.lab.ddupan.top',
  },
  'bao_role' => 'ayatori-native-dev',
  'pki_role' => 'ayatori-native-dev-server',
}
