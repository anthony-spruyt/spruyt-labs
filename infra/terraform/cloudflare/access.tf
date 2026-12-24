data "cloudflare_zero_trust_organization" "this" {
  account_id = var.cloudflare_account_id
}

locals {
  access_team_name = trimsuffix(data.cloudflare_zero_trust_organization.this.auth_domain, ".cloudflareaccess.com")
}

removed {
  from = cloudflare_zero_trust_access_service_token.litellm_ci

  lifecycle {
    destroy = false
  }
}

# The name filter also matches partial names, and the lookup errors unless exactly one token matches
data "cloudflare_zero_trust_access_service_token" "litellm_ci" {
  account_id = var.cloudflare_account_id

  filter = {
    name = "litellm-ci"
  }

  lifecycle {
    postcondition {
      condition     = self.name == "litellm-ci"
      error_message = "The service token named exactly litellm-ci was not found."
    }
  }
}

resource "cloudflare_zero_trust_access_policy" "litellm_ci" {
  account_id = var.cloudflare_account_id
  name       = "litellm-ci-service-token"
  decision   = "non_identity"

  include = [
    {
      service_token = { token_id = data.cloudflare_zero_trust_access_service_token.litellm_ci.id }
    },
  ]
}

resource "cloudflare_zero_trust_access_application" "litellm" {
  account_id           = var.cloudflare_account_id
  name                 = "litellm-ci"
  type                 = "self_hosted"
  domain               = local.litellm_host
  app_launcher_visible = false

  service_auth_401_redirect = true

  policies = [
    {
      id         = cloudflare_zero_trust_access_policy.litellm_ci.id
      precedence = 1
    },
  ]
}
