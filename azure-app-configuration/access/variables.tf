variable "subscription_id" {
  description = "Azure subscription of the store"
  type        = string
}

variable "store_id" {
  description = "Resource id of the service's App Configuration store"
  type        = string

  validation {
    condition     = can(regex("(?i)^/subscriptions/[0-9a-f-]{36}/resourceGroups/[^/]+/providers/Microsoft\\.AppConfiguration/configurationStores/[^/]+$", var.store_id))
    error_message = "store_id must be an App Configuration store resource id (.../providers/Microsoft.AppConfiguration/configurationStores/<name>)."
  }
}

variable "principal_id" {
  description = "Object id of the managed identity, as its scope published it"
  type        = string

  validation {
    condition     = can(regex("^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$", var.principal_id))
    error_message = "principal_id must be an object id (a UUID)."
  }
}

variable "role" {
  description = "reader (App Configuration Data Reader) or owner (App Configuration Data Owner)"
  type        = string

  validation {
    condition     = contains(["reader", "owner"], var.role)
    error_message = "role must be reader or owner."
  }
}
