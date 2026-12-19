output "tenant_id" {
  value = data.azuread_client_config.current.tenant_id
}

output "gitea_client_id" {
  value = azuread_application.gitea.client_id
}

output "gitea_client_secret" {
  value     = azuread_application_password.gitea.value
  sensitive = true
}

output "gitea_client_secret_expires_at" {
  description = "应急登录在此之前失效；之前 apply，并按 README 更新 OCI Vault 副本和 Gitea 登录源。"
  value       = azuread_application_password.gitea.end_date
}
