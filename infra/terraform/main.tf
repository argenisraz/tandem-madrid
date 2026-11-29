# Tandem Madrid: the three services plus what they need to talk to each other.
#   web -> Storage Account (static website)
#   api -> Container Apps (image from Docker Hub)
#   db  -> Azure Database for PostgreSQL Flexible Server

resource "random_string" "suffix" {
  length  = 5
  special = false
  upper   = false
}

# Generated here and stored only in the Terraform state (never committed) and in the Container App secret.
resource "random_password" "db" {
  length  = 32
  special = false
}

locals {
  suffix   = random_string.suffix.result
  db_user  = "tandemadmin"
  db_name  = "tandem"
  web_url  = trimsuffix(azurerm_storage_account.web.primary_web_endpoint, "/")
  db_url   = "postgresql://${local.db_user}:${random_password.db.result}@${azurerm_postgresql_flexible_server.db.fqdn}:5432/${local.db_name}?sslmode=require"
  api_url  = "https://${azurerm_container_app.api.ingress[0].fqdn}"
  web_root = "${path.module}/../../web"
}

resource "azurerm_resource_group" "main" {
  name     = "rg-${var.name}"
  location = var.location
}

# ---------- Database: managed Postgres, smallest tier, no high availability ----------
resource "azurerm_postgresql_flexible_server" "db" {
  name                          = "psql-${var.name}-${local.suffix}"
  resource_group_name           = azurerm_resource_group.main.name
  location                      = azurerm_resource_group.main.location
  version                       = "16"
  sku_name                      = "B_Standard_B1ms"
  storage_mb                    = 32768
  backup_retention_days         = 7
  administrator_login           = local.db_user
  administrator_password        = random_password.db.result
  public_network_access_enabled = true

  lifecycle {
    ignore_changes = [zone]
  }
}

resource "azurerm_postgresql_flexible_server_database" "tandem" {
  name      = local.db_name
  server_id = azurerm_postgresql_flexible_server.db.id
  charset   = "UTF8"
  collation = "en_US.utf8"
}

# 0.0.0.0 - 0.0.0.0 is Azure's "allow access from Azure services": not the whole internet.
resource "azurerm_postgresql_flexible_server_firewall_rule" "azure_services" {
  name             = "AllowAzureServices"
  server_id        = azurerm_postgresql_flexible_server.db.id
  start_ip_address = "0.0.0.0"
  end_ip_address   = "0.0.0.0"
}

# ---------- Frontend: static website on Blob Storage ----------
resource "azurerm_storage_account" "web" {
  name                     = "st${var.name}${local.suffix}"
  resource_group_name      = azurerm_resource_group.main.name
  location                 = azurerm_resource_group.main.location
  account_tier             = "Standard"
  account_replication_type = "LRS"
  min_tls_version          = "TLS1_2"
}

resource "azurerm_storage_account_static_website" "web" {
  storage_account_id = azurerm_storage_account.web.id
  index_document     = "index.html"
}

# ---------- API: Container Apps ----------
resource "azurerm_log_analytics_workspace" "logs" {
  name                = "log-${var.name}-${local.suffix}"
  resource_group_name = azurerm_resource_group.main.name
  location            = azurerm_resource_group.main.location
  sku                 = "PerGB2018"
  retention_in_days   = 30
}

resource "azurerm_container_app_environment" "env" {
  name                       = "cae-${var.name}"
  resource_group_name        = azurerm_resource_group.main.name
  location                   = azurerm_resource_group.main.location
  log_analytics_workspace_id = azurerm_log_analytics_workspace.logs.id
}

resource "azurerm_container_app" "api" {
  name                         = "${var.name}-api"
  resource_group_name          = azurerm_resource_group.main.name
  container_app_environment_id = azurerm_container_app_environment.env.id
  revision_mode                = "Single"

  secret {
    name  = "db-url"
    value = local.db_url
  }

  ingress {
    external_enabled = true
    target_port      = 8080
    transport        = "auto"
    traffic_weight {
      latest_revision = true
      percentage      = 100
    }
  }

  template {
    min_replicas = 0
    max_replicas = 2

    container {
      name   = "api"
      image  = "docker.io/${var.api_image}"
      cpu    = 0.25
      memory = "0.5Gi"

      env {
        name        = "DB_URL"
        secret_name = "db-url"
      }
      env {
        name  = "CORS_ORIGIN"
        value = local.web_url
      }
      env {
        name  = "APP_VERSION"
        value = var.app_version
      }

      liveness_probe {
        transport = "HTTP"
        port      = 8080
        path      = "/livez"
      }
      readiness_probe {
        transport = "HTTP"
        port      = 8080
        path      = "/readyz"
      }
    }
  }

  # After the first apply, GitHub Actions deploys new images; Terraform must not roll them back.
  lifecycle {
    ignore_changes = [template[0].container[0].image, template[0].container[0].env]
  }

  depends_on = [
    azurerm_postgresql_flexible_server_database.tandem,
    azurerm_postgresql_flexible_server_firewall_rule.azure_services,
  ]
}

# ---------- Upload the frontend, with config.js pointing at the API ----------
locals {
  static_files = {
    "index.html" = "text/html"
    "app.js"     = "application/javascript"
    "style.css"  = "text/css"
  }
}

resource "azurerm_storage_blob" "static" {
  for_each               = local.static_files
  name                   = each.key
  storage_account_name   = azurerm_storage_account.web.name
  storage_container_name = "$web"
  type                   = "Block"
  source                 = "${local.web_root}/${each.key}"
  content_type           = each.value
  content_md5            = filemd5("${local.web_root}/${each.key}")
  depends_on             = [azurerm_storage_account_static_website.web]
}

resource "azurerm_storage_blob" "config" {
  name                   = "config.js"
  storage_account_name   = azurerm_storage_account.web.name
  storage_container_name = "$web"
  type                   = "Block"
  content_type           = "application/javascript"
  source_content         = "window.APP_CONFIG = { apiUrl: \"${local.api_url}\" };\n"
  depends_on             = [azurerm_storage_account_static_website.web]
}
