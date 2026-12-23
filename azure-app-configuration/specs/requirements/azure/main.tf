################################################################################
# azure-app-configuration service — Azure permissions of the worker
#
# The worker creates, updates and deletes App Configuration stores in one
# resource group (control plane), so it never needs the data-plane roles
# itself. This module creates a custom role with exactly those rights, scoped
# to that resource group, and assigns it to the worker's identity there
# (created by identity.tf for workload identity, or given as principal_id);
# plus, when the OpenTofu state lives in Azure, Storage Blob Data Contributor on
# its container. Nothing at subscription level: the service does not register
# resource providers, and does not recover or purge soft-deleted stores.
#
# The caller configures the azurerm provider with an identity that can create
# role definitions and assignments on the resource group (Owner or User Access
# Administrator there).
################################################################################

locals {
  resource_group_name = element(split("/", var.stores_resource_group_id), length(split("/", var.stores_resource_group_id)) - 1)
  role_name           = coalesce(var.role_name, "nullplatform-app-configuration-${local.resource_group_name}")
}

resource "azurerm_role_definition" "app_configuration" {
  name        = local.role_name
  scope       = var.stores_resource_group_id
  description = "nullplatform azure-app-configuration service: manage App Configuration stores in resource group ${local.resource_group_name}."

  permissions {
    actions = [
      "Microsoft.Resources/subscriptions/resourceGroups/read",
      "Microsoft.AppConfiguration/configurationStores/read",
      "Microsoft.AppConfiguration/configurationStores/write",
      "Microsoft.AppConfiguration/configurationStores/delete",
      # The azurerm provider lists the store's keys when it reads it; with local
      # authentication off they do not sign anything in.
      "Microsoft.AppConfiguration/configurationStores/ListKeys/action",
    ]
    not_actions = []
  }

  assignable_scopes = [var.stores_resource_group_id]
}

resource "azurerm_role_assignment" "app_configuration" {
  scope              = var.stores_resource_group_id
  role_definition_id = azurerm_role_definition.app_configuration.role_definition_resource_id
  principal_id       = local.principal_id
  principal_type     = var.principal_type

  depends_on = [terraform_data.identity_choice]
}

resource "azurerm_role_assignment" "tfstate" {
  count = var.tfstate_container_id == null ? 0 : 1

  scope                = var.tfstate_container_id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = local.principal_id
  principal_type       = var.principal_type

  depends_on = [terraform_data.identity_choice]
}

# Links.
#
# The worker reads each managed identity a scope published (that it exists, with the
# published principal id and tags) before granting it anything.
resource "azurerm_role_assignment" "app_identities" {
  scope                = var.app_identities_resource_group_id
  role_definition_name = "Reader"
  principal_id         = local.principal_id
  principal_type       = var.principal_type

  depends_on = [terraform_data.identity_choice]
}

# ...and grants those identities the App Configuration data roles on the stores of the
# resource group. Role Based Access Control Administrator, under a condition: the worker
# can only create and delete assignments of App Configuration Data Reader and Data Owner,
# to service principals (managed identities), so it can never hand out another role, nor
# grant a role to a user or a group.
locals {
  appconfig_data_role_ids = join(", ", [
    "516239f1-63e1-4d78-a4de-a74fb236a071", # App Configuration Data Reader
    "5ae67dd6-50cb-40e7-96ff-dc2bfa4b606b", # App Configuration Data Owner
  ])
}

resource "azurerm_role_assignment" "data_roles" {
  scope                = var.stores_resource_group_id
  role_definition_name = "Role Based Access Control Administrator"
  principal_id         = local.principal_id
  principal_type       = var.principal_type
  description          = "nullplatform azure-app-configuration: App Configuration data roles for the identities of linked scopes"
  condition_version    = "2.0"
  condition            = <<-EOT
    (
     (
      !(ActionMatches{'Microsoft.Authorization/roleAssignments/write'})
     )
     OR
     (
      @Request[Microsoft.Authorization/roleAssignments:RoleDefinitionId] ForAnyOfAnyValues:GuidEquals {${local.appconfig_data_role_ids}}
      AND
      @Request[Microsoft.Authorization/roleAssignments:PrincipalType] ForAnyOfAnyValues:StringEqualsIgnoreCase {'ServicePrincipal'}
     )
    )
    AND
    (
     (
      !(ActionMatches{'Microsoft.Authorization/roleAssignments/delete'})
     )
     OR
     (
      @Resource[Microsoft.Authorization/roleAssignments:RoleDefinitionId] ForAnyOfAnyValues:GuidEquals {${local.appconfig_data_role_ids}}
      AND
      @Resource[Microsoft.Authorization/roleAssignments:PrincipalType] ForAnyOfAnyValues:StringEqualsIgnoreCase {'ServicePrincipal'}
     )
    )
  EOT

  depends_on = [terraform_data.identity_choice]
}
