# Entra ID access of one scope identity to the service's store: one Azure role assignment
# of a data role (App Configuration Data Reader for read, Data Owner for read_write) on the
# store, never on its resource group. An identity holds a role once, so this state is per
# identity and role, not per link. The principal id is the one a scope published, checked
# in Azure by the identity module before it is granted.
#
# The assignment's name is derived from the store, the principal and the role, so an
# action that lost its state finds the assignment again (lib/identity computes the same
# name to import it).

locals {
  role_definition_ids = {
    reader = "516239f1-63e1-4d78-a4de-a74fb236a071" # App Configuration Data Reader
    owner  = "5ae67dd6-50cb-40e7-96ff-dc2bfa4b606b" # App Configuration Data Owner
  }
  role_definition_id = local.role_definition_ids[var.role]
  assignment_name    = uuidv5("url", "${lower(var.store_id)}|${lower(var.principal_id)}|${local.role_definition_id}")
}

resource "azurerm_role_assignment" "this" {
  name               = local.assignment_name
  scope              = var.store_id
  role_definition_id = "/subscriptions/${var.subscription_id}/providers/Microsoft.Authorization/roleDefinitions/${local.role_definition_id}"
  principal_id       = var.principal_id
  # Lets Azure assign an identity created moments before, and is what the worker's
  # role assignment condition allows.
  principal_type = "ServicePrincipal"
  description    = "nullplatform azure-app-configuration link"
}
