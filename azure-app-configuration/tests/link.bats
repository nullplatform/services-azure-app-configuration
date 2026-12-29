#!/usr/bin/env bats
# Tests of the link scripts (link_apply, link_delete) and lib/identity: which scopes a link
# covers, which role it grants and revokes. np and tofu are stubbed (test_helper.bash);
# nothing reaches nullplatform or Azure.

load test_helper

P1="aaaaaaaa-0000-0000-0000-000000000001"
P2="aaaaaaaa-0000-0000-0000-000000000002"
P3="aaaaaaaa-0000-0000-0000-000000000003"
P4="aaaaaaaa-0000-0000-0000-000000000004"
STORE_ID="/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-example/providers/Microsoft.AppConfiguration/configurationStores/store-example"

setup() {
  helper_setup
  fixture service-store.json '{"id":"svc-1","entity_nrn":"organization=1:account=2:namespace=3:application=99","dimensions":{"environment":"development"},"attributes":{"store_name":"store-example","sku":"standard"}}'
  # Scopes of application 10, each with an identity of its own (IAM.IDENTITY scope): two in
  # development, one in production, one deleted, and one that publishes no identity.
  fixture scopes.json "{\"results\":[
    $(scope 101 development inst-101),
    $(scope 102 Development inst-102),
    $(scope 103 production inst-103),
    $(scope 104 development inst-104 deleted),
    $(scope 105 development inst-105)]}"
  fixture service-inst-101.json "$(scope_service np-scope-101 "$P1" 101)"
  fixture service-inst-102.json "$(scope_service np-scope-102 "$P4" 102)"
  fixture service-inst-103.json "$(scope_service np-scope-103 "$P3" 103)"
  fixture service-inst-104.json "$(scope_service np-scope-104 "$P2" 104)"
  fixture service-inst-105.json '{"attributes":{}}'
  for id in 101 102 103 104 105; do
    fixture "scope-$id.json" "$(jq -c --arg id "$id" '.results[] | select((.id | tostring) == $id)' "$FIXTURES/scopes.json")"
  done
}

@test "link to dimensions: Data Reader to the identities of the matching scopes, case-insensitively" {
  link_fixture '{"environment":"development"}'
  run_action create link_apply
  [ "$status" -eq 0 ]
  [ "$(granted)" = "$P1 reader,$P4 reader" ]
  [ "$(patched '.appconfig_identities | map(.principal_id) | join(",")')" = "$P1,$P4" ]
  [[ "$output" == *"scope 105 publishes no Azure managed identity"* ]]
}

@test "link to dimensions: deleted scopes are left out" {
  link_fixture '{"environment":"development"}'
  run_action create link_apply
  [ "$status" -eq 0 ]
  [[ "$(granted)" != *"$P2"* ]]
}

@test "link without dimensions covers every scope of the application" {
  link_fixture '{}'
  run_action create link_apply
  [ "$status" -eq 0 ]
  [ "$(granted)" = "$P1 reader,$P3 reader,$P4 reader" ]
}

@test "read_write grants Data Owner" {
  LINK_ACCESS=read_write
  link_fixture '{}' 103
  run_action create link_apply
  [ "$status" -eq 0 ]
  [ "$(granted)" = "$P3 owner" ]
  [ "$(patched '.access')" = "read_write" ]
}

@test "an unknown access is refused" {
  LINK_ACCESS=admin
  link_fixture '{}' 103
  run_action create link_apply
  [ "$status" -ne 0 ]
  [[ "$output" == *"access must be read or read_write"* ]]
  [ -z "$(granted)" ]
}

@test "the link exports the endpoint and the store, and no secret" {
  link_fixture '{}' 103
  run_action create link_apply
  [ "$status" -eq 0 ]
  [ "$(patched '.appconfig_endpoint')" = "https://store-example.azconfig.io" ]
  [ "$(patched '.appconfig_store_name')" = "store-example" ]
  [ "$(patched 'keys | join(",")')" = "access,appconfig_endpoint,appconfig_identities,appconfig_store_name" ]
}

@test "an identity several scopes share (IAM.IDENTITY application) is refused, and nothing is granted" {
  fixture service-inst-102.json "$(scope_service np-scope-101 "$P1" 102)"
  link_fixture '{"environment":"development"}'
  run_action create link_apply
  [ "$status" -ne 0 ]
  [[ "$output" == *"need an identity per scope"* ]]
  [ -z "$(granted)" ]
}

@test "link to a scope: only that scope" {
  link_fixture '{}' 103
  run_action create link_apply
  [ "$status" -eq 0 ]
  [ "$(granted)" = "$P3 reader" ]
}

@test "link to a scope of another application fails" {
  fixture scope-103.json '{"id":103,"application_id":11,"nrn":"organization=1:account=2:namespace=3:application=11:scope=103","instance_id":"inst-103"}'
  link_fixture '{}' 103
  run_action create link_apply
  [ "$status" -ne 0 ]
  [[ "$output" == *"belongs to application '11', not 10"* ]]
  [ -z "$(granted)" ]
}

@test "the role assignment is imported under the name the access module derives" {
  link_fixture '{"environment":"development"}' "" '{"access":"read"}'
  run_action update link_apply
  [ "$status" -eq 0 ]
  grep -qF "import azurerm_role_assignment.this $STORE_ID/providers/Microsoft.Authorization/roleAssignments/6b5fdb0e-707e-566d-bc72-e862c8dd5eaa" "$FIXTURES/tofu.log"
}

@test "no covered scope with an identity: nothing granted, the link does not fail" {
  link_fixture '{}' 105
  run_action create link_apply
  [ "$status" -eq 0 ]
  [ -z "$(granted)" ]
  [[ "$output" == *"covers no scope that publishes an Azure managed identity"* ]]
}

@test "a published identity missing in Azure fails the link" {
  touch "$FIXTURES/missing-np-scope-103"
  link_fixture '{}' 103
  run_action create link_apply
  [ "$status" -ne 0 ]
  [[ "$output" == *"does not exist in Azure"* ]]
  [ -z "$(granted)" ]
}

@test "a published identity with another principal id in Azure fails the link" {
  touch "$FIXTURES/mismatch-np-scope-103"
  link_fixture '{}' 103
  run_action create link_apply
  [ "$status" -ne 0 ]
  [[ "$output" == *"does not have the published principal id"* ]]
  [ -z "$(granted)" ]
}

@test "an identity not tagged as its scope's own (no scope_id, or another application or scope) is refused" {
  touch "$FIXTURES/foreign-np-scope-103"
  link_fixture '{}' 103
  run_action create link_apply
  [ "$status" -ne 0 ]
  [[ "$output" == *"is not tagged as the identity of a single scope of application 10"* ]]
  [ -z "$(granted)" ]
}

@test "a scope_identity read from a service that is not the scope's own is refused" {
  fixture service-inst-103.json "$(scope_service np-scope-103 "$P3" 999)"
  link_fixture '{}' 103
  run_action create link_apply
  [ "$status" -ne 0 ]
  [[ "$output" == *"not to the scope"* ]]
  [ -z "$(granted)" ]
}

@test "an identity outside the resource group of the scopes' identities is refused" {
  fixture service-inst-103.json "$(scope_service np-scope-103 "$P3" 103 | jq -c '.attributes.scope_identity.resource_id |= sub("rg-identities"; "rg-other")')"
  link_fixture '{}' 103
  run_action create link_apply
  [ "$status" -ne 0 ]
  [[ "$output" == *"not in the resource group of the scopes' identities"* ]]
  [ -z "$(granted)" ]
}

@test "a link needs the resource group of the scopes' identities" {
  unset APPCONFIG_APP_IDENTITY_RESOURCE_GROUP
  link_fixture '{}' 103
  run_action create link_apply
  [ "$status" -ne 0 ]
  [[ "$output" == *"APPCONFIG_APP_IDENTITY_RESOURCE_GROUP"* ]]
}

@test "a link waits for the store" {
  fixture service-store.json '{"id":"svc-1","dimensions":{"environment":"development"},"attributes":{}}'
  link_fixture '{}' 103
  run_action create link_apply
  [ "$status" -ne 0 ]
  [[ "$output" == *"has no store yet"* ]]
}

@test "the attributes are also the action's results, so the action's parameters do not replace them" {
  link_fixture '{}' 103
  run_action create link_apply
  [ "$status" -eq 0 ]
  [ "$(cat "$FIXTURES/action-id")" = "action-1" ]
  [ "$(action_results '.appconfig_identities | map(.principal_id) | join(",")')" = "$P3" ]
}

@test "link-update revokes the role of what the link no longer covers" {
  link_fixture '{"environment":"production"}' "" "{\"access\":\"read\",\"appconfig_identities\":[$(stored np-scope-101 "$P1")]}"
  run_action update link_apply
  [ "$status" -eq 0 ]
  [ "$(granted)" = "$P3 reader" ]
  [ "$(revoked)" = "$P1 reader" ]
}

@test "link-update keeps the access of the create: a parameter cannot change the role" {
  link_fixture '{}' 103 "{\"access\":\"read\",\"appconfig_identities\":[$(stored np-scope-103 "$P3")]}"
  LINK_ACCESS=read_write
  run_action update link_apply
  [ "$status" -eq 0 ]
  [ "$(granted)" = "$P3 reader" ]
  [ -z "$(revoked)" ]
  [ "$(patched '.access')" = "read" ]
}

@test "link-update does not revoke a stored identity of another application" {
  touch "$FIXTURES/foreign-np-other"
  link_fixture '{}' 103 "{\"access\":\"read\",\"appconfig_identities\":[$(stored np-other "$P2")]}"
  run_action update link_apply
  [ "$status" -eq 0 ]
  [ "$(granted)" = "$P3 reader" ]
  [ -z "$(revoked)" ]
  [[ "$output" == *"is not an identity of application 10"* ]]
}

@test "unlink revokes both roles of what the link covers and what it stored" {
  link_fixture '{}' 103 "{\"access\":\"read\",\"appconfig_identities\":[$(stored np-scope-101 "$P1")]}"
  run_action delete link_delete
  [ "$status" -eq 0 ]
  [ "$(revoked)" = "$P1 owner,$P1 reader,$P3 owner,$P3 reader" ]
}

@test "unlink without the resource group setting: no link could grant, nothing to revoke" {
  unset APPCONFIG_APP_IDENTITY_RESOURCE_GROUP
  link_fixture '{}' 103 "{\"access\":\"read\",\"appconfig_identities\":[$(stored np-scope-103 "$P3")]}"
  run_action delete link_delete
  [ "$status" -eq 0 ]
  [ -z "$(revoked)" ]
}

@test "unlink does not revoke a stored identity of another application" {
  touch "$FIXTURES/foreign-np-other"
  link_fixture '{}' 105 "{\"access\":\"read\",\"appconfig_identities\":[$(stored np-other "$P2")]}"
  run_action delete link_delete
  [ "$status" -eq 0 ]
  [ -z "$(revoked)" ]
  [[ "$output" == *"is not an identity of application 10"* ]]
}

@test "unlink does not revoke a stored identity outside the resource group of the scopes' identities" {
  local mine
  mine=$(jq -nc --argjson id "$(stored np-other "$P2" | jq -c '.resource_id |= sub("rg-identities"; "rg-other")')" '{access: "read", appconfig_identities: [$id]}')
  link_fixture '{}' 105 "$mine"
  run_action delete link_delete
  [ "$status" -eq 0 ]
  [ -z "$(revoked)" ]
  [[ "$output" == *"is not a managed identity of the scopes' resource group"* ]]
}

@test "unlink leaves an identity that no longer exists in Azure: its principal cannot be verified" {
  touch "$FIXTURES/missing-np-scope-103"
  link_fixture '{}' 103 '{"access":"read"}'
  run_action delete link_delete
  [ "$status" -eq 0 ]
  [ -z "$(revoked)" ]
  [[ "$output" == *"no longer exists"* ]]
}
