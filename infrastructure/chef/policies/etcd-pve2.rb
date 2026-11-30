name 'etcd-pve2'
run_list 'homelab_base::default', 'homelab_data::etcd', 'homelab_data::monitoring'
default_source :supermarket, 'https://s3.lab.ddupan.top/chef-supermarket'
cookbook 'homelab_base', '= 0.4.6'
cookbook 'homelab_data', '= 0.2.2'

default['homelab_data']['pgbackrest_repository'] = true

# Cinc 不重启 etcd：etcd.yml 与 Ansible 渲染的不同时只报 restart pending，逐个成员手动重启。
default['homelab_data']['etcd']['members'] = {
  'etcd-pve1' => '10.60.0.20',
  'etcd-pve2' => '10.60.0.21',
  'etcd-pve3' => '10.60.0.22',
}
