output "connections" {
  description = <<DESC
Each connection, by key: its id, the settings sent, and what Graph reports at the plan: the setup
pull request, the last deployment, the deployment logs URL, and the identity Defender deploys with
(service_principal, for a role assignment on the deployment scope, and its workload identity
federation). Graph's parts are null until the first apply has connected the repository.
DESC
  value = {
    for k, c in var.connections : k => {
      branch              = c.branch
      content_types       = c.content_types
      deployment_logs_url = try(local.current[k].deployment_logs_url, null)
      deployment_scope_id = c.deployment_scope_id
      description         = c.description
      display_name        = local.display_names[k]
      id                  = try(local.connection_ids[k], null)
      last_deployment = try(local.current[k].last_deployment, null) == null ? null : {
        fetch_status = try(local.current[k].last_deployment.deploymentFetchStatus, null)
        message      = try(local.current[k].last_deployment.message, null)
        deployed_at  = try(local.current[k].last_deployment.run.deploymentDateTime, null)
        logs_url     = try(local.current[k].last_deployment.run.deploymentLogsUrl, null)
        result       = try(local.current[k].last_deployment.run.deploymentResult, null)
        state        = try(local.current[k].last_deployment.run.deploymentState, null)
      }
      pull_request = try(local.current[k].pull_request, null) == null ? null : {
        state = try(local.current[k].pull_request.state, null)
        url   = try(local.current[k].pull_request.url, null)
      }
      repository_type = local.repository_types[k]
      service_principal = try(local.current[k].service_principal, null) == null ? null : {
        app_id                = try(local.current[k].service_principal.appId, null)
        credentials_expire_at = try(local.current[k].service_principal.credentialsExpireDateTime, null)
        object_id             = try(local.current[k].service_principal.servicePrincipalId, null)
        tenant_id             = try(local.current[k].service_principal.tenantId, null)
      }
      url = c.url
      workload_identity_federation = try(local.current[k].workload_identity_federation, null) == null ? null : {
        app_id                  = try(local.current[k].workload_identity_federation.appId, null)
        federated_credential_id = try(local.current[k].workload_identity_federation.federatedCredentialId, null)
        issuer                  = try(local.current[k].workload_identity_federation.issuer, null)
        subject                 = try(local.current[k].workload_identity_federation.subject, null)
        tenant_id               = try(local.current[k].workload_identity_federation.tenantId, null)
      }
    }
  }
}

output "ids" {
  description = "Map of connection key to the id Graph gave the connection."
  value       = local.connection_ids
}
