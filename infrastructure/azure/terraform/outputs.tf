output "arm_public_ip" {
  value = azurerm_public_ip.arm.ip_address
}

output "private_ips" {
  value = { for k, v in local.vms : k => v.ip }
}

output "win_admin_password" {
  value     = random_password.win_admin.result
  sensitive = true
}
