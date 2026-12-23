<!--
  Header for the minimal example README. Edit this file, then run `just docs`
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

# Minimal example

The smallest valid call: one GitHub repository deploying custom detections, with Defender's default
deployment scope and identity. The repository URL and the token come in as variables, and with
none given the example connects nothing, so it applies anywhere. Destroying it disconnects the
repository and leaves the content it deployed. Needs a signed-in person with
Microsoft Graph's delegated `Repository.ReadWrite.All`, and a fine-grained token for the repository,
which is kept in state: give it a short expiry.

[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)

<!-- BEGIN_TF_DOCS -->
## Example configuration

```hcl
module "xdr_content_repositories" {
  source = "../.."

  # The smallest valid call: one GitHub repository deploying custom detections, with Defender's
  # default scope and identity. Repositories belong to each organisation, so the URL and the token
  # come in as variables, and with none given the example connects nothing.
  connections = var.repository_url == null ? {} : {
    detections = {
      url           = var.repository_url
      content_types = ["customDetection"]
    }
  }

  access_tokens = var.access_token == null ? {} : { detections = var.access_token }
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
| <a name="input_access_token"></a> [access\_token](#input\_access\_token) | A fine-grained personal access token for the repository, needed to connect it. Kept in state: give it a short expiry. | `string` | `null` | no |
| <a name="input_repository_url"></a> [repository\_url](#input\_repository\_url) | The GitHub repository to connect, such as https://github.com/contoso/detections. Null connects nothing, so the example applies anywhere. | `string` | `null` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_connections"></a> [connections](#output\_connections) | Each connection, with what Graph reports about it. |
<!-- END_TF_DOCS -->
