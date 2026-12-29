mock_provider "azurerm" {}

variables {
  subscription_id = "00000000-0000-0000-0000-000000000000"
  store_id        = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-example/providers/Microsoft.AppConfiguration/configurationStores/store-example"
  principal_id    = "AAAAAAAA-0000-0000-0000-000000000001"
}

# lib/identity computes the same name to import the assignment (tests/link_entra_id.bats).
run "reader_on_the_store" {
  command = plan
  variables {
    role = "reader"
  }
  assert {
    condition     = azurerm_role_assignment.this.name == "6b5fdb0e-707e-566d-bc72-e862c8dd5eaa"
    error_message = "name: ${azurerm_role_assignment.this.name}"
  }
  assert {
    condition     = azurerm_role_assignment.this.scope == var.store_id && endswith(azurerm_role_assignment.this.role_definition_id, "/516239f1-63e1-4d78-a4de-a74fb236a071")
    error_message = "App Configuration Data Reader on the store"
  }
  assert {
    condition     = azurerm_role_assignment.this.principal_type == "ServicePrincipal"
    error_message = "the worker's condition only allows service principals"
  }
}

run "owner_has_its_own_assignment" {
  command = plan
  variables {
    role = "owner"
  }
  assert {
    condition     = endswith(azurerm_role_assignment.this.role_definition_id, "/5ae67dd6-50cb-40e7-96ff-dc2bfa4b606b") && azurerm_role_assignment.this.name != "6b5fdb0e-707e-566d-bc72-e862c8dd5eaa"
    error_message = "App Configuration Data Owner, under another name"
  }
}

run "unknown_role_is_refused" {
  command = plan
  variables {
    role = "contributor"
  }
  expect_failures = [var.role]
}
