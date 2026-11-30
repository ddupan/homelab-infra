# OpenBao host (bao1): homelab_base only. OpenBao itself stays in infrastructure/openbao/
# (Ansible): it is the root of the trust chain the Cinc converge path authenticates against.
name 'openbao'
run_list 'homelab_base::default'
# 按 cookbook 自己的版本从静态 supermarket 取（SeaweedFS bucket，homelab-cookbooks README「发布」）。
default_source :supermarket, 'https://s3.lab.ddupan.top/chef-supermarket'
cookbook 'homelab_base', '= 0.5.0'

# Exporter on the LAN address, as monitor-openbao has it. sshd deliberately not pinned (no
# ssh.socket rebind on the trust-root host), hence the per-service attribute, not listen_address.
default['homelab_base']['node_exporter']['listen_address'] = '192.168.10.8'
