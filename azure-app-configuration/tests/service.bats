#!/usr/bin/env bats
# Tests of the service scripts (service_apply, service_delete): the store's name and plan,
# and what an update and a delete keep. np and tofu are stubbed (test_helper.bash).

load test_helper

SVC="5d1e7c2a-0000-0000-0000-000000000000"

setup() {
  helper_setup
  fixture "service-$SVC.json" '{"id":"'"$SVC"'","entity_nrn":"organization=1:account=2:namespace=3:application=10","dimensions":{"environment":"Production"},"attributes":{}}'
  fixture links.json '{"results":[]}'
}

@test "create: the store is named after the service and the default plan is standard" {
  fixture "service-$SVC.json" '{"id":"'"$SVC"'","dimensions":{"environment":"development"},"attributes":{}}'
  service_action create service_apply
  [ "$status" -eq 0 ]
  [ "$(deployment_vars apply .store_name)" = "settings-5d1e7c2a" ]
  [ "$(deployment_vars apply .sku)" = "standard" ]
  [ "$(deployment_vars apply .environment)" = "development" ]
  [ "$(jq -r '.attributes.endpoint' "$FIXTURES/service-patch.json")" = "https://settings-5d1e7c2a.azconfig.io" ]
}

@test "create: the plan follows the service's environment, case-insensitively" {
  export APPCONFIG_SKU_BY_ENVIRONMENT="development=developer, production=premium"
  service_action create service_apply
  [ "$status" -eq 0 ]
  [ "$(deployment_vars apply .sku)" = "premium" ]
}

@test "create: an environment not listed takes the default plan" {
  export APPCONFIG_SKU_BY_ENVIRONMENT="development=developer"
  export APPCONFIG_DEFAULT_SKU="free"
  service_action create service_apply
  [ "$status" -eq 0 ]
  [ "$(deployment_vars apply .sku)" = "free" ]
}

@test "create: an unknown plan is refused before tofu runs" {
  export APPCONFIG_SKU_BY_ENVIRONMENT="production=gold"
  service_action create service_apply
  [ "$status" -ne 0 ]
  [[ "$output" == *"must be free, developer, standard or premium"* ]]
  [ ! -f "$FIXTURES/tofu.log" ]
}

@test "create: public network access comes from the parameters" {
  service_action create service_apply '{"public_network_access":"Disabled"}'
  [ "$status" -eq 0 ]
  [ "$(deployment_vars apply .public_network_access)" = "Disabled" ]
}

@test "update: keeps the stored store and plan, and re-imports the store" {
  fixture "service-$SVC.json" '{"id":"'"$SVC"'","dimensions":{"environment":"production"},"attributes":{"store_name":"settings-5d1e7c2a","sku":"standard"}}'
  export APPCONFIG_SKU_BY_ENVIRONMENT="production=premium"
  service_action update service_apply '{"store_name":"someone-else","sku":"free"}'
  [ "$status" -eq 0 ]
  [ "$(deployment_vars apply .store_name)" = "settings-5d1e7c2a" ]
  [ "$(deployment_vars apply .sku)" = "standard" ]
  grep -qF "import azurerm_app_configuration.this /subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-example/providers/Microsoft.AppConfiguration/configurationStores/settings-5d1e7c2a" "$FIXTURES/tofu.log"
}

@test "delete: refused while applications are linked" {
  fixture "service-$SVC.json" '{"id":"'"$SVC"'","entity_nrn":"organization=1:account=2","dimensions":{},"attributes":{"store_name":"settings-5d1e7c2a","sku":"standard"}}'
  fixture links.json '{"results":[{"id":"link-1","status":"active","name":"app"}]}'
  service_action delete service_delete
  [ "$status" -ne 0 ]
  [[ "$output" == *"Unlink them before deleting the service"* ]]
  [ -z "$(grep -E '^destroy deployment' "$FIXTURES/tofu.log" 2>/dev/null)" ]
}

@test "delete: destroys the store when no application is linked" {
  fixture "service-$SVC.json" '{"id":"'"$SVC"'","entity_nrn":"organization=1:account=2","dimensions":{},"attributes":{"store_name":"settings-5d1e7c2a","sku":"standard"}}'
  service_action delete service_delete
  [ "$status" -eq 0 ]
  [ "$(deployment_vars destroy .store_name)" = "settings-5d1e7c2a" ]
}

@test "update: the store is always the service's own, whatever its attributes say" {
  fixture "service-$SVC.json" '{"id":"'"$SVC"'","dimensions":{"environment":"production"},"attributes":{"store_name":"other-store","sku":"standard"}}'
  service_action update service_apply
  [ "$status" -eq 0 ]
  [ "$(deployment_vars apply .store_name)" = "settings-5d1e7c2a" ]
  [ "$(jq -r '.store_name' "$FIXTURES/service-results.json")" = "settings-5d1e7c2a" ]
}
