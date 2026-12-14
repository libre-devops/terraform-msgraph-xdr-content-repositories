output "connections" {
  description = "Each connection, with the deployment identity, setup pull request and last deployment Graph reports."
  value       = module.xdr_content_repositories.connections
}

output "ids" {
  description = "Map of connection key to the id Graph gave it."
  value       = module.xdr_content_repositories.ids
}
