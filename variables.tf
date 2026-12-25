variable "access_tokens" {
  description = <<DESC
Personal access tokens for the source-control provider, keyed like connections. Graph needs one to
connect a repository, to change a connection's content types, and to refresh a connection; it also
uses one, when given, to clean up the repository on disconnect. Between those it is not used, so a
token may be left out once a connection exists. Graph never returns a token, but the msgraph
provider has no write-only arguments, so a token given here is kept in Terraform state: use a
fine-grained token for the one repository with a short expiry, and protect the state.
DESC
  type        = map(string)
  default     = {}
  nullable    = false
  sensitive   = true

  validation {
    condition     = alltrue([for k in keys(var.access_tokens) : contains(keys(var.connections), k)])
    error_message = "access_tokens has a key that is not in connections: key each token like the connection it is for."
  }

  validation {
    condition     = alltrue([for k, t in var.access_tokens : try(length(trimspace(t)) > 0, false)])
    error_message = "access_tokens holds an empty token: leave the key out instead."
  }
}

variable "api_version" {
  description = <<DESC
Microsoft Graph API version for every call. Repository connections are beta only, so the default is
beta; move to v1.0 when Microsoft promotes the API.
DESC
  type        = string
  default     = "beta"

  validation {
    condition     = contains(["beta", "v1.0"], var.api_version)
    error_message = "api_version must be beta or v1.0."
  }
}

variable "connections" {
  description = <<DESC
Source-control repositories connected to Microsoft Defender, which deploys the security content in
them as code (Content management, Repositories, in the portal). Keyed by a name of your choosing
that stays put: the key is how the module tracks a connection, so renaming one is a display_name
change and renaming a key reconnects. Each takes:

- url: the repository's https URL, on github.com or Azure DevOps.
- branch: the branch content deploys from. Default main.
- content_types: what the connection deploys: customDetection, defenderWorkbook,
  defenderAutomationRule, defenderAutomationPlaybook or defenderAutomationIntegration.
- display_name: the name the portal shows. Default the key.
- description: free text.
- repository_type: gitHub or azureDevOps. Default worked out from the url; set it for a host the
  module does not recognise.
- deployment_scope_id: the Azure resource group or management group the content deploys to, as a
  resource id. Unset uses Defender's default.
- deployment_identity: the identity that deploys, either application_id (a service principal's
  client id) or managed_identity_id (a user-assigned managed identity's resource id). Unset uses an
  identity Defender manages.
- refresh: any value. Setting or changing it sends the access token again, which republishes the
  connection and picks up the Azure-Sentinel GitHub App when it was installed after connecting.

Graph cannot change a connection's url, branch, repository type, deployment scope or deployment
identity, so changing one disconnects the repository and connects it again. display_name,
description and content_types change in place.
DESC
  type = map(object({
    url                 = string
    branch              = optional(string, "main")
    content_types       = list(string)
    display_name        = optional(string)
    description         = optional(string)
    repository_type     = optional(string)
    deployment_scope_id = optional(string)
    deployment_identity = optional(object({
      application_id      = optional(string)
      managed_identity_id = optional(string)
    }))
    refresh = optional(string)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for k, c in var.connections : can(regex("^https://[^/\\s]+/\\S+$", c.url))])
    error_message = "Each connection's url must be the repository's https URL, such as https://github.com/contoso/detections."
  }

  validation {
    condition = alltrue([
      for k, c in var.connections : c.repository_type != null || can(regex("^https://(github\\.com|dev\\.azure\\.com|[^/]+\\.visualstudio\\.com)/", lower(c.url)))
    ])
    error_message = "A connection's url is not on github.com or Azure DevOps: set its repository_type to gitHub or azureDevOps."
  }

  validation {
    condition     = alltrue([for k, c in var.connections : c.repository_type == null || contains(["gitHub", "azureDevOps"], coalesce(c.repository_type, "-"))])
    error_message = "repository_type must be gitHub or azureDevOps."
  }

  validation {
    condition     = alltrue([for k, c in var.connections : length(trimspace(c.branch)) > 0])
    error_message = "A connection's branch is empty: leave it out for main."
  }

  validation {
    condition     = alltrue([for k, c in var.connections : length(c.content_types) > 0 && length(distinct(c.content_types)) == length(c.content_types)])
    error_message = "Each connection needs at least one content type, and none twice."
  }

  validation {
    condition = alltrue(flatten([
      for k, c in var.connections : [
        for t in c.content_types : contains(["customDetection", "defenderWorkbook", "defenderAutomationRule", "defenderAutomationPlaybook", "defenderAutomationIntegration"], t)
      ]
    ]))
    error_message = "content_types takes customDetection, defenderWorkbook, defenderAutomationRule, defenderAutomationPlaybook and defenderAutomationIntegration."
  }

  validation {
    condition     = length(distinct([for k, c in var.connections : "${lower(trimsuffix(c.url, "/"))}#${c.branch}"])) == length(var.connections)
    error_message = "Two connections name the same repository and branch, which Defender refuses."
  }

  validation {
    condition = alltrue([
      for k, c in var.connections : c.deployment_scope_id == null || can(regex("(?i)^(/subscriptions/[0-9a-f-]{36}/resourceGroups/[^/]+|/providers/Microsoft\\.Management/managementGroups/[^/]+)$", coalesce(c.deployment_scope_id, "-")))
    ])
    error_message = "deployment_scope_id must be a resource group id (/subscriptions/{id}/resourceGroups/{name}) or a management group id (/providers/Microsoft.Management/managementGroups/{id})."
  }

  validation {
    condition = alltrue([
      for k, c in var.connections : c.deployment_identity == null || (try(c.deployment_identity.application_id, null) == null) != (try(c.deployment_identity.managed_identity_id, null) == null)
    ])
    error_message = "A deployment_identity sets exactly one of application_id and managed_identity_id."
  }

  validation {
    condition = alltrue([
      for k, c in var.connections : try(c.deployment_identity.application_id, null) == null || can(regex("^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$", try(c.deployment_identity.application_id, "")))
    ])
    error_message = "deployment_identity.application_id must be the service principal's application (client) id, a GUID."
  }

  validation {
    condition = alltrue([
      for k, c in var.connections : try(c.deployment_identity.managed_identity_id, null) == null || can(regex("(?i)^/subscriptions/[0-9a-f-]{36}/resourceGroups/[^/]+/providers/Microsoft\\.ManagedIdentity/userAssignedIdentities/[^/]+$", try(c.deployment_identity.managed_identity_id, "")))
    ])
    error_message = "deployment_identity.managed_identity_id must be a user-assigned managed identity's resource id."
  }
}

variable "retry_error_message_regex" {
  description = <<DESC
Regular expressions for errors from Graph to retry on, beyond the ones the provider always retries
(408, 429 and 5xx). Null or an empty list retries only those. Each is looked for in the status, the
error code and the message of an answer that failed, such as "does not exist". One that fits a 404
makes a refresh of something deleted outside Terraform wait until the read timeout.
DESC
  type        = list(string)
  default     = null
}

variable "timeouts" {
  description = "Timeouts for each call's create, read and delete, as Go durations such as 5m. Unset keys use the provider's defaults."
  type = object({
    create = optional(string)
    delete = optional(string)
    read   = optional(string)
  })
  default  = {}
  nullable = false
}
