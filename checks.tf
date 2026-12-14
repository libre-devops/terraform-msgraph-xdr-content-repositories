# check blocks run after every plan and apply and warn, without blocking, when a connection needs
# someone's attention. The hard rules are validations on the inputs, the precondition on a content
# type change, and the postcondition on reading a connection back.

locals {
  current_descriptions = { for k, c in local.current : k => try(c.description, null) == null ? "" : c.description }
  wanted_descriptions  = { for k, c in var.connections : k => c.description == null ? "" : c.description }
}

# Modify runs when the name or description changes here, so a change made in the portal is not seen
# as drift. This compares them on every plan.
check "names_match" {
  assert {
    condition = alltrue([
      for k, c in local.current : try(c.display_name, null) == local.display_names[k] && local.current_descriptions[k] == local.wanted_descriptions[k]
    ])
    error_message = "The name or description of ${join(", ", [for k, c in local.current : "\"${k}\"" if try(c.display_name, null) != local.display_names[k] || local.current_descriptions[k] != local.wanted_descriptions[k]])} was changed outside Terraform. Apply with -replace on msgraph_resource_action.modify for each to set it again."
  }
}

# Graph opens a setup pull request in the repository for some connections (pull_request in Graph's
# copy). It is the repository owner's to review, so this only says it is still open.
check "setup_pull_requests_merged" {
  assert {
    condition     = alltrue([for k, c in local.current : try(c.pull_request.state, null) != "open"])
    error_message = "Setup pull requests are still open: ${join(", ", [for k, c in local.current : "\"${k}\" at ${try(c.pull_request.url, "-")}" if try(c.pull_request.state, null) == "open"])}. Review and merge them in the repository."
  }
}

check "last_deployments_succeeded" {
  assert {
    condition     = alltrue([for k, c in local.current : try(c.last_deployment.run.deploymentResult, null) != "failed"])
    error_message = "The last deployment failed for ${join(", ", [for k, c in local.current : "\"${k}\" (logs: ${try(coalesce(c.last_deployment.run.deploymentLogsUrl, c.deployment_logs_url), "-")})" if try(c.last_deployment.run.deploymentResult, null) == "failed"])}."
  }
}

# Without the Azure-Sentinel GitHub App on the repository, content deploys but Defender cannot see
# how it went.
check "deployment_status_readable" {
  assert {
    condition     = alltrue([for k, c in local.current : !contains(["unauthorized", "notFound"], try(c.last_deployment.deploymentFetchStatus, "success"))])
    error_message = "Defender cannot read the deployment status of ${join(", ", [for k, c in local.current : "\"${k}\"" if contains(["unauthorized", "notFound"], try(c.last_deployment.deploymentFetchStatus, "success"))])}. On GitHub, install the Azure-Sentinel app on the repository, then set or change the connection's refresh, with its access token, so Defender picks it up."
  }
}

# The identity Defender deploys with has credentials that expire.
check "deployment_credentials_current" {
  assert {
    condition = alltrue([
      for k, c in local.current : try(timecmp(c.service_principal.credentialsExpireDateTime, timeadd(plantimestamp(), "720h")) > 0, true)
    ])
    error_message = "The deployment identity's credentials expire within 30 days for ${join(", ", [for k, c in local.current : "\"${k}\" (${c.service_principal.credentialsExpireDateTime})" if !try(timecmp(c.service_principal.credentialsExpireDateTime, timeadd(plantimestamp(), "720h")) > 0, true)])}."
  }
}
