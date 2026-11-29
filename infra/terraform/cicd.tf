# Identity used by GitHub Actions to deploy, with no password: Azure trusts GitHub's OIDC token
# for pushes to main of this repo only, and the identity can only touch this resource group.
resource "azurerm_user_assigned_identity" "github" {
  count               = var.github_repo == "" ? 0 : 1
  name                = "id-github-deploy"
  resource_group_name = azurerm_resource_group.main.name
  location            = azurerm_resource_group.main.location
}

resource "azurerm_federated_identity_credential" "github_main" {
  count               = var.github_repo == "" ? 0 : 1
  name                = "github-main"
  resource_group_name = azurerm_resource_group.main.name
  parent_id           = azurerm_user_assigned_identity.github[0].id
  issuer              = "https://token.actions.githubusercontent.com"
  audience            = ["api://AzureADTokenExchange"]
  subject             = "repo:${var.github_repo}:ref:refs/heads/main"
}

resource "azurerm_role_assignment" "github_rg" {
  count                = var.github_repo == "" ? 0 : 1
  scope                = azurerm_resource_group.main.id
  role_definition_name = "Contributor"
  principal_id         = azurerm_user_assigned_identity.github[0].principal_id
  principal_type       = "ServicePrincipal"
}
