# Azure for Students: $100 credit + 12 months of free services. Only free-tier
# shapes live here; anything outside the free quota is billed against the credit,
# and when the credit runs out the subscription is disabled and everything is
# decommissioned. So every non-free item is called out below.
#
# Deliberately skipped: B1s (only in indiasouthcentral, and the free quota has just
# two P6 disks, so a third VM's disk would be billed); PostgreSQL/MySQL/SQL/Cosmos
# (no workload yet; add them when one exists).

resource "azurerm_resource_group" "this" {
  name     = "homelab"
  location = var.location
}

# 10.63.0.0/24 is reserved in infrastructure/network/ipam.yml.
resource "azurerm_virtual_network" "this" {
  name                = "homelab"
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  address_space       = ["10.63.0.0/24"]
}

resource "azurerm_subnet" "this" {
  name                 = "default"
  resource_group_name  = azurerm_resource_group.this.name
  virtual_network_name = azurerm_virtual_network.this.name
  address_prefixes     = ["10.63.0.0/26"]
  # A Standard public IP costs ~$3.65/month each, which is not part of the free tier.
  # Only the ARM VM gets one; the AMD VM gets outbound access through default outbound
  # (free). New VNets default to private subnets, so this has to be turned on explicitly.
  default_outbound_access_enabled = true
}

resource "azurerm_network_security_group" "this" {
  name                = "homelab"
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name

  # Key-only SSH. The home WAN address is dynamic, so this is not restricted by source.
  security_rule {
    name                       = "ssh"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "22"
    source_address_prefix      = "*"
    destination_address_prefix = "*"
  }

  # WireGuard from vyos-rtr. It dials out from behind double NAT, so the source is the
  # home WAN address, which is dynamic; WireGuard drops unauthenticated packets silently.
  security_rule {
    name                       = "wireguard"
    priority                   = 110
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Udp"
    source_port_range          = "*"
    destination_port_range     = "51820"
    source_address_prefix      = "*"
    destination_address_prefix = "10.63.0.10"
  }
}

resource "azurerm_subnet_network_security_group_association" "this" {
  subnet_id                 = azurerm_subnet.this.id
  network_security_group_id = azurerm_network_security_group.this.id
}

# Not free: ~$3.65/month, the only recurring charge in this root. It is the SSH
# entry point; the AMD VM is reached through it (ssh -J).
resource "azurerm_public_ip" "arm" {
  name                = "az-arm"
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  allocation_method   = "Static"
  sku                 = "Standard"
}

locals {
  # The free quota is 750 hours/month of each size plus two 64 GB P6 disks, i.e.
  # exactly one always-on VM per size.
  vms = {
    az-arm = {
      size = "Standard_B2pts_v2"
      sku  = "server-arm64"
      pip  = azurerm_public_ip.arm.id
      ip   = "10.63.0.10"
      # Tunnel endpoint to vyos-rtr: forwards between the VNet and WireGuard.
      forward = true
    }
    az-amd = {
      size    = "Standard_B2ats_v2"
      sku     = "server"
      pip     = null
      ip      = "10.63.0.11"
      forward = false
    }
  }
}

resource "azurerm_network_interface" "vm" {
  for_each              = local.vms
  name                  = each.key
  location              = azurerm_resource_group.this.location
  resource_group_name   = azurerm_resource_group.this.name
  ip_forwarding_enabled = each.value.forward

  ip_configuration {
    name                          = "primary"
    subnet_id                     = azurerm_subnet.this.id
    private_ip_address_allocation = "Static"
    private_ip_address            = each.value.ip
    public_ip_address_id          = each.value.pip
  }
}

# Unauthenticated endpoints; bao by hostname (its cert has DNS SANs only). Read on the
# operator's machine at plan time, since the VM cannot reach the LAN at first boot. One
# key per issuer, like openbao_ssh_ca_trust, so a CA rotation (switching the default
# issuer) does not lock agents and CI out of these VMs.
data "http" "ssh_ca" {
  for_each = toset(var.ssh_ca_issuers)
  url      = "https://bao.lab.ddupan.top:8200/v1/ssh-client-signer/issuer/${each.key}/public_key"

  lifecycle {
    postcondition {
      condition     = self.status_code == 200 && can(regex("^ssh-(rsa|ed25519|ecdsa)", self.response_body))
      error_message = "Bao did not return an SSH CA public key."
    }
  }
}

resource "azurerm_linux_virtual_machine" "vm" {
  for_each            = local.vms
  name                = each.key
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  size                = each.value.size
  # panxiao81 (NOPASSWD sudo), as on the Incus instances: it is a principal both
  # ci-converge and ci-host-deploy may already sign for, so CI needs no Bao change.
  admin_username        = "panxiao81"
  network_interface_ids = [azurerm_network_interface.vm[each.key].id]
  # No zone: this subscription is restricted from B2ats_v2 in every zone, but the
  # size is still available regionally.

  # Break-glass: the operator's key. Day-to-day access is Bao SSH CA certs (below).
  admin_ssh_key {
    username   = "panxiao81"
    public_key = var.ssh_public_key
  }

  # First access for agents and CI: trust Bao's SSH user CA from the first boot,
  # so nothing has to log in with the operator's key to set it up. Same path and
  # content as homelab_base's ssh_ca_trust, so Cinc takes it over without drift.
  # cloud-init applies this only at creation. No reload: on Ubuntu 24.04 sshd is
  # socket-activated and not running yet, so `systemctl reload ssh` fails (and marks
  # cloud-init as errored); the first sshd reads the files anyway.
  custom_data = base64encode(<<-EOT
    #cloud-config
    write_files:
      - path: /etc/ssh/openbao_user_ca.pub
        permissions: "0644"
        content: ${jsonencode(join("", [for i in var.ssh_ca_issuers : "${trimspace(data.http.ssh_ca[i].response_body)}\n"]))}
      - path: /etc/ssh/sshd_config.d/50-openbao-ca.conf
        permissions: "0644"
        content: "# Managed by Cinc (homelab_base)\nTrustedUserCAKeys /etc/ssh/openbao_user_ca.pub\n"
    EOT
  )

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "Premium_LRS"
    # The free disk is P6 (64 GB Premium SSD); a smaller image disk is still billed
    # as P6, so take the whole thing.
    disk_size_gb = 64
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "ubuntu-24_04-lts"
    sku       = each.value.sku
    version   = "latest"
  }

  # Boot diagnostics uses a storage account and is not free.

  lifecycle {
    # "latest" resolves at creation; a newer image must not force a rebuild. The CA
    # key is first-boot only (Cinc keeps it current), so a CA rotation must not
    # replace the VM either.
    ignore_changes = [source_image_reference, custom_data]
  }
}

# The free quota is 5 GB LRS hot blob plus 5 GB Files.
resource "azurerm_storage_account" "this" {
  # Globally unique, 3-24 lowercase alphanumerics.
  name                            = "ddupanhomelab"
  location                        = azurerm_resource_group.this.location
  resource_group_name             = azurerm_resource_group.this.name
  account_kind                    = "StorageV2"
  account_tier                    = "Standard"
  account_replication_type        = "LRS"
  access_tier                     = "Hot"
  min_tls_version                 = "TLS1_2"
  allow_nested_items_to_be_public = false
}

resource "azurerm_storage_container" "backup" {
  name               = "backup"
  storage_account_id = azurerm_storage_account.this.id
}

resource "azurerm_storage_share" "files" {
  name               = "files"
  storage_account_id = azurerm_storage_account.this.id
  # Hard cap at the free 5 GB so it cannot grow into billed capacity.
  quota = 5
}

# Home prefixes go to az-arm, which carries them over WireGuard to vyos-rtr (eBGP;
# infrastructure/azure/ansible). The same set VyOS exports to OCI.
resource "azurerm_route_table" "this" {
  name                = "homelab"
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name

  dynamic "route" {
    for_each = { lan = "192.168.10.0/24", sdn = "10.60.0.0/14" }
    content {
      name                   = route.key
      address_prefix         = route.value
      next_hop_type          = "VirtualAppliance"
      next_hop_in_ip_address = local.vms["az-arm"].ip
    }
  }
}

resource "azurerm_subnet_route_table_association" "this" {
  subnet_id      = azurerm_subnet.this.id
  route_table_id = azurerm_route_table.this.id
}

# Lab names for the VMs' private addresses, reached through vyos-rtr's wg43. Converge,
# monitoring and the SPIRE node cert (http-01 from Bao) all use these names.
resource "powerdns_record" "vm" {
  for_each = local.vms
  zone     = "lab.ddupan.top."
  name     = "${each.key}.lab.ddupan.top."
  type     = "A"
  ttl      = 300
  records  = [each.value.ip]
}
