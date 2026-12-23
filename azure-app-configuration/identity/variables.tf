variable "subscription_id" {
  description = "Azure subscription of the managed identity, from its published resource id"
  type        = string
}

variable "identity_name" {
  description = "Name of the managed identity, from its published resource id"
  type        = string
}

variable "identity_resource_group_name" {
  description = "Resource group of the managed identity, from its published resource id"
  type        = string
}

variable "principal_id" {
  description = "Object id the scope published for the identity; Azure's must be the same"
  type        = string

  validation {
    condition     = can(regex("^[0-9a-fA-F-]{36}$", var.principal_id))
    error_message = "principal_id must be an object id (a UUID)."
  }
}

variable "application_id" {
  description = "Application of the link: the identity must carry it in its application_id tag"
  type        = string

  validation {
    condition     = can(regex("^[0-9]+$", var.application_id))
    error_message = "application_id must be a numeric application id."
  }
}

variable "scope_ids" {
  description = "Scopes that published the identity: its scope_id tag must be one of them. Empty accepts any scope of the application (an unlink)"
  type        = list(string)

  validation {
    condition     = alltrue([for s in var.scope_ids : can(regex("^[0-9]+$", s))])
    error_message = "scope_ids must list numeric scope ids."
  }
}
