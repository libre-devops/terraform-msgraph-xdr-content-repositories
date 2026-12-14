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
