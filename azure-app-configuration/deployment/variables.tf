variable "subscription_id" {
  description = "Azure subscription of the store"
  type        = string
}

variable "resource_group_name" {
  description = "Existing resource group the store is created in"
  type        = string
}

variable "location" {
  description = "Azure region of the store. Empty uses the resource group's"
  type        = string
  default     = ""
}

variable "store_name" {
  description = "Name of the store, unique in Azure: 5 to 50 letters, digits and dashes"
  type        = string

  validation {
    condition     = can(regex("^[a-zA-Z0-9][a-zA-Z0-9-]{3,48}[a-zA-Z0-9]$", var.store_name)) && !strcontains(var.store_name, "--")
    error_message = "store_name must be 5 to 50 letters, digits and single dashes, starting and ending with a letter or digit."
  }
}

variable "sku" {
  description = "Plan of the store: free, developer, standard or premium"
  type        = string

  validation {
    condition     = contains(["free", "developer", "standard", "premium"], var.sku)
    error_message = "sku must be free, developer, standard or premium."
  }
}

variable "public_network_access" {
  description = "Whether the store is reachable from public networks: Enabled or Disabled"
  type        = string
  default     = "Enabled"

  validation {
    condition     = contains(["Enabled", "Disabled"], var.public_network_access)
    error_message = "public_network_access must be Enabled or Disabled."
  }
}

variable "service_id" {
  description = "nullplatform service id, tagged on the store"
  type        = string
}

variable "environment" {
  description = "Environment of the service, tagged on the store"
  type        = string
  default     = ""
}

variable "tags" {
  description = "Extra tags of the store"
  type        = map(string)
  default     = {}
}
