locals {
  repositories_url = "security/contentManagement/repositories"
  actions          = "microsoft.graph.security.contentManagement"

  # Which connections have a token. The keys are not secret, so they are read through
  # nonsensitive, which keeps the decisions below plain values that a plan can show.
  token_keys = nonsensitive(keys(var.access_tokens))
  has_token  = { for k in keys(var.connections) : k => contains(local.token_keys, k) }

  credentials = {
    for k in keys(var.connections) : k => local.has_token[k] ? {
      "@odata.type" = "#${local.actions}.repositoryPatCredential"
      token         = var.access_tokens[k]
    } : null
  }

  display_names = { for k, c in var.connections : k => coalesce(c.display_name, k) }

  repository_types = {
    for k, c in var.connections : k => (
      c.repository_type != null ? c.repository_type :
      can(regex("^https://github\\.com/", lower(c.url))) ? "gitHub" : "azureDevOps"
    )
  }

  deployment_scopes = {
    for k, c in var.connections : k => c.deployment_scope_id == null ? null : {
      scopeType = startswith(lower(c.deployment_scope_id), "/providers/microsoft.management/managementgroups/") ? "managementGroup" : "resourceGroup"
      id        = c.deployment_scope_id
    }
  }

  deployment_identities = {
    for k, c in var.connections : k => (
      try(c.deployment_identity.application_id, null) != null ? {
        "@odata.type" = "#${local.actions}.servicePrincipalDeploymentIdentity"
        applicationId = c.deployment_identity.application_id
      } :
      try(c.deployment_identity.managed_identity_id, null) != null ? {
        "@odata.type"     = "#${local.actions}.managedIdentityDeploymentIdentity"
        managedIdentityId = c.deployment_identity.managed_identity_id
      } : null
    )
  }

  # What Graph cannot change on a connection. A change to any of these replaces terraform_data.fixed,
  # which disconnects the repository and connects it again.
  fixed_settings = {
    for k, c in var.connections : k => {
      branch              = c.branch
      deployment_identity = local.deployment_identities[k]
      deployment_scope    = local.deployment_scopes[k]
      repository_type     = local.repository_types[k]
      url                 = c.url
    }
  }

  connect_bodies = {
    for k, c in var.connections : k => merge(
      {
        displayName    = local.display_names[k]
        repoType       = local.repository_types[k]
        contentTypes   = c.content_types
        sourceLocation = { url = c.url, branch = c.branch }
      },
      c.description == null ? {} : { description = c.description },
      local.deployment_scopes[k] == null ? {} : { deploymentScope = local.deployment_scopes[k] },
      local.deployment_identities[k] == null ? {} : { deploymentIdentity = local.deployment_identities[k] },
      local.has_token[k] ? { accessCredential = local.credentials[k] } : {},
    )
  }

  connection_ids = { for k, r in msgraph_resource_action.connect : k => tostring(r.output.id) }

  # The connection as Graph has it now, read on every plan.
  current = { for k, d in data.msgraph_resource.connection : k => d.output }

  # Content types differ from Graph's only when they were changed here or in the portal. Graph needs
  # the token to change them, so they are sent, with the token, only then.
  content_types_changed = {
    for k, c in var.connections : k => toset(c.content_types) != toset(try(local.current[k].content_types, []))
  }

  # The name and description go on every modify, since changing them needs no token. Graph keeps a
  # description left out, so an empty one clears it.
  modify_bodies = {
    for k, c in var.connections : k => merge(
      {
        displayName = local.display_names[k]
        description = c.description == null ? "" : c.description
      },
      local.content_types_changed[k] ? { contentTypes = c.content_types } : {},
      local.content_types_changed[k] && local.has_token[k] ? { accessCredential = local.credentials[k] } : {},
    )
  }
}

# The provider looks for these in every answer from Graph. An expression that also fits one that worked
# would send the call again, so each has to come after a status of 400 or more. One that names the
# RESPONSE itself is used as it is.
locals {
  retry_expressions = [
    for expression in coalesce(var.retry_error_message_regex, []) :
    strcontains(expression, "RESPONSE") ? expression : "(?s)RESPONSE [45][0-9]{2}: .*(?:${expression})"
  ]
  retry = length(local.retry_expressions) == 0 ? null : { error_message_regex = local.retry_expressions }
}
