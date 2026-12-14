variable "access_tokens" {
  description = "Personal access tokens keyed like the connections (detections for GitHub, automation for Azure DevOps). Kept in state: give them a short expiry."
  type        = map(string)
  default     = {}
  sensitive   = true
}

variable "azure_devops_repository_url" {
  description = "An Azure DevOps repository to connect for automation content. Null connects none."
  type        = string
  default     = null
}

variable "deployment_application_id" {
  description = "The application (client) id of a service principal to deploy GitHub content with. Null uses an identity Defender manages."
  type        = string
  default     = null
}

variable "deployment_scope_id" {
  description = "The resource group or management group id GitHub content deploys to. Null uses Defender's default."
  type        = string
  default     = null
}

variable "github_repository_url" {
  description = "A GitHub repository to connect for custom detections and workbooks. Null connects none, so the example applies anywhere."
  type        = string
  default     = null
}

variable "refresh" {
  description = "Set or change it, with the token given, to send the GitHub connection's token again."
  type        = string
  default     = null
}
