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
# subscription.
provider "azurerm" {
  features {
    # Soft-deleted stores live at subscription level, where the worker has no rights.
    # Store names carry the service id, so a deleted store's name is never asked for
    # again: nothing to recover or purge.
    app_configuration {
      purge_soft_delete_on_destroy = false
      recover_soft_deleted         = false
    }
  }
  subscription_id                 = var.subscription_id
  resource_provider_registrations = "none"
}
