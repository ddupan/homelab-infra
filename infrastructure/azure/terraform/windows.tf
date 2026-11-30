# Windows Server 2025 Core on B2ats v2 (x86: Azure has no Windows Server for ARM).
# Windows hours are their own 750 h/month free meter, but both free P6 disks are
# taken by the Linux VMs, so this disk is billed: StandardSSD 32 GB (E4), ~$2.4/month.
# 1 GiB RAM: Core only; Desktop Experience would not be usable.
resource "azurerm_network_interface" "win" {
  name                = "az-win"
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name

  ip_configuration {
    name                          = "primary"
    subnet_id                     = azurerm_subnet.this.id
    private_ip_address_allocation = "Static"
    private_ip_address            = "10.0.1.12"
  }
}

# Local administrator. Lives in state (S3, LAN-only); copied to Bao
# kv/infra/azure/az-win after the first apply.
resource "random_password" "win_admin" {
  length      = 24
  min_upper   = 2
  min_lower   = 2
  min_numeric = 2
  min_special = 2
}

resource "azurerm_windows_virtual_machine" "win" {
  name                  = "az-win"
  location              = azurerm_resource_group.this.location
  resource_group_name   = azurerm_resource_group.this.name
  size                  = "Standard_B2ats_v2"
  admin_username        = "azadmin"
  admin_password        = random_password.win_admin.result
  network_interface_ids = [azurerm_network_interface.win.id]

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "StandardSSD_LRS"
    disk_size_gb         = 32
  }

  source_image_reference {
    publisher = "MicrosoftWindowsServer"
    offer     = "WindowsServer"
    sku       = "2025-datacenter-core-smalldisk-g2"
    version   = "latest"
  }

  lifecycle {
    ignore_changes = [source_image_reference]
  }
}
