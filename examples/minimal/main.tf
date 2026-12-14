module "xdr_content_repositories" {
  source = "../.."

  # The smallest valid call: one GitHub repository deploying custom detections, with Defender's
  # default scope and identity. Repositories belong to each organisation, so the URL and the token
  # come in as variables, and with none given the example connects nothing.
  connections = var.repository_url == null ? {} : {
    detections = {
      url           = var.repository_url
      content_types = ["customDetection"]
    }
  }

  access_tokens = var.access_token == null ? {} : { detections = var.access_token }
}
