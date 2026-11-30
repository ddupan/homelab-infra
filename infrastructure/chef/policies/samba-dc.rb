name 'samba-dc'
run_list 'homelab_base::default'
default_source :supermarket, 'https://s3.lab.ddupan.top/chef-supermarket'
cookbook 'homelab_base', '= 0.4.6'

# LAN only: vmagent scrapes 192.168.10.5:9100 (platform/observability
# scrapes/samba-dc.yaml). Also pins sshd to it, so the ULA address no longer takes SSH.
default['homelab_base']['listen_address'] = '192.168.10.5'
