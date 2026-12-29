# Read only: a managed identity a scope published in its scope_identity, checked to
# exist, to be the identity the scope said it is, and to belong to the link's application
# and to the scopes that published it. Run with `tofu plan`: it creates nothing and keeps
# no state.
#
# Nothing here knows how scopes name their identities: the name and resource group come
# from the resource id the scope published. What ties the identity to the application
# and scope are the tags the scopes put on the identities they create: application_id, and
# scope_id, which only an identity of a single scope (IAM.IDENTITY scope) carries.

data "azurerm_user_assigned_identity" "this" {
  name                = var.identity_name
  resource_group_name = var.identity_resource_group_name

  lifecycle {
    # The identity at that resource id must be the one the scope published: an identity
    # deleted and created again under the same name has another principal id.
    postcondition {
      condition     = lower(self.principal_id) == lower(var.principal_id)
      error_message = "Managed identity ${var.identity_name} in ${var.identity_resource_group_name} has principal id ${self.principal_id}, not the published ${var.principal_id}."
    }

    # It is the identity of a single scope of the link's application: one that published it,
    # or with no scope ids given, any.
    postcondition {
      condition = (
        try(self.tags["application_id"], "") == var.application_id &&
        try(self.tags["scope_id"], "") != "" &&
        (length(var.scope_ids) == 0 || contains(var.scope_ids, try(self.tags["scope_id"], "")))
      )
      error_message = "Managed identity ${var.identity_name} does not carry the tags of application ${var.application_id} (application_id) and of the scopes that published it (scope_id: ${join(", ", var.scope_ids)})."
    }
  }
}

output "principal_id" {
  description = "Object id of the identity, as Azure holds it"
  value       = data.azurerm_user_assigned_identity.this.principal_id
}
