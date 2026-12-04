# Hermes Agent VM (Incus, infrastructure/incus): homelab_base only. Hermes itself — nginx, the
# panxiao81 user units hermes-gateway/hermes-dashboard, ~/.hermes — is not Cinc's.
name 'hermes'
run_list 'homelab_base::default'
default_source :supermarket, 'https://s3.lab.ddupan.top/chef-supermarket'
cookbook 'homelab_base', '= 0.6.0'
