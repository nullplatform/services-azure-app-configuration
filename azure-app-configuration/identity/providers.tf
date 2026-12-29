terraform {
  required_version = ">= 1.6"
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
  }
}

# Credentials come from the ARM_* environment of the worker. Resource providers are not
# registered from here: the identity only needs rights on the resource group, not on the
# subscription, so Microsoft.ManagedIdentity must already be registered there.
provider "azurerm" {
  features {}
  subscription_id                 = var.subscription_id
  resource_provider_registrations = "none"
}
