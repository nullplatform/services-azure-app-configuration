# The resource group is a prerequisite: this module only reads it. Each service instance
# owns one store. Key-values and feature flags are not managed here: the applications
# write and read them with their links.
data "azurerm_resource_group" "this" {
  name = var.resource_group_name
}

resource "azurerm_app_configuration" "this" {
  name                = var.store_name
  resource_group_name = data.azurerm_resource_group.this.name
  location            = var.location != "" ? var.location : data.azurerm_resource_group.this.location
  sku                 = var.sku

  # Microsoft Entra ID only: no access keys, so there is no connection string to hand
  # out or rotate. Links grant data roles to the scopes' managed identities.
  local_auth_enabled    = false
  public_network_access = var.public_network_access

  tags = merge(var.tags, {
    managed_by  = "nullplatform"
    service_id  = var.service_id
    environment = var.environment
  })
}
