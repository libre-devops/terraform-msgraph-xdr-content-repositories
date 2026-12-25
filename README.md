<!--
  Keep the title and badges OUTSIDE the centered <div>: the Terraform Registry's markdown renderer
  does not parse markdown inside an HTML block, so a # heading or [![badge]] in the div renders as
  literal text on the registry. Only the logo (HTML) goes in the div.
-->
<div align="center">
  <a href="https://libredevops.org">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://libredevops.org/assets/libre-devops-white.png">
      <img alt="Libre DevOps" src="https://libredevops.org/assets/libre-devops-black.png" width="300">
    </picture>
  </a>
</div>

# Terraform MSGraph XDR Content Repositories

Microsoft Defender **repository connections as code**: the GitHub and Azure DevOps repositories
Defender deploys security content from (Content management, Repositories, in the portal), connected,
changed and disconnected through the Microsoft Graph beta
[`security/contentManagement/repositories`](https://learn.microsoft.com/en-us/graph/api/resources/security-contentmanagement-contentmanagementrepository?view=graph-rest-beta)
API with the [Microsoft/msgraph](https://registry.terraform.io/providers/Microsoft/msgraph/latest)
provider.

[![CI](https://github.com/libre-devops/terraform-msgraph-xdr-content-repositories/actions/workflows/ci.yml/badge.svg)](https://github.com/libre-devops/terraform-msgraph-xdr-content-repositories/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/libre-devops/terraform-msgraph-xdr-content-repositories?sort=semver&label=release)](https://github.com/libre-devops/terraform-msgraph-xdr-content-repositories/releases/latest)
[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)
[![License](https://img.shields.io/github/license/libre-devops/terraform-msgraph-xdr-content-repositories)](./LICENSE)

---

A connection points Defender at a branch of a repository. Defender then deploys the content in it,
custom detections and Defender workbooks for example, on each commit, and portal edits to that
content are overwritten by the next deployment. This module manages the connection itself; the
content stays in the repository, written as Microsoft describes in
[Deploy content as code](https://learn.microsoft.com/en-us/defender-xdr/deploy-content-integrated-security-operations).

## Usage

```hcl
module "xdr_content_repositories" {
  source  = "libre-devops/xdr-content-repositories/msgraph"
  version = "~> 1.0"

  connections = {
    detections = {
      url                 = "https://github.com/contoso/detections"
      content_types       = ["customDetection", "defenderWorkbook"]
      description         = "Custom detections and workbooks"
      deployment_scope_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-secops"
      deployment_identity = { application_id = "00000000-1111-2222-3333-444444444444" }
    }
  }

  # Needed to connect; see "The access token" below.
  access_tokens = { detections = var.github_token }
}
```

| Input | Graph |
| ----- | ----- |
| a connection added | `POST security/contentManagement/repositories/microsoft.graph.security.contentManagement.connect` |
| `display_name`, `description` or `content_types` changed | `POST .../repositories/{id}/microsoft.graph.security.contentManagement.modify` |
| `refresh` set or changed | `modify`, with the access token and nothing else |
| `url`, `branch`, `repository_type`, `deployment_scope_id` or `deployment_identity` changed | `disconnect`, then `connect` |
| a connection removed, or the stack destroyed | `POST .../repositories/{id}/microsoft.graph.security.contentManagement.disconnect` |
| every plan | `GET security/contentManagement/repositories?$filter=id eq '{id}'` |

A connection's key is how the module tracks it: renaming the portal's name is a `display_name`
change, and renaming the key disconnects the repository and connects it again. The repository
type is worked out from the URL (`github.com`, `dev.azure.com` or `*.visualstudio.com`); set
`repository_type` for any other host.

## How it maps onto Graph

Graph manages a connection through actions, not as a resource it can update, and it cannot change
a connection's URL, branch, type, deployment scope or deployment identity at all. So:

- **Connect runs once.** It never runs again in place, which would leave two connections. A change
  to anything Graph cannot modify disconnects the repository and connects it again, in one apply.
- **Modify carries what Graph can change.** The name and description go on every modify. Content
  types go only when they differ from Defender's, read back on every plan, so a change made in the
  portal is put back too.
- **Disconnect runs on destroy**, and before a reconnect. Deployed content stays where it was
  deployed: removing a connection stops future deployments and deletes nothing.

## The access token

Graph takes the source-control provider's personal access token to connect, to change content
types, and to refresh; on disconnect it uses one, when given, to clean up what it added to the
repository. It never returns a token. The msgraph provider has no write-only arguments, though, so
**a token given to this module is kept in Terraform state**. Hence:

- Use a fine-grained token, for the one repository, with a short expiry. Defender deploys with its
  own identity, not the token, so the token is needed only at those moments.
- Leave the token out of `access_tokens` once connected. Nothing runs that needs it: an expired
  token in state is harmless, and a new token changes nothing until one of those moments.
- Protect the state as you would any secret, whichever way.

Graph also takes an OAuth authorisation code, which needs a person in a browser, so the module takes
tokens only.

## What the plan refuses

- a URL that is not https, or on a host the module does not recognise without `repository_type`
- no content type, one twice, or one Graph does not list (`customDetection`, `defenderWorkbook`,
  `defenderAutomationRule`, `defenderAutomationPlaybook`, `defenderAutomationIntegration`)
- two connections to the same repository and branch, which Defender refuses
- a deployment scope that is not a resource group or management group id, and a deployment
  identity that sets both or neither of `application_id` and `managed_identity_id`
- a token keyed to no connection, or an empty one
- content types that differ from Defender's with no token to change them, and `refresh` with no
  token to send
- a connection removed outside Terraform, saying how to connect it again

It warns, without failing, when a setup pull request is still open, the last deployment failed,
Defender cannot read deployment status (the Azure-Sentinel GitHub App is missing), the name or
description was changed in the portal, or the deployment identity's credentials expire within 30
days.

## Before you use it

- **Beta, and not yet applied to a real tenant.** The API appeared in Graph beta in November 2026
  and may change. The plan-time tests prove what the module sends; they cannot prove what Graph
  accepts. Connect a test repository in a test tenant first, and open an issue with anything Graph
  refuses.
- **Permissions:** Microsoft Graph's `Repository.ReadWrite.All`, which exists only as a delegated
  permission: Terraform has to run as a signed-in person, through an app registration that has it.
  A pipeline that signs in as an application cannot use this module, although Graph's reference
  lists an application permission too. Microsoft's Defender guide asks for the Global Administrator
  role for the first setup and an account in the home tenant, not a guest.
- **GitHub:** Collaborator access to the repository, GitHub Actions enabled, and the
  [Azure-Sentinel](https://github.com/apps/azure-sentinel) app installed on it so Defender can show
  how deployments went. Install the app before connecting; if you install it after, set or change
  the connection's `refresh` with the token given.
- **Azure DevOps:** Project Administrator on the project, with third-party OAuth access allowed.
- **Deployment identity:** Microsoft does not yet document what it needs on the deployment scope.
  The `connections` output gives the identity Defender reports (`service_principal`), for a role
  assignment.
- **Licence:** custom detections and Defender workbooks need Microsoft Defender XDR (Microsoft 365
  E5 or equivalent).

## Examples

- [`examples/minimal`](./examples/minimal) - one GitHub repository deploying custom detections.
- [`examples/complete`](./examples/complete) - every input: a GitHub repository with a deployment
  scope, identity and refresh, and an Azure DevOps repository for automation content.

Both take the repositories and tokens as variables and connect nothing without them.

## Developing

Local work needs **PowerShell 7+** and **[`just`](https://github.com/casey/just)**, because the recipes
wrap the [LibreDevOpsHelpers](https://www.powershellgallery.com/packages/LibreDevOpsHelpers)
PowerShell module (the same engine the `libre-devops/terraform-azure` action runs in CI). Install
just with `brew install just`, or `uv tool add rust-just` then `uv run just <recipe>`.

Run `just` to list recipes: `just update-ldo-pwsh` (install or force-update LibreDevOpsHelpers from
PSGallery), `just validate`, `just scan` (Trivy only), `just pwsh-analyze` (PSScriptAnalyzer only),
`just schema-coverage` (every provider argument and block exposed; needs uv), `just plan`,
`just apply`, `just destroy`, `just e2e`, `just test`, and `just docs`. Releasing is also `just`:
`just increment-release [patch|minor|major]` bumps, tags, and publishes a GitHub release, and the
Terraform Registry picks up the tag.

## Security scan exceptions

This module is scanned with [Trivy](https://github.com/aquasecurity/trivy); HIGH and CRITICAL
findings fail the build. Any waiver is a deliberate, reviewed decision, never a way to quiet a
finding that should be fixed. Waivers live in [`.trivyignore.yaml`](./.trivyignore.yaml) (the
machine-applied source of truth, passed to Trivy with `--ignorefile`) and are mirrored in the table
below so the reason is auditable.

| Trivy ID | Resource | Finding | Justification |
|----------|----------|---------|---------------|
| _None_   |          |         |               |

To add an exception: add an entry to `.trivyignore.yaml` (`id`, optional `paths` to scope it, and a
`statement` recording why), then add a matching row here. Both the file and this table are reviewed
in the pull request.

## Reference

The Requirements, Providers, Inputs, Outputs, and Resources below are generated by `terraform-docs`.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.9.0, < 2.0.0 |
| <a name="requirement_msgraph"></a> [msgraph](#requirement\_msgraph) | >= 0.6.0, < 1.0.0 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_msgraph"></a> [msgraph](#provider\_msgraph) | >= 0.6.0, < 1.0.0 |
| <a name="provider_terraform"></a> [terraform](#provider\_terraform) | n/a |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [msgraph_resource_action.connect](https://registry.terraform.io/providers/Microsoft/msgraph/latest/docs/resources/resource_action) | resource |
| [msgraph_resource_action.disconnect](https://registry.terraform.io/providers/Microsoft/msgraph/latest/docs/resources/resource_action) | resource |
| [msgraph_resource_action.modify](https://registry.terraform.io/providers/Microsoft/msgraph/latest/docs/resources/resource_action) | resource |
| [msgraph_resource_action.refresh](https://registry.terraform.io/providers/Microsoft/msgraph/latest/docs/resources/resource_action) | resource |
| [terraform_data.fixed](https://registry.terraform.io/providers/hashicorp/terraform/latest/docs/resources/data) | resource |
| [terraform_data.refresh](https://registry.terraform.io/providers/hashicorp/terraform/latest/docs/resources/data) | resource |
| [msgraph_resource.connection](https://registry.terraform.io/providers/Microsoft/msgraph/latest/docs/data-sources/resource) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_access_tokens"></a> [access\_tokens](#input\_access\_tokens) | Personal access tokens for the source-control provider, keyed like connections. Graph needs one to<br/>connect a repository, to change a connection's content types, and to refresh a connection; it also<br/>uses one, when given, to clean up the repository on disconnect. Between those it is not used, so a<br/>token may be left out once a connection exists. Graph never returns a token, but the msgraph<br/>provider has no write-only arguments, so a token given here is kept in Terraform state: use a<br/>fine-grained token for the one repository with a short expiry, and protect the state. | `map(string)` | `{}` | no |
| <a name="input_api_version"></a> [api\_version](#input\_api\_version) | Microsoft Graph API version for every call. Repository connections are beta only, so the default is<br/>beta; move to v1.0 when Microsoft promotes the API. | `string` | `"beta"` | no |
| <a name="input_connections"></a> [connections](#input\_connections) | Source-control repositories connected to Microsoft Defender, which deploys the security content in<br/>them as code (Content management, Repositories, in the portal). Keyed by a name of your choosing<br/>that stays put: the key is how the module tracks a connection, so renaming one is a display\_name<br/>change and renaming a key reconnects. Each takes:<br/><br/>- url: the repository's https URL, on github.com or Azure DevOps.<br/>- branch: the branch content deploys from. Default main.<br/>- content\_types: what the connection deploys: customDetection, defenderWorkbook,<br/>  defenderAutomationRule, defenderAutomationPlaybook or defenderAutomationIntegration.<br/>- display\_name: the name the portal shows. Default the key.<br/>- description: free text.<br/>- repository\_type: gitHub or azureDevOps. Default worked out from the url; set it for a host the<br/>  module does not recognise.<br/>- deployment\_scope\_id: the Azure resource group or management group the content deploys to, as a<br/>  resource id. Unset uses Defender's default.<br/>- deployment\_identity: the identity that deploys, either application\_id (a service principal's<br/>  client id) or managed\_identity\_id (a user-assigned managed identity's resource id). Unset uses an<br/>  identity Defender manages.<br/>- refresh: any value. Setting or changing it sends the access token again, which republishes the<br/>  connection and picks up the Azure-Sentinel GitHub App when it was installed after connecting.<br/><br/>Graph cannot change a connection's url, branch, repository type, deployment scope or deployment<br/>identity, so changing one disconnects the repository and connects it again. display\_name,<br/>description and content\_types change in place. | <pre>map(object({<br/>    url                 = string<br/>    branch              = optional(string, "main")<br/>    content_types       = list(string)<br/>    display_name        = optional(string)<br/>    description         = optional(string)<br/>    repository_type     = optional(string)<br/>    deployment_scope_id = optional(string)<br/>    deployment_identity = optional(object({<br/>      application_id      = optional(string)<br/>      managed_identity_id = optional(string)<br/>    }))<br/>    refresh = optional(string)<br/>  }))</pre> | `{}` | no |
| <a name="input_retry_error_message_regex"></a> [retry\_error\_message\_regex](#input\_retry\_error\_message\_regex) | Regular expressions for errors from Graph to retry on, beyond the ones the provider always retries<br/>(408, 429 and 5xx). Null or an empty list retries only those. Each is looked for in the status, the<br/>error code and the message of an answer that failed, such as "does not exist". One that fits a 404<br/>makes a refresh of something deleted outside Terraform wait until the read timeout. | `list(string)` | `null` | no |
| <a name="input_timeouts"></a> [timeouts](#input\_timeouts) | Timeouts for each call's create, read and delete, as Go durations such as 5m. Unset keys use the provider's defaults. | <pre>object({<br/>    create = optional(string)<br/>    delete = optional(string)<br/>    read   = optional(string)<br/>  })</pre> | `{}` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_connections"></a> [connections](#output\_connections) | Each connection, by key: its id, the settings sent, and what Graph reports at the plan: the setup<br/>pull request, the last deployment, the deployment logs URL, and the identity Defender deploys with<br/>(service\_principal, for a role assignment on the deployment scope, and its workload identity<br/>federation). Graph's parts are null until the first apply has connected the repository. |
| <a name="output_ids"></a> [ids](#output\_ids) | Map of connection key to the id Graph gave the connection. |
<!-- END_TF_DOCS -->
