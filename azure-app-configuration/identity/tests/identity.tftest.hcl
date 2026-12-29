mock_provider "azurerm" {
  mock_data "azurerm_user_assigned_identity" {
    defaults = {
      principal_id = "aaaaaaaa-2222-2222-2222-222222222222"
      tags         = { application_id = "10", scope_id = "101" }
    }
  }
}

variables {
  subscription_id              = "00000000-0000-0000-0000-000000000000"
  identity_name                = "example-identity"
  identity_resource_group_name = "rg-example"
  principal_id                 = "aaaaaaaa-2222-2222-2222-222222222222"
  application_id               = "10"
  scope_ids                    = ["101"]
}

run "reads_the_published_identity" {
  command = plan
  assert {
    condition     = output.principal_id == "aaaaaaaa-2222-2222-2222-222222222222"
    error_message = "principal_id: ${output.principal_id}"
  }
  assert {
    condition     = data.azurerm_user_assigned_identity.this.name == "example-identity" && data.azurerm_user_assigned_identity.this.resource_group_name == "rg-example"
    error_message = "looks up the identity by the name and resource group of its resource id"
  }
}

run "compares_the_principal_id_case_insensitively" {
  command = plan
  variables {
    principal_id = "AAAAAAAA-2222-2222-2222-222222222222"
  }
  assert {
    condition     = output.principal_id == "aaaaaaaa-2222-2222-2222-222222222222"
    error_message = "principal_id: ${output.principal_id}"
  }
}

run "refuses_an_identity_with_another_principal_id" {
  command = plan
  variables {
    principal_id = "33333333-3333-3333-3333-333333333333"
  }
  expect_failures = [data.azurerm_user_assigned_identity.this]
}

run "refuses_a_value_that_is_not_an_object_id" {
  command = plan
  variables {
    principal_id = "not-an-id"
  }
  expect_failures = [var.principal_id]
}

run "refuses_an_identity_shared_by_the_application_without_scope_id" {
  command = plan
  override_data {
    target = data.azurerm_user_assigned_identity.this
    values = {
      principal_id = "aaaaaaaa-2222-2222-2222-222222222222"
      tags         = { application_id = "10", environment = "development" }
    }
  }
  variables {
    scope_ids = ["101", "102"]
  }
  expect_failures = [data.azurerm_user_assigned_identity.this]
}

run "refuses_an_identity_of_another_application" {
  command = plan
  variables {
    application_id = "11"
  }
  expect_failures = [data.azurerm_user_assigned_identity.this]
}

run "refuses_an_identity_of_another_scope" {
  command = plan
  variables {
    scope_ids = ["102"]
  }
  expect_failures = [data.azurerm_user_assigned_identity.this]
}

run "refuses_an_identity_without_tags" {
  command = plan
  override_data {
    target = data.azurerm_user_assigned_identity.this
    values = {
      principal_id = "aaaaaaaa-2222-2222-2222-222222222222"
      tags         = {}
    }
  }
  expect_failures = [data.azurerm_user_assigned_identity.this]
}

# An unlink checks the application alone: any scope of it.
run "no_scopes_checks_the_application_alone" {
  command = plan
  variables {
    scope_ids = []
  }
}

run "no_scopes_still_refuses_another_application" {
  command = plan
  variables {
    scope_ids      = []
    application_id = "11"
  }
  expect_failures = [data.azurerm_user_assigned_identity.this]
}

run "no_scopes_still_refuses_an_identity_without_scope_id" {
  command = plan
  override_data {
    target = data.azurerm_user_assigned_identity.this
    values = {
      principal_id = "aaaaaaaa-2222-2222-2222-222222222222"
      tags         = { application_id = "10" }
    }
  }
  variables {
    scope_ids = []
  }
  expect_failures = [data.azurerm_user_assigned_identity.this]
}
