# Deploy-time values live here, not in the cookbook: the drift timer why-runs against
# the last applied policy, so the policy is the record. Addresses, AS and VIP pool come
# from infrastructure/network/ipam.yml.
name 'loadbalancer-dev'
run_list 'homelab_base::default', 'homelab_loadbalancer::default'
default_source :supermarket, 'https://s3.lab.ddupan.top/chef-supermarket'
cookbook 'homelab_base', '= 0.6.0'
cookbook 'homelab_loadbalancer', '= 0.7.0'

# Ayatori ADR-0029 PoC（ddupan/ayatori#111）：加入 ayatori-dev 上的 native 控制面
# （policies/ayatori-dev.rb 的 native），不再加入 k0s 那个。agent 是 dev/native-api 的本地构建，
# 没有 release：tarball 与 checksums 事先拷到各主机的 url_base 目录。
default['homelab_loadbalancer']['agent']['version'] = '0.7.0-native.bb43d53'
default['homelab_loadbalancer']['agent']['url_base'] = 'file:///var/cache/ayatori-dev'
default['homelab_loadbalancer']['agent']['control_plane'] = {
  'url' => 'https://ayatori-native-dev.lab.ddupan.top:8443',
  'audience' => 'ayatori-native-dev',
}
# Ayatori ADR-0025：agent 被杀或崩溃时路由器保留本机路径至多 30s；Cinc 以 SIGKILL 重启 agent。
# 要大于 systemd 的 RestartSec（5s）加启动时间。
default['homelab_loadbalancer']['agent']['graceful_restart_time'] = '30s'
default['homelab_loadbalancer']['bgp']['local_as'] = 65101
# VyOS on labnet; it faces internal peers as AS 65002 (local-as), never its dn42 AS.
default['homelab_loadbalancer']['bgp']['neighbors'] = { '10.60.0.1' => 65002 }
default['homelab_loadbalancer']['bgp']['vip_pool'] = '10.62.1.0/24'
