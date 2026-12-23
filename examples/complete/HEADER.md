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
