# Graph manages a repository connection with actions, not as a resource it can update: connect
# creates one, modify changes its name, description and content types, disconnect removes it, and
# nothing changes the rest. So each connection is four steps here:
#
# - connect, run once. It never runs again in place, which would connect the repository a second
#   time: a change to what Graph cannot modify replaces terraform_data.fixed, which replaces it.
# - modify, run when the name, description or content types change.
# - refresh, run when the connection's refresh value changes.
# - disconnect, run when the connection is removed, or before it is connected again.
#
# Graph's own copy is read back on every plan (data.msgraph_resource.connection), for the outputs,
# the content types and the checks in checks.tf.

resource "terraform_data" "fixed" {
  for_each = var.connections

  input = local.fixed_settings[each.key]
}

resource "msgraph_resource_action" "connect" {
  for_each = var.connections

  resource_url = local.repositories_url
  action       = "${local.actions}.connect"
  method       = "POST"
  when         = "apply"
  api_version  = var.api_version
  body         = local.connect_bodies[each.key]

  response_export_values = {
    id = "id"
  }

  retry = var.retry_error_message_regex == null ? null : { error_message_regex = var.retry_error_message_regex }

  timeouts {
    create = var.timeouts.create
    delete = var.timeouts.delete
  }

  lifecycle {
    # Any change in place would post connect again and leave two connections, so nothing changes
    # in place: modify and refresh carry the changes Graph allows, and terraform_data.fixed
    # replaces the connection for the rest. A token that expires or rotates changes nothing here.
    ignore_changes       = all
    replace_triggered_by = [terraform_data.fixed[each.key]]
  }
}

# The connection as Graph has it. A filter on the id, rather than a read of the connection itself,
# so a connection removed outside Terraform fails the plan with what to do, not a bare 404.
data "msgraph_resource" "connection" {
  for_each = var.connections

  url         = local.repositories_url
  api_version = var.api_version

  query_parameters = {
    "$filter" = ["id eq '${local.connection_ids[each.key]}'"]
  }

  response_export_values = {
    found                        = "length(value)"
    display_name                 = "value[0].displayName"
    description                  = "value[0].description"
    content_types                = "value[0].contentTypes"
    deployment_logs_url          = "value[0].sourceLocation.deploymentLogsUrl"
    last_deployment              = "value[0].lastDeploymentInfo"
    pull_request                 = "value[0].pullRequest"
    service_principal            = "value[0].servicePrincipal"
    workload_identity_federation = "value[0].workloadIdentityFederation"
  }

  retry = var.retry_error_message_regex == null ? null : { error_message_regex = var.retry_error_message_regex }

  timeouts {
    read = var.timeouts.read
  }

  lifecycle {
    postcondition {
      condition     = try(self.output.found, 0) > 0
      error_message = "Connection \"${each.key}\" (${local.connection_ids[each.key]}) is no longer in Defender: it was disconnected outside Terraform. Remove its connect and disconnect steps from the state (terraform state rm on msgraph_resource_action.connect[\"${each.key}\"] and msgraph_resource_action.disconnect[\"${each.key}\"] in this module), and the next apply connects it again."
    }
  }
}

resource "msgraph_resource_action" "modify" {
  for_each = var.connections

  resource_url = "${local.repositories_url}/${local.connection_ids[each.key]}"
  action       = "${local.actions}.modify"
  method       = "POST"
  when         = "apply"
  api_version  = var.api_version
  body         = local.modify_bodies[each.key]

  retry = var.retry_error_message_regex == null ? null : { error_message_regex = var.retry_error_message_regex }

  timeouts {
    create = var.timeouts.create
    delete = var.timeouts.delete
  }

  lifecycle {
    replace_triggered_by = [msgraph_resource_action.connect[each.key]]

    precondition {
      condition     = !local.content_types_changed[each.key] || local.has_token[each.key]
      error_message = "The content types of connection \"${each.key}\" differ from Defender's, and Graph needs the access token to change them: give access_tokens[\"${each.key}\"] for this apply."
    }
  }
}

resource "terraform_data" "refresh" {
  for_each = { for k, c in var.connections : k => c.refresh if c.refresh != null }

  input = each.value
}

resource "msgraph_resource_action" "refresh" {
  for_each = { for k, c in var.connections : k => c if c.refresh != null }

  resource_url = "${local.repositories_url}/${local.connection_ids[each.key]}"
  action       = "${local.actions}.modify"
  method       = "POST"
  when         = "apply"
  api_version  = var.api_version
  body         = { accessCredential = local.credentials[each.key] }

  retry = var.retry_error_message_regex == null ? null : { error_message_regex = var.retry_error_message_regex }

  timeouts {
    create = var.timeouts.create
    delete = var.timeouts.delete
  }

  lifecycle {
    # Runs when refresh is set or changed, and at no other time: not when the token rotates, and
    # not when the connection is connected again, which binds the token afresh by itself.
    ignore_changes       = [resource_url, body]
    replace_triggered_by = [terraform_data.refresh[each.key]]

    precondition {
      condition     = local.has_token[each.key]
      error_message = "Connection \"${each.key}\" sets refresh, which sends the access token again, but access_tokens has none for it. Give one for the apply that refreshes, or remove refresh once it has run."
    }
  }
}

resource "msgraph_resource_action" "disconnect" {
  for_each = var.connections

  resource_url = "${local.repositories_url}/${local.connection_ids[each.key]}"
  action       = "${local.actions}.disconnect"
  method       = "POST"
  when         = "destroy"
  api_version  = var.api_version

  # With the token, Graph also cleans up what it added to the repository. Without one it still
  # removes the connection and leaves the repository as it is.
  body = local.has_token[each.key] ? { accessCredential = local.credentials[each.key] } : null

  retry = var.retry_error_message_regex == null ? null : { error_message_regex = var.retry_error_message_regex }

  timeouts {
    create = var.timeouts.create
    delete = var.timeouts.delete
  }

  lifecycle {
    replace_triggered_by = [msgraph_resource_action.connect[each.key]]
  }
}
