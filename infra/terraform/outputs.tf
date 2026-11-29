output "website_url" {
  value = local.web_url
}

output "api_url" {
  value = local.api_url
}

output "resource_group" {
  value = azurerm_resource_group.main.name
}

output "container_app_name" {
  value = azurerm_container_app.api.name
}

output "postgres_server" {
  value = azurerm_postgresql_flexible_server.db.fqdn
}

output "azure_client_id" {
  description = "For the GitHub variable AZURE_CLIENT_ID"
  value       = var.github_repo == "" ? "" : azurerm_user_assigned_identity.github[0].client_id
}
