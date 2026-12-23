<!--
  Header for the complete example README. Edit this file, then run `just docs`
  (or ./Sort-LdoTerraform.ps1 -IncludeExamples) to regenerate the section between the markers.
  The example's main.tf is embedded into the README automatically (see .terraform-docs.yml).
-->
<div align="center">
  <a href="https://libredevops.org">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://libredevops.org/assets/libre-devops-white.png">
      <img alt="Libre DevOps" src="https://libredevops.org/assets/libre-devops-black.png" width="200">
    </picture>
  </a>
</div>

# Complete example

Every input: a GitHub repository deploying custom detections and Defender workbooks to a deployment
scope with a service principal, with a refresh for after the Azure-Sentinel GitHub App is installed,
and an Azure DevOps repository deploying automation rules and playbooks. Each connection is made
only when its URL is given, so with the variables left empty it connects nothing. Destroying it
disconnects the repositories and leaves the content they deployed. Needs a signed-in person with
Microsoft Graph's delegated `Repository.ReadWrite.All`, and a token per connection, kept in state:
give them a short expiry.

[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)

<!-- BEGIN_TF_DOCS -->
## Example configuration

```hcl
locals {
  # Repositories, scopes and identities belong to each organisation, so they come in as variables,
  # and a connection is made only for a URL given. With none, the example connects nothing.
  github = var.github_repository_url == null ? {} : {
    detections = {
      url           = var.github_repository_url
      branch        = "main"
      content_types = ["customDetection", "defenderWorkbook"]
      display_name  = "Security content as code"
      description   = "Custom detections and Defender workbooks, deployed from GitHub"

      # Content deploys to this resource group or management group, with this identity, which you
      # grant what the content needs there. Graph cannot change either once connected, so changing
      # one reconnects the repository.
      deployment_scope_id = var.deployment_scope_id
      deployment_identity = var.deployment_application_id == null ? null : { application_id = var.deployment_application_id }

      # Change this, with the token given, after installing the Azure-Sentinel GitHub App on the
      # repository, so Defender can read how deployments went.
      refresh = var.refresh
    }
  }

  azure_devops = var.azure_devops_repository_url == null ? {} : {
    automation = {
      url           = var.azure_devops_repository_url
      content_types = ["defenderAutomationRule", "defenderAutomationPlaybook"]

      # Worked out from a dev.azure.com or visualstudio.com URL; set it for another host.
      repository_type = "azureDevOps"
    }
  }
}

module "xdr_content_repositories" {
  source = "../.."

  connections = merge(local.github, local.azure_devops)

  # Keyed like the connections. Needed to connect, to change content types and to refresh, and used
  # on disconnect to clean up the repository; leave one out between those times.
  access_tokens = var.access_tokens

  api_version               = "beta"
  retry_error_message_regex = ["TooManyRequests"]

  timeouts = {
    create = "10m"
    delete = "10m"
    read   = "5m"
  }
}
```

## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.9.0, < 2.0.0 |
| <a name="requirement_msgraph"></a> [msgraph](#requirement\_msgraph) | >= 0.6.0, < 1.0.0 |

## Providers

No providers.

## Modules

| Name | Source | Version |
| ---- | ------ | ------- |
| <a name="module_xdr_content_repositories"></a> [xdr\_content\_repositories](#module\_xdr\_content\_repositories) | ../.. | n/a |

## Resources

No resources.

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_access_tokens"></a> [access\_tokens](#input\_access\_tokens) | Personal access tokens keyed like the connections (detections for GitHub, automation for Azure DevOps). Kept in state: give them a short expiry. | `map(string)` | `{}` | no |
| <a name="input_azure_devops_repository_url"></a> [azure\_devops\_repository\_url](#input\_azure\_devops\_repository\_url) | An Azure DevOps repository to connect for automation content. Null connects none. | `string` | `null` | no |
| <a name="input_deployment_application_id"></a> [deployment\_application\_id](#input\_deployment\_application\_id) | The application (client) id of a service principal to deploy GitHub content with. Null uses an identity Defender manages. | `string` | `null` | no |
| <a name="input_deployment_scope_id"></a> [deployment\_scope\_id](#input\_deployment\_scope\_id) | The resource group or management group id GitHub content deploys to. Null uses Defender's default. | `string` | `null` | no |
| <a name="input_github_repository_url"></a> [github\_repository\_url](#input\_github\_repository\_url) | A GitHub repository to connect for custom detections and workbooks. Null connects none, so the example applies anywhere. | `string` | `null` | no |
| <a name="input_refresh"></a> [refresh](#input\_refresh) | Set or change it, with the token given, to send the GitHub connection's token again. | `string` | `null` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_connections"></a> [connections](#output\_connections) | Each connection, with the deployment identity, setup pull request and last deployment Graph reports. |
| <a name="output_ids"></a> [ids](#output\_ids) | Map of connection key to the id Graph gave it. |
<!-- END_TF_DOCS -->
