terraform {
  required_version = ">= 1.8.0"

  required_providers {
    cloudflare = {
      source  = "cloudflare/cloudflare"
      version = "~> 5.0"
    }
  }
}

provider "cloudflare" {}

resource "cloudflare_zero_trust_access_application" "book" {
  account_id                = var.cloudflare_account_id
  name                      = var.app_name
  domain                    = var.book_domain
  type                      = "self_hosted"
  session_duration          = var.session_duration
  auto_redirect_to_identity = false
}

resource "cloudflare_zero_trust_access_policy" "readers" {
  account_id = var.cloudflare_account_id
  name       = "${var.app_name} readers"
  decision   = "allow"

  include = [
    for email in var.allowed_emails : {
      email = {
        email = email
      }
    }
  ]
}
