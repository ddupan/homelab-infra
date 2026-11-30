# Azure VMs (infrastructure/azure): node baseline only (SPIRE agent, Bao SSH CA trust, monitoring).
# They reach the lab through vyos-rtr's wg43 and resolve lab names via infrastructure/azure/ansible.
# The subscription lasts 12 months, so nothing here is meant to outlive it.
name 'azure'
run_list 'homelab_base::default'
default_source :supermarket, 'https://s3.lab.ddupan.top/chef-supermarket'
cookbook 'homelab_base', '= 0.6.0'
