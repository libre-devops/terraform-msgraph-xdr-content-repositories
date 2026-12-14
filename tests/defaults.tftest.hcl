# Plan-time tests with a mocked msgraph provider: no cloud, no credentials. Connect is overridden
# with the id Graph would give, and the read-back with the connection as Graph would return it, so
# the tests pin what the module sends to each action, when it sends the token, and what the plan
# refuses.

mock_provider "msgraph" {}

override_resource {
  target          = msgraph_resource_action.connect
  override_during = plan
  values = {
    id     = "security/contentManagement/repositories/microsoft.graph.security.contentManagement.connect"
    output = { id = "5f8d1c2e-3b4a-4c9d-9e10-2a3b4c5d6e7f" }
  }
}

override_data {
  target          = data.msgraph_resource.connection
  override_during = plan
  values = {
    output = {
      found               = 1
      display_name        = "detections"
      description         = null
      content_types       = ["customDetection"]
      deployment_logs_url = "https://github.com/contoso/detections/actions"
      last_deployment = {
        deploymentFetchStatus = "success"
        message               = "Deployment succeeded"
        run = {
          deploymentDateTime = "2026-12-14T09:00:00Z"
          deploymentLogsUrl  = "https://github.com/contoso/detections/actions/runs/1"
          deploymentResult   = "success"
          deploymentState    = "completed"
        }
      }
      pull_request = {
        state = "merged"
        url   = "https://github.com/contoso/detections/pull/1"
      }
      service_principal = {
        appId                     = "11111111-2222-3333-4444-555555555555"
        credentialsExpireDateTime = "2099-01-01T00:00:00Z"
        servicePrincipalId        = "66666666-7777-8888-9999-000000000000"
        tenantId                  = "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee"
      }
      workload_identity_federation = null
    }
  }
}

variables {
  connections = {
    detections = {
      url           = "https://github.com/contoso/detections"
      content_types = ["customDetection"]
    }
  }
  access_tokens = {
    detections = "test-token-not-a-secret"
  }
}

run "nothing_without_connections" {
  command = plan

  variables {
    connections   = {}
    access_tokens = {}
  }

  assert {
    condition     = length(msgraph_resource_action.connect) + length(msgraph_resource_action.modify) + length(msgraph_resource_action.refresh) + length(msgraph_resource_action.disconnect) == 0
    error_message = "With no connections, nothing should be connected."
  }
}

run "connects_a_github_repository" {
  # Applied against the mock, so the runs after it plan against a connection that exists, and
  # read it back as Graph would.
  command = apply

  assert {
    condition     = msgraph_resource_action.connect["detections"].resource_url == "security/contentManagement/repositories" && msgraph_resource_action.connect["detections"].action == "microsoft.graph.security.contentManagement.connect" && msgraph_resource_action.connect["detections"].method == "POST"
    error_message = "A repository should be connected with a POST to the connect action on the repositories collection."
  }

  assert {
    condition     = msgraph_resource_action.connect["detections"].api_version == "beta" && msgraph_resource_action.connect["detections"].when == "apply"
    error_message = "Connect should run on apply, through Graph beta."
  }

  assert {
    condition     = msgraph_resource_action.connect["detections"].body.repoType == "gitHub" && msgraph_resource_action.connect["detections"].body.displayName == "detections"
    error_message = "A github.com URL should connect as gitHub, named after its key."
  }

  assert {
    condition     = msgraph_resource_action.connect["detections"].body.sourceLocation.url == "https://github.com/contoso/detections" && msgraph_resource_action.connect["detections"].body.sourceLocation.branch == "main"
    error_message = "The URL should be sent with the main branch by default."
  }

  assert {
    condition     = msgraph_resource_action.connect["detections"].body.contentTypes == tolist(["customDetection"])
    error_message = "The content types given should be sent."
  }

  assert {
    condition     = msgraph_resource_action.connect["detections"].body.accessCredential["@odata.type"] == "#microsoft.graph.security.contentManagement.repositoryPatCredential" && nonsensitive(msgraph_resource_action.connect["detections"].body.accessCredential.token) == "test-token-not-a-secret"
    error_message = "The token should be sent as a personal access token credential."
  }

  assert {
    condition     = !can(msgraph_resource_action.connect["detections"].body.description) && !can(msgraph_resource_action.connect["detections"].body.deploymentScope) && !can(msgraph_resource_action.connect["detections"].body.deploymentIdentity)
    error_message = "Settings not given should be left out, so Defender's defaults apply."
  }

  assert {
    condition     = output.ids["detections"] == "5f8d1c2e-3b4a-4c9d-9e10-2a3b4c5d6e7f"
    error_message = "The ids output should give the id Graph returned."
  }
}

run "an_azure_devops_url_connects_as_azure_devops" {
  # A new connection, in a state of its own, so the connection above is left as it is.
  command   = apply
  state_key = "an_azure_devops_url_connects_as_azure_devops"

  variables {
    connections = {
      detections = {
        url           = "https://dev.azure.com/contoso/secops/_git/detections"
        branch        = "release"
        content_types = ["customDetection", "defenderWorkbook"]
        display_name  = "Contoso detections"
        description   = "Detection-as-code content for Contoso"
      }
    }
  }

  override_data {
    target          = data.msgraph_resource.connection
    override_during = plan
    values = {
      output = {
        found         = 1
        display_name  = "Contoso detections"
        description   = "Detection-as-code content for Contoso"
        content_types = ["customDetection", "defenderWorkbook"]
      }
    }
  }

  assert {
    condition     = msgraph_resource_action.connect["detections"].body.repoType == "azureDevOps" && msgraph_resource_action.connect["detections"].body.sourceLocation.branch == "release"
    error_message = "A dev.azure.com URL should connect as azureDevOps, on the branch given."
  }

  assert {
    condition     = msgraph_resource_action.connect["detections"].body.displayName == "Contoso detections" && msgraph_resource_action.connect["detections"].body.description == "Detection-as-code content for Contoso"
    error_message = "The display name and description given should be sent."
  }
}

run "an_unrecognised_host_takes_a_repository_type" {
  # A new connection, in a state of its own, so the connection above is left as it is.
  command   = apply
  state_key = "an_unrecognised_host_takes_a_repository_type"

  variables {
    connections = {
      detections = {
        url             = "https://github.contoso.com/secops/detections"
        content_types   = ["customDetection"]
        repository_type = "gitHub"
      }
    }
  }

  assert {
    condition     = msgraph_resource_action.connect["detections"].body.repoType == "gitHub"
    error_message = "repository_type should be sent as given."
  }
}

run "an_unrecognised_host_without_a_type_is_refused" {
  command = plan

  variables {
    connections = {
      detections = {
        url           = "https://git.contoso.com/secops/detections"
        content_types = ["customDetection"]
      }
    }
  }

  expect_failures = [var.connections]
}

run "a_resource_group_scope_and_a_service_principal" {
  # A new connection, in a state of its own, so the connection above is left as it is.
  command   = apply
  state_key = "a_resource_group_scope_and_a_service_principal"

  variables {
    connections = {
      detections = {
        url                 = "https://github.com/contoso/detections"
        content_types       = ["customDetection"]
        deployment_scope_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-secops"
        deployment_identity = { application_id = "00000000-1111-2222-3333-444444444444" }
      }
    }
  }

  assert {
    condition     = msgraph_resource_action.connect["detections"].body.deploymentScope.scopeType == "resourceGroup" && msgraph_resource_action.connect["detections"].body.deploymentScope.id == "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-secops"
    error_message = "A resource group id should be sent as a resourceGroup scope."
  }

  assert {
    condition     = msgraph_resource_action.connect["detections"].body.deploymentIdentity["@odata.type"] == "#microsoft.graph.security.contentManagement.servicePrincipalDeploymentIdentity" && msgraph_resource_action.connect["detections"].body.deploymentIdentity.applicationId == "00000000-1111-2222-3333-444444444444"
    error_message = "An application id should be sent as a service principal deployment identity."
  }
}

run "a_management_group_scope_and_a_managed_identity" {
  # A new connection, in a state of its own, so the connection above is left as it is.
  command   = apply
  state_key = "a_management_group_scope_and_a_managed_identity"

  variables {
    connections = {
      detections = {
        url                 = "https://github.com/contoso/detections"
        content_types       = ["customDetection"]
        deployment_scope_id = "/providers/Microsoft.Management/managementGroups/contoso-secops"
        deployment_identity = { managed_identity_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-secops/providers/Microsoft.ManagedIdentity/userAssignedIdentities/id-content" }
      }
    }
  }

  assert {
    condition     = msgraph_resource_action.connect["detections"].body.deploymentScope.scopeType == "managementGroup"
    error_message = "A management group id should be sent as a managementGroup scope."
  }

  assert {
    condition     = msgraph_resource_action.connect["detections"].body.deploymentIdentity["@odata.type"] == "#microsoft.graph.security.contentManagement.managedIdentityDeploymentIdentity" && msgraph_resource_action.connect["detections"].body.deploymentIdentity.managedIdentityId == "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-secops/providers/Microsoft.ManagedIdentity/userAssignedIdentities/id-content"
    error_message = "A managed identity id should be sent as a managed identity deployment identity."
  }
}

run "modify_sends_the_name_and_description_without_the_token" {
  command = plan

  assert {
    condition     = msgraph_resource_action.modify["detections"].resource_url == "security/contentManagement/repositories/5f8d1c2e-3b4a-4c9d-9e10-2a3b4c5d6e7f" && msgraph_resource_action.modify["detections"].action == "microsoft.graph.security.contentManagement.modify"
    error_message = "Modify should be posted to the connection's own modify action."
  }

  assert {
    condition     = msgraph_resource_action.modify["detections"].body.displayName == "detections" && msgraph_resource_action.modify["detections"].body.description == ""
    error_message = "Modify should send the name, and an empty description when none is given."
  }

  assert {
    condition     = !can(msgraph_resource_action.modify["detections"].body.contentTypes) && !can(msgraph_resource_action.modify["detections"].body.accessCredential)
    error_message = "With the content types as Defender has them, modify should send neither them nor the token."
  }
}

run "changed_content_types_are_sent_with_the_token" {
  command = plan

  variables {
    connections = {
      detections = {
        url           = "https://github.com/contoso/detections"
        content_types = ["customDetection", "defenderWorkbook"]
      }
    }
  }

  assert {
    condition     = msgraph_resource_action.modify["detections"].body.contentTypes == tolist(["customDetection", "defenderWorkbook"])
    error_message = "Content types that differ from Defender's should be sent."
  }

  assert {
    condition     = nonsensitive(msgraph_resource_action.modify["detections"].body.accessCredential.token) == "test-token-not-a-secret"
    error_message = "Graph needs the token to change content types, so it should go with them."
  }
}

run "changed_content_types_without_a_token_are_refused" {
  command = plan

  variables {
    connections = {
      detections = {
        url           = "https://github.com/contoso/detections"
        content_types = ["defenderWorkbook"]
      }
    }
    access_tokens = {}
  }

  expect_failures = [msgraph_resource_action.modify]
}

run "the_token_can_be_left_out_once_connected" {
  command = plan

  variables {
    access_tokens = {}
  }

  assert {
    condition     = !can(msgraph_resource_action.modify["detections"].body.accessCredential) && msgraph_resource_action.disconnect["detections"].body == null
    error_message = "Without a token, nothing should need one: modify sends the name, and disconnect sends no body."
  }
}

run "disconnect_runs_on_destroy_and_cleans_up_with_the_token" {
  command = plan

  assert {
    condition     = msgraph_resource_action.disconnect["detections"].when == "destroy" && msgraph_resource_action.disconnect["detections"].action == "microsoft.graph.security.contentManagement.disconnect" && msgraph_resource_action.disconnect["detections"].resource_url == "security/contentManagement/repositories/5f8d1c2e-3b4a-4c9d-9e10-2a3b4c5d6e7f"
    error_message = "Disconnect should be posted to the connection's own disconnect action, and only on destroy."
  }

  assert {
    condition     = nonsensitive(msgraph_resource_action.disconnect["detections"].body.accessCredential.token) == "test-token-not-a-secret"
    error_message = "With a token, disconnect should send it, so Graph cleans up the repository."
  }
}

run "refresh_is_not_sent_unless_asked" {
  command = plan

  assert {
    condition     = length(msgraph_resource_action.refresh) == 0
    error_message = "Without refresh, the token should not be sent again."
  }
}

run "refresh_sends_the_token_again" {
  command = plan

  variables {
    connections = {
      detections = {
        url           = "https://github.com/contoso/detections"
        content_types = ["customDetection"]
        refresh       = "github-app-installed"
      }
    }
  }

  assert {
    condition     = msgraph_resource_action.refresh["detections"].action == "microsoft.graph.security.contentManagement.modify" && nonsensitive(msgraph_resource_action.refresh["detections"].body.accessCredential.token) == "test-token-not-a-secret"
    error_message = "Refresh should post modify with the token and nothing else."
  }

  assert {
    condition     = terraform_data.refresh["detections"].input == "github-app-installed"
    error_message = "The refresh value should be what triggers the refresh."
  }
}

run "refresh_without_a_token_is_refused" {
  command = plan

  variables {
    connections = {
      detections = {
        url           = "https://github.com/contoso/detections"
        content_types = ["customDetection"]
        refresh       = "github-app-installed"
      }
    }
    access_tokens = {}
  }

  expect_failures = [msgraph_resource_action.refresh]
}

run "what_graph_cannot_change_is_tracked_apart" {
  # A new connection, in a state of its own, so the connection above is left as it is.
  command   = apply
  state_key = "what_graph_cannot_change_is_tracked_apart"

  variables {
    connections = {
      detections = {
        url                 = "https://github.com/contoso/detections"
        branch              = "release"
        content_types       = ["customDetection"]
        display_name        = "Contoso detections"
        deployment_scope_id = "/providers/Microsoft.Management/managementGroups/contoso-secops"
      }
    }
  }

  override_data {
    target          = data.msgraph_resource.connection
    override_during = plan
    values = {
      output = {
        found         = 1
        display_name  = "Contoso detections"
        content_types = ["customDetection"]
      }
    }
  }

  assert {
    condition     = terraform_data.fixed["detections"].input.branch == "release" && terraform_data.fixed["detections"].input.url == "https://github.com/contoso/detections" && terraform_data.fixed["detections"].input.repository_type == "gitHub" && terraform_data.fixed["detections"].input.deployment_scope.scopeType == "managementGroup"
    error_message = "The settings Graph cannot modify should be the ones that reconnect the repository."
  }

  assert {
    condition     = !can(terraform_data.fixed["detections"].input.display_name) && !can(terraform_data.fixed["detections"].input.content_types)
    error_message = "The name and content types change in place, so they should not reconnect the repository."
  }
}

run "outputs_report_what_graph_has" {
  command = plan

  assert {
    condition     = output.connections["detections"].service_principal.app_id == "11111111-2222-3333-4444-555555555555" && output.connections["detections"].service_principal.object_id == "66666666-7777-8888-9999-000000000000"
    error_message = "The connections output should give the deployment identity, for a role assignment."
  }

  assert {
    condition     = output.connections["detections"].pull_request.state == "merged" && output.connections["detections"].last_deployment.result == "success"
    error_message = "The connections output should report the setup pull request and the last deployment."
  }

  assert {
    condition     = output.connections["detections"].workload_identity_federation == null
    error_message = "A part Graph does not return should be null."
  }
}

run "a_connection_removed_outside_terraform_fails_the_plan" {
  command = plan

  override_data {
    target          = data.msgraph_resource.connection
    override_during = plan
    values = {
      output = { found = 0 }
    }
  }

  expect_failures = [data.msgraph_resource.connection]
}

run "an_open_setup_pull_request_warns" {
  command = plan

  override_data {
    target          = data.msgraph_resource.connection
    override_during = plan
    values = {
      output = {
        found         = 1
        display_name  = "detections"
        content_types = ["customDetection"]
        pull_request  = { state = "open", url = "https://github.com/contoso/detections/pull/1" }
      }
    }
  }

  expect_failures = [check.setup_pull_requests_merged]
}

run "a_failed_deployment_warns" {
  command = plan

  override_data {
    target          = data.msgraph_resource.connection
    override_during = plan
    values = {
      output = {
        found         = 1
        display_name  = "detections"
        content_types = ["customDetection"]
        last_deployment = {
          deploymentFetchStatus = "success"
          run                   = { deploymentResult = "failed", deploymentLogsUrl = "https://github.com/contoso/detections/actions/runs/2" }
        }
      }
    }
  }

  expect_failures = [check.last_deployments_succeeded]
}

run "an_unreadable_deployment_status_warns" {
  command = plan

  override_data {
    target          = data.msgraph_resource.connection
    override_during = plan
    values = {
      output = {
        found           = 1
        display_name    = "detections"
        content_types   = ["customDetection"]
        last_deployment = { deploymentFetchStatus = "unauthorized" }
      }
    }
  }

  expect_failures = [check.deployment_status_readable]
}

run "a_rename_in_the_portal_warns" {
  command = plan

  override_data {
    target          = data.msgraph_resource.connection
    override_during = plan
    values = {
      output = {
        found         = 1
        display_name  = "Renamed by hand"
        content_types = ["customDetection"]
      }
    }
  }

  expect_failures = [check.names_match]
}

run "expiring_deployment_credentials_warn" {
  command = plan

  override_data {
    target          = data.msgraph_resource.connection
    override_during = plan
    values = {
      output = {
        found             = 1
        display_name      = "detections"
        content_types     = ["customDetection"]
        service_principal = { appId = "11111111-2222-3333-4444-555555555555", credentialsExpireDateTime = "2020-01-01T00:00:00Z" }
      }
    }
  }

  expect_failures = [check.deployment_credentials_current]
}

run "an_unknown_content_type_is_refused" {
  command = plan

  variables {
    connections = {
      detections = { url = "https://github.com/contoso/detections", content_types = ["analyticsRule"] }
    }
  }

  expect_failures = [var.connections]
}

run "no_content_types_is_refused" {
  command = plan

  variables {
    connections = {
      detections = { url = "https://github.com/contoso/detections", content_types = [] }
    }
  }

  expect_failures = [var.connections]
}

run "the_same_repository_and_branch_twice_is_refused" {
  command = plan

  variables {
    connections = {
      detections = { url = "https://github.com/contoso/detections", content_types = ["customDetection"] }
      workbooks  = { url = "https://github.com/Contoso/Detections/", content_types = ["defenderWorkbook"] }
    }
    access_tokens = {}
  }

  expect_failures = [var.connections]
}

run "a_plain_http_url_is_refused" {
  command = plan

  variables {
    connections = {
      detections = { url = "http://github.com/contoso/detections", content_types = ["customDetection"] }
    }
  }

  expect_failures = [var.connections]
}

run "both_kinds_of_deployment_identity_are_refused" {
  command = plan

  variables {
    connections = {
      detections = {
        url           = "https://github.com/contoso/detections"
        content_types = ["customDetection"]
        deployment_identity = {
          application_id      = "00000000-1111-2222-3333-444444444444"
          managed_identity_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-secops/providers/Microsoft.ManagedIdentity/userAssignedIdentities/id-content"
        }
      }
    }
  }

  expect_failures = [var.connections]
}

run "a_subscription_scope_is_refused" {
  command = plan

  variables {
    connections = {
      detections = {
        url                 = "https://github.com/contoso/detections"
        content_types       = ["customDetection"]
        deployment_scope_id = "/subscriptions/00000000-0000-0000-0000-000000000000"
      }
    }
  }

  expect_failures = [var.connections]
}

run "a_token_for_no_connection_is_refused" {
  command = plan

  variables {
    access_tokens = {
      detections = "test-token-not-a-secret"
      typo       = "test-token-not-a-secret"
    }
  }

  expect_failures = [var.access_tokens]
}

run "an_empty_token_is_refused" {
  command = plan

  variables {
    access_tokens = {
      detections = " "
    }
  }

  expect_failures = [var.access_tokens]
}
