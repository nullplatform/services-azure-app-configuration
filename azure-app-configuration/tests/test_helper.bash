# Shared by the bats tests: a copy of the service under BATS_TEST_TMPDIR, with np and tofu
# stubbed. np answers from JSON files in $FIXTURES; tofu records in $FIXTURES/tofu.log the
# role grants (apply) and revokes (destroy) of the access module as "<principal> <role>",
# the runs of the deployment module with its variables, and the imports; it fails the identity lookup of
# <name> when $FIXTURES/missing-<name>, $FIXTURES/mismatch-<name> (another principal) or
# $FIXTURES/foreign-<name> (tags of another application or scope) exists.

helper_setup() {
  export SERVICE_PATH="$BATS_TEST_TMPDIR/service"
  export FIXTURES="$BATS_TEST_TMPDIR/fixtures"
  local src="$BATS_TEST_DIRNAME/.."
  mkdir -p "$SERVICE_PATH" "$FIXTURES" "$BATS_TEST_TMPDIR/bin"
  cp -R "$src/scripts" "$src/identity" "$src/access" "$src/deployment" "$src/values.yaml" "$SERVICE_PATH/"
  rm -rf "$SERVICE_PATH"/{identity,access,deployment}/.terraform

  cat >"$BATS_TEST_TMPDIR/bin/np" <<'STUB'
#!/bin/bash
args="$*" id="" body="" results="" link_action=""
while [ $# -gt 0 ]; do
  case "$1" in
    --id) id="$2"; shift ;;
    --body) body="$2"; shift ;;
    --results) results="$2"; shift ;;
    --link-action-id) link_action="$2"; shift ;;
  esac
  shift
done
answer() { [ -f "$FIXTURES/$1" ] && cat "$FIXTURES/$1" || { echo "not found: $1" >&2; exit 1; }; }
case "$args" in
  "link read"*) answer link.json ;;
  "link list"*) answer links.json ;;
  "link patch"*) printf '%s' "$body" >"$FIXTURES/patch.json" ;;
  "service action update"*) printf '%s' "$results" >"$FIXTURES/service-results.json" ;;
  "service patch"*) printf '%s' "$body" >"$FIXTURES/service-patch.json" ;;
  "link action update"*)
    printf '%s' "$link_action" >"$FIXTURES/action-id"
    printf '%s' "$results" >"$FIXTURES/results.json" ;;
  "scope read"*) answer "scope-$id.json" ;;
  "scope list"*) answer scopes.json ;;
  "service read"*) if [ "$id" = "svc-1" ]; then answer service-store.json; else answer "service-$id.json"; fi ;;
  *) echo "unexpected np $args" >&2; exit 1 ;;
esac
STUB
  cat >"$BATS_TEST_TMPDIR/bin/tofu" <<'STUB'
#!/bin/bash
dir=""
for a in "$@"; do
  case "$a" in -chdir=*) dir="${a#-chdir=}" ;; esac
done
vars="$dir/terraform.tfvars.json"
module=$(basename "$dir")
case "${2:-}" in
  plan)
    if [ "$module" = identity ]; then
      name=$(jq -r .identity_name "$vars")
      if [ -f "$FIXTURES/missing-$name" ]; then echo "Error: identity was not found" >&2; exit 1; fi
      if [ -f "$FIXTURES/mismatch-$name" ]; then echo "Error: Resource postcondition failed" >&2; exit 1; fi
      if [ -f "$FIXTURES/foreign-$name" ]; then echo "Error: Resource postcondition failed: Managed identity $name does not carry the tags" >&2; exit 1; fi
    fi ;;
  show) echo '{}' ;;
  import) echo "import ${*: -2:1} ${*: -1}" >>"$FIXTURES/tofu.log" ;;
  apply | destroy)
    if [ "$module" = access ]; then
      echo "$2 $(jq -r '"\(.principal_id) \(.role)"' "$vars")" >>"$FIXTURES/tofu.log"
    else
      echo "$2 $module $(jq -c . "$vars")" >>"$FIXTURES/tofu.log"
    fi ;;
  output)
    case "${4:-}" in
      endpoint) jq -r '"https://\(.store_name).azconfig.io"' "$vars" ;;
      location) echo eastus2 ;;
    esac ;;
esac
exit 0
STUB
  chmod +x "$BATS_TEST_TMPDIR/bin/np" "$BATS_TEST_TMPDIR/bin/tofu"
  export PATH="$BATS_TEST_TMPDIR/bin:$PATH"

  export ARM_CLIENT_ID="00000000-0000-0000-0000-000000000001"
  export ARM_CLIENT_SECRET="REDACTED"
  export ARM_TENANT_ID="00000000-0000-0000-0000-000000000002"
  export ARM_SUBSCRIPTION_ID="00000000-0000-0000-0000-000000000000"
  export APPCONFIG_RESOURCE_GROUP="rg-example"
  export APPCONFIG_APP_IDENTITY_RESOURCE_GROUP="rg-identities"
  unset APPCONFIG_SKU_BY_ENVIRONMENT APPCONFIG_DEFAULT_SKU APPCONFIG_LOCATION APPCONFIG_ENVIRONMENT_DIMENSION AZURE_FEDERATED_TOKEN_FILE AZURE_TFSTATE_STORAGE_ACCOUNT AZURE_TFSTATE_CONTAINER
}

fixture() { # <file> <json>
  printf '%s' "$2" >"$FIXTURES/$1"
}

resource_id() { # <identity name>
  printf '/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-identities/providers/Microsoft.ManagedIdentity/userAssignedIdentities/%s' "$1"
}

scope() { # <id> <environment> <instance id> [status] [application id]
  jq -nc --argjson id "$1" --arg env "$2" --arg inst "$3" --arg status "${4:-active}" --arg app "${5:-10}" \
    '{id: $id, application_id: ($app | tonumber), status: $status, instance_id: $inst,
      nrn: "organization=1:account=2:namespace=3:application=\($app):scope=\($id)",
      dimensions: {environment: $env}}'
}

scope_service() { # <identity name> <principal id> <scope id> [application id]
  jq -nc --arg name "$1" --arg p "$2" --arg r "$(resource_id "$1")" --arg sid "$3" --arg app "${4:-10}" \
    '{type: "scope", entity_nrn: "organization=1:account=2:namespace=3:application=\($app):scope=\($sid)",
      attributes: {scope_identity: {namespace: "example", name: $name, principal_id: $p,
      client_id: "00000000-0000-0000-0000-00000000000c", resource_id: $r}}}'
}

stored() { # <identity name> <principal id>
  jq -nc --arg name "$1" --arg p "$2" --arg r "$(resource_id "$1")" '{name: $name, principal_id: $p, resource_id: $r}'
}

LINK_ATTRIBUTES='{}'
LINK_ACCESS=read
link_fixture() { # <dimensions> [scope id] [stored attributes]
  LINK_ATTRIBUTES="${3:-}"
  [ -n "$LINK_ATTRIBUTES" ] || LINK_ATTRIBUTES='{}'
  jq -nc --argjson dims "$1" --arg scope "${2:-}" --argjson attrs "$LINK_ATTRIBUTES" \
    '{id: "link-1", status: "active", entity_nrn: "organization=1:account=2:namespace=3:application=10",
      dimensions: $dims, scope_id: (if $scope == "" then null else ($scope | tonumber) end), attributes: $attrs}' \
    >"$FIXTURES/link.json"
}

run_action() { # <create|update|delete> <script>
  export CONTEXT
  CONTEXT=$(jq -nc --arg type "$1" --argjson attrs "$LINK_ATTRIBUTES" --arg access "$LINK_ACCESS" \
    '{id: "action-1", type: $type, service: {id: "svc-1", slug: "settings"}, link: {id: "link-1", attributes: $attrs},
      parameters: {access: $access}}')
  run bash "$SERVICE_PATH/scripts/$2"
}

# "<principal> <role>" granted (applied) or revoked (destroyed) by the access module, sorted, comma-separated.
granted() { grep -E '^apply [0-9a-f-]{36} ' "$FIXTURES/tofu.log" 2>/dev/null | cut -d' ' -f2- | sort -u | paste -sd, - || true; }
revoked() { grep -E '^destroy [0-9a-f-]{36} ' "$FIXTURES/tofu.log" 2>/dev/null | cut -d' ' -f2- | sort -u | paste -sd, - || true; }

patched() { # <jq expression on the patched attributes>
  jq -r ".attributes | $1" "$FIXTURES/patch.json"
}

action_results() { # <jq expression on the results written to the link action>
  jq -r "$1" "$FIXTURES/results.json"
}

service_action() { # <create|update|delete> <script> [parameters json]
  local params="${3:-}"
  [ -n "$params" ] || params='{}'
  export CONTEXT
  CONTEXT=$(jq -nc --arg type "$1" --argjson params "$params" \
    '{id: "action-1", type: $type, service: {id: "5d1e7c2a-0000-0000-0000-000000000000", slug: "settings"}, parameters: $params}')
  run bash "$SERVICE_PATH/scripts/$2"
}

# The variables of the last deployment run ("apply" or "destroy").
deployment_vars() { # <apply|destroy> <jq expression>
  grep -E "^$1 deployment " "$FIXTURES/tofu.log" | tail -1 | cut -d' ' -f3- | jq -r "$2"
}
