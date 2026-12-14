variable "access_token" {
  description = "A fine-grained personal access token for the repository, needed to connect it. Kept in state: give it a short expiry."
  type        = string
  default     = null
  sensitive   = true
}

variable "repository_url" {
  description = "The GitHub repository to connect, such as https://github.com/contoso/detections. Null connects nothing, so the example applies anywhere."
  type        = string
  default     = null
}
