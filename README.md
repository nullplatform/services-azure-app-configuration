# services-azure-app-configuration

Nullplatform **dependency service** that creates an **Azure App Configuration** store per service. The store
accepts **Microsoft Entra ID only** (access keys are off): each application link grants a data role on the
store to the **managed identity of each scope** it covers, and the application signs in with it. No secret is
handed out. Variables are named `<SLUG>_APPCONFIG_*`, where `<SLUG>` is the service's slug in upper case.

The service manages the store and who can reach it. Key-values and feature flags are written by the teams
(portal, `az appconfig`, or an application linked with `read_write`).

## What it does

| Capability | Notes |
| :---- | :---- |
| Store | One per service, in the configured resource group. Named `<service slug>-<first 8 characters of the service id>`: store names are global in Azure |
| Plan | Set at creation from the service's environment (`APPCONFIG_SKU_BY_ENVIRONMENT`, `APPCONFIG_DEFAULT_SKU`, default `standard`). Fixed afterwards: Azure cannot move a store to a lower plan |
| Authentication | Microsoft Entra ID only (`local_auth_enabled = false`), fixed |
| Public network access | `Enabled` (default) or `Disabled`. Editable |
| Delete | Refused while applications are still linked; then deletes the store **with its key-values and feature flags**. On the Standard and Premium plans Azure keeps it recoverable for its retention period |
| State | OpenTofu, in an Azure Storage container when configured (key `azure-app-configuration/<service id>/...`), on the worker's disk otherwise. Update, delete and unlink re-import their resources when the local state was lost |

## Links

**Connect** (`unique`: one per application) chooses, when linking, the **Access** (fixed afterwards):

| Access | Role on the store |
| :---- | :---- |
| `read` (default) | App Configuration Data Reader |
| `read_write` | App Configuration Data Owner: also writes key-values and feature flags |

The application receives these variables. nullplatform names each one `<service slug>_<attribute>` in upper
case, so a service `settings` delivers `SETTINGS_APPCONFIG_ENDPOINT`:

| Variable | Value |
| :---- | :---- |
| `<SLUG>_APPCONFIG_ENDPOINT` | `https://<store>.azconfig.io` |
| `<SLUG>_APPCONFIG_STORE_NAME` | The store name |

The application signs in with its identity (with AKS workload identity, `DefaultAzureCredential` and the
endpoint).

### Which identities get the role

- a link to a scope covers that scope; a link to dimensions covers the application's scopes whose dimensions
  include the link's (all of them without dimensions). Two scopes in `development` linked by
  `environment=development` get the role each, on their own identity.
- each scope publishes the identity it runs as in the `scope_identity` attribute of its service: the k8s scopes
  of [nullplatform/scopes](https://github.com/nullplatform/scopes) do it with `IAM.MODE azure`. A scope
  created before that publishes nothing until it is updated; update the link afterwards. The link never builds
  identity names.
- **each scope needs an identity of its own** (`IAM.IDENTITY: scope`). An identity several scopes share
  (`IAM.IDENTITY: application`) is refused and the link grants nothing.
- before granting, the worker checks that the value comes from the scope's own service, that the identity is in
  the resource group of the scopes' identities (`APPCONFIG_APP_IDENTITY_RESOURCE_GROUP`), and that in Azure it
  exists with the published principal id and carries the tags `application_id` of the link's application and
  `scope_id` of the scope that published it.
- a link-update grants what the link covers now and revokes what it no longer covers. An unlink revokes both
  roles of the identities the link covers or stored. Either one revokes only identities verified in Azure as
  the own identity of a scope of its application (the `application_id` and `scope_id` tags, with the stored
  principal id); an identity that no longer exists cannot sign in, and its leftover assignment is not touched.
  The link is unique per application and each identity belongs to one scope, so no other link holds these
  roles.

## Layout

```
azure-app-configuration/
  entrypoint/   entrypoint (agent calls it), service and link (route an action to its workflow)
  workflows/    one YAML per action: create, update, delete, read, link, link-update, unlink
  scripts/      one script per action; lib/context (configuration, the service's store), lib/identity, lib/link and lib/tofu
  deployment/   OpenTofu: the store
  access/       OpenTofu: the data role of one identity on the store
  identity/     OpenTofu, read only: checks a published identity in Azure
  specs/        service-spec.json.tpl, links/connect.json.tpl and requirements/azure (the worker's Azure roles)
  publish/      publishes the service as the package np-azure-app-configuration (release workflow only)
  tests/        bats tests of the scripts, with np and tofu stubbed
  values.yaml   static configuration, optional
Dockerfile      worker image: worker-bridge + OpenTofu + this service
mise.toml       run it on your machine as a package (`np package run`)
```

## Configuration

The worker's environment, set by the organization when installing (see below):

| Variable | Required | Purpose |
| :---- | :---- | :---- |
| `APPCONFIG_RESOURCE_GROUP` | yes, or `RESOURCE_GROUP` | The existing resource group the stores are created in |
| `APPCONFIG_APP_IDENTITY_RESOURCE_GROUP` | to link | The resource group where the scopes create their managed identities (their `IAM.AZURE.RESOURCE_GROUP`) |
| `AZURE_SUBSCRIPTION_ID` | yes, or `ARM_SUBSCRIPTION_ID` | The subscription. The workload identity webhook does not set it |
| `APPCONFIG_LOCATION` | no | Region of the stores; defaults to the resource group's |
| `APPCONFIG_SKU_BY_ENVIRONMENT` | no | `<environment>=<plan>` pairs, comma-separated, for example `development=developer,production=premium`. Plans: `free`, `developer`, `standard`, `premium` |
| `APPCONFIG_DEFAULT_SKU` | no | The plan of an environment not listed; default `standard`. Azure allows one `free` store per subscription |
| `APPCONFIG_ENVIRONMENT_DIMENSION` | no | The service dimension that names its environment; default `environment` |
| `AZURE_FEDERATED_TOKEN_FILE`, `AZURE_CLIENT_ID`, `AZURE_TENANT_ID` | workload identity (recommended) | Set by the AKS workload identity webhook when the worker runs with a federated ServiceAccount; nothing to configure by hand. See [Azure identity](#azure-identity) |
| `ARM_CLIENT_ID`, `ARM_CLIENT_SECRET`, `ARM_TENANT_ID` | client secret, instead | A service principal (`AZURE_*` names work too). Used only when there is no federated token |
| `AZURE_TFSTATE_STORAGE_ACCOUNT`, `AZURE_TFSTATE_CONTAINER` | no, but set them beyond a trial | Where the OpenTofu state lives. Without them it stays on the worker's disk and is lost with the pod |
| `AZURE_TFSTATE_RESOURCE_GROUP` | no | Resource group of that storage account; defaults to the stores' |

[`values.yaml`](./azure-app-configuration/values.yaml) can pin any of these settings; a value there wins over the
environment.

## Install in your organization

The service is published as the package `np-azure-app-configuration` (specification "Azure App Configuration"),
visible to every organization. How installing a package works, how to upgrade and when to fork instead are in
the [package installation guide](https://docs.nullplatform.com/docs/packages/install).

Installing it touches two layers:

| Layer | What | Module |
| :---- | :---- | :---- |
| infrastructure (Azure credentials) | The worker's roles on the stores' resource group, the identities' resource group and the tfstate container | [`azure-app-configuration/specs/requirements/azure`](./azure-app-configuration/specs/requirements/azure) |
| nullplatform (nullplatform API key) | The installation of the package and the agent channel | tofu-modules' `service_package_installation` |

Pick ONE release of this repository and use its version in every `ref` and `package_version` below: the roles
are the ones the worker of that same release needs.

```hcl
# ── infrastructure layer ─────────────────────────────────────────────
# Run with an identity that can create role definitions and role assignments on both resource groups
# (Owner or User Access Administrator there) and, with workload_identity, managed identities in the
# identity's resource group (Managed Identity Contributor there).
module "app_configuration_requirements" {
  source = "git::https://github.com/nullplatform/services-azure-app-configuration.git//azure-app-configuration/specs/requirements/azure?ref=vX.Y.Z"

  # The worker's identity for AKS Workload Identity, created here (see "Azure identity").
  # For an identity managed elsewhere, set principal_id = "<its object id>" instead.
  workload_identity = {
    resource_group_name  = "<resource group of the identity>"
    location             = "<region>"
    oidc_issuer_url      = "<the AKS cluster's oidc_issuer_url>"
    kubernetes_namespace = "<the agent's worker namespace>"
  }

  stores_resource_group_id         = "<resource id of the stores' resource group>"
  app_identities_resource_group_id = "<resource id of the scopes' identities resource group>"
  tfstate_container_id             = "<the tfstate container's Resource Manager id>" # null without Azure state
}

# ── agent ────────────────────────────────────────────────────────────
# In tofu-modules' nullplatform/agent (v9.28.0 or later): the worker runs with its own
# ServiceAccount, federated with the managed identity; the module labels the pod for
# workload identity. The package must NOT also be in worker_orchestrated_packages.
  worker_service_accounts = [module.app_configuration_requirements.worker_service_account]

  worker = {
    patches = [{
      target = { package = "np-azure-app-configuration" }
      merge = {
        spec = {
          containers = [{
            name = "worker"
            env = [
              { name = "AZURE_SUBSCRIPTION_ID",                 value = "<subscription id>" },
              { name = "APPCONFIG_RESOURCE_GROUP",              value = "<stores' resource group>" },
              { name = "APPCONFIG_APP_IDENTITY_RESOURCE_GROUP", value = "<scopes' identities resource group>" },
              { name = "APPCONFIG_SKU_BY_ENVIRONMENT",          value = "production=standard" },
              { name = "APPCONFIG_DEFAULT_SKU",                 value = "developer" },
              { name = "AZURE_TFSTATE_STORAGE_ACCOUNT",         value = "<tfstate account>" },
              { name = "AZURE_TFSTATE_CONTAINER",               value = "<tfstate container>" },
            ]
          }]
        }
      }
    }]
  }

# ── nullplatform layer ───────────────────────────────────────────────
module "azure_app_configuration" {
  source = "git::https://github.com/nullplatform/tofu-modules.git//nullplatform/service_package_installation?ref=v9.16.0"

  nrn                  = var.nrn
  package_slug         = "np-azure-app-configuration"
  package_version      = "X.Y.Z" # a release of this repository, without the v
  agent_tags_selectors = { cluster = "runtime" } # must match the agent's TAGS
}
```

Prerequisites: an agent whose `TAGS` match the channel's `tags_selectors`, with
`public.ecr.aws/nullplatform/*` in `worker.allowedRegistries`; the stores' resource group; and k8s scopes with
`IAM.MODE azure` and `IAM.IDENTITY: scope`.

### Azure identity

The worker authenticates with **AKS Workload Identity**: no client secret exists to store or rotate. With
`workload_identity` set, the [requirements module](./azure-app-configuration/specs/requirements/azure) creates
a user-assigned managed identity (`id-np-worker-azure-app-configuration` by default), its federated credential
for `system:serviceaccount:<kubernetes_namespace>:np-worker-azure-app-configuration`, and the output
`worker_service_account`, the `worker_service_accounts` entry of the agent. The cluster needs its OIDC issuer
and workload identity on. When `AZURE_FEDERATED_TOKEN_FILE` is set the service uses workload identity and
ignores any client secret in the environment; otherwise it needs `ARM_CLIENT_SECRET`.

### Azure permissions

The [requirements module](./azure-app-configuration/specs/requirements/azure) grants the worker's identity:

- **on the stores' resource group**, a custom role with exactly what managing stores takes: read the resource
  group, and read, write, delete and list the keys of `Microsoft.AppConfiguration/configurationStores` (the
  azurerm provider reads the keys; with local authentication off they sign nothing in);
- **on the stores' resource group**, `Role Based Access Control Administrator` under a condition: it can only
  create and delete assignments of App Configuration Data Reader and Data Owner, and only to service
  principals (managed identities). It cannot grant any other role, nor grant to users or groups;
- `Reader` on the resource group of the scopes' identities, to check each identity before granting it;
- `Storage Blob Data Contributor` on the tfstate container, when used.

Nothing at subscription level: the provider does not register resource providers, and the service never
recovers or purges soft-deleted stores (their names carry the service id, so they are never asked for again).

## Tests

```bash
bats azure-app-configuration/tests                        # scripts, np and tofu stubbed
for m in access identity specs/requirements/azure; do (cd azure-app-configuration/$m && tofu init -backend=false && tofu test); done
```

## Run locally as a package

`np package run` runs this service on your machine the way production does: a
local controlplane-agent that registers with the platform, spawns the worker
image built from this repo, and hands it every action routed to it. No cluster,
no publish. The two tasks in `mise.toml` are the whole contract with the CLI:

| Command | Runs | Does |
|---|---|---|
| `np package build --image` | `mise run build:image` | Builds `azure-app-configuration-worker:dev` |
| `np package run` | `mise run run` | Builds the image, then starts the local agent |

Prerequisites: **Docker** with host networking (Linux as is; on Docker Desktop
enable *host networking*), **[mise](https://mise.jdx.dev)** (`mise trust` once
here), an **`NP_API_KEY`** for the agent to register with, and `np` from the
**alpha** channel, which carries `np package run`:

```bash
curl -fsSL https://cli.nullplatform.com/install.sh | VERSION=alpha sh   # ~/.local/bin/np
np package run --help                                                   # must list --no-forward-env
```

```bash
export NP_API_KEY=...
export ARM_CLIENT_ID=... ARM_CLIENT_SECRET=... ARM_TENANT_ID=... ARM_SUBSCRIPTION_ID=... APPCONFIG_RESOURCE_GROUP=... APPCONFIG_APP_IDENTITY_RESOURCE_GROUP=...
np package run --log-level DEBUG                          # Ctrl+C to stop
```

The agent is tagged `package:azure-app-configuration` and `local:<your user>`. It receives an
action only when the service's notification channel selects those tags, so
point a channel at `local:<your user>` to route work to your machine.

> **Tags decide who gets the work.** Never start a local agent with tags a
> production channel selects: it would receive production actions.

`np package run` forwards your shell's environment to the agent container,
minus what describes your machine (`PATH`, `HOME`, `DOCKER_*`, `KUBECONFIG`,
`AWS_PROFILE` and the other file-pointing AWS variables), and the `run` task
passes the same variables to the worker through an `NP_WORKER_RULES` entry.
Every secret in your shell crosses too, and is readable with `docker inspect`;
pass `--no-forward-env` to forward nothing.

| Variable | Default | Purpose |
|---|---|---|
| `NP_API_KEY` | required | The key the agent registers with (`--api-key` also sets it) |
| `NP_LOG_LEVEL` | `INFO` | Agent log level (`--log-level` also sets it) |
| `NP_PACKAGE_SLUG` | `azure-app-configuration` | The slug in the `package:<slug>` tag, when published under another slug |
| `NP_LOCAL_USER` | `$USER` | The value of the `local:<user>` tag |
| `NP_AGENT_IMAGE` | `controlplane-agent:latest` | The agent image; needs worker rules (0.11.1+) |

The local run never changes what the platform runs. To ship the change, merge
it: the release publishes the image and registers the artifact.

## CI

| Workflow | When | What |
|---|---|---|
| branch-validation | PR | branch named `feat/…`, `fix/…`, `chore/…` |
| conventional-commit | PR | commit messages (release-please reads them) |
| shellcheck | PR | every bash script |
| trivy | PR | IaC misconfiguration and image scan, to the Security tab |
| beta | PR (opened, push, reopened) | publish-test-image-oci: pushes `beta/<image>:test-<branch>-<short sha>` and registers it as a nullplatform artifact |
| release | push to `main` | release-please → build and push `vX.Y.Z` and `latest` to ECR Public → nullplatform artifact → GitHub release |
| auto-merge-release | after release | merges the release PR |
| delete-merged-branch | PR merged | deletes the pull request branch, unless another open PR still uses it (new repositories start with "Automatically delete head branches" disabled) |
| dependabot | daily / weekly | base image and shared workflow bumps |

## Image tags

| Image | Moved by | Use it to |
|---|---|---|
| `agent-plugins/services/<name>:vX.Y.Z` | its release, once | pin an exact version |
| `agent-plugins/services/<name>:latest` | each release | follow the last released version |
| `beta/agent-plugins/services/<name>:test-<branch>-<short sha>` | each push to a pull request of this repository | deploy a change to a test scope before merging it |

Beta images live in a separate repository that the beta role can write and the production role cannot, so a beta can never overwrite a released image. Pull requests from this repository can assume the beta role (fork and bot pull requests are skipped), and the tag carries the commit SHA, so two pull requests never overwrite each other by accident. Nothing deletes beta tags: they are ephemeral by convention. Each beta is also registered as its own nullplatform oci_image artifact (the `beta/` repository, under `NP_ARTIFACT_NRN`), separate from the release artifact, so it can be deployed to a test scope from the platform.

## Publishing

After adding the **Public ECR** service to the application, set in this repository:

| Name | Kind | Value |
|---|---|---|
| `AWS_ROLE_ARN_ECR_PUSH` | secret | the publisher role ARN the Public ECR service returns |
| `NP_ARTIFACT_NRN` | variable | the NRN of the organization that owns the artifacts |

`ARTIFACT_NP_API_KEY` comes from the organization. The release checks all three before building and fails with a clear error if one is missing. Beta images assume the role in the organization secret `AWS_BETA_ROLE_ARN` (no role is written in the workflow) and push to the image's `beta/` repository in ECR Public, which the dispatcher creates together with the production one. In this template repository neither workflow runs.
