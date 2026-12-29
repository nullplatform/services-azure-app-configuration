output "store_id" {
  description = "Azure resource id of the store"
  value       = azurerm_app_configuration.this.id
}

output "endpoint" {
  description = "Endpoint applications read the store from (https://<name>.azconfig.io)"
  value       = azurerm_app_configuration.this.endpoint
}

output "location" {
  description = "Azure region of the store"
  value       = azurerm_app_configuration.this.location
}
