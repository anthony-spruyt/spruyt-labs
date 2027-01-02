# Cloudflare Terraform Workspace

## Overview

Manages the Cloudflare zone and tunnel that front the cluster. Runs in the `cloudflare` Terraform Cloud workspace, created by [`workspace-factory`](../workspace-factory).

The repo is public, so the account ID, zone name, and domain-identifying DNS tokens are passed in as sensitive TFC variables. Nothing here should contain the real domain.

## What is managed

| File                | Resources                                                                                  |
| ------------------- | ------------------------------------------------------------------------------------------ |
| `tunnel.tf`         | Tunnel `spruyt-labs-01`, its remote ingress config, and one proxied CNAME per route        |
| `access.tf`         | Access application and policy that gate the `litellm` host for CI                          |
| `dns.tf`            | Static DNS records (Brevo, SPF, DMARC, site verification, Home Assistant, game servers)    |
| `rulesets.tf`       | Custom firewall rules, rate limiting, cache rules, redirect rules                          |
| `zone-settings.tf`  | Security and TLS zone settings                                                             |
| `bot-management.tf` | Bot Fight Mode off and managed robots.txt on (other bot settings are set in the dashboard) |

Authentik admin paths are limited to the home IPs in `home_ip` by a Cloudflare WAF rule (`rulesets.tf`). The same variable must hold exactly one bare IPv4, which the DNS-only game records (`enshrouded`, `minecraft`) in `dns.tf` point at.

The Cloudflare Free plan caps custom firewall rules at 5, so new conditions get folded into existing rules. The current five, in order:

1. Allow GitHub Webhooks (skip rule for the `flux-webhook` and `hooks` hosts)
2. Block non-AU traffic, bots, and non-API LiteLLM paths. The blog host skips the country check, and bots in the verified categories Search Engine Crawler, Feed Fetcher and Page Preview pass on it, as does Google's verified URL Inspection tool (`Google-InspectionTool`, category Security)
3. AI Crawl Control - Block AI bots by User Agent (`[CF AI Audit]`, linked to the dashboard)
4. Block Authentik admin paths outside home
5. Managed challenge for the cloud and hosting ASNs in `local.challenged_asns`. The `litellm` host is gated by Cloudflare Access (see the LiteLLM section below), and the blog host skips the challenge

Terraform manages Bot Fight Mode (disabled) and managed robots.txt (enabled) in `bot-management.tf`; the other bot settings are set in the dashboard. On the `litellm` host only the model API paths listed below pass, and Cloudflare Access gates it.

The blog host is the zone apex. Besides the exemptions above, `rulesets.tf` also holds:

- A cache rule for the blog host that respects origin cache headers and does not store 5xx responses
- A redirect rule that sends `www` to the apex with a 301, keeping the path and query string

## LiteLLM external access for CI

GitHub-hosted runners reach the `litellm` host through the tunnel. On the LAN the same hostname resolves straight to Traefik, so none of this applies there.

- `rulesets.tf`: from the internet only `/v1/messages`, `/v1/messages/count_tokens`, `/v1/chat/completions` and `/health/liveliness` pass (lower-cased, URL-decoded exact match). This lives in the "Block non-AU traffic, bots, and non-API LiteLLM paths" rule, whose country condition skips this host; the bot condition still applies.
- `access.tf`: a self-hosted Access application on the host whose only policy allows the `litellm-ci` service token (`non_identity` decision).
- Prerequisite: create the service token `litellm-ci`, with a non-expiring duration, in Cloudflare Zero Trust (Access, service tokens). Terraform looks it up by name. Rotate it there, then update the CI secrets.
- `tunnel.tf`: the `litellm` ingress rule and CNAME `depends_on` the Access application and the firewall ruleset, so a failed create of either leaves the host unrouted. This also orders every other route change after them.
- CI secrets hold the token's `CF-Access-Client-Id` / `CF-Access-Client-Secret` values; see the [LiteLLM README](../../../cluster/apps/litellm/README.md#external-access-for-ci). Cloudflare shows the client secret when the token is created or rotated, and the `litellm_ci_access_client_id` output also holds the client ID.

`tunnel.tf` also gives the `litellm` route a path regex, so cloudflared answers 404 for any other path, and enables `origin_request.access` with the Access application's audience tag, so cloudflared itself rejects requests without a valid Access token. The team name comes from the `cloudflare_zero_trust_organization` data source.

The "Allow GitHub Webhooks" rule applies only to the `flux-webhook` and `hooks` hosts (the Flux Receiver and the agent-platform Intake webhook), so every other host's rules always apply, and lists GitHub's published `hooks` ranges (`gh api meta`). Refresh it when that list changes.

## What is not managed

- **Email Routing** MX and DKIM records (read-only, owned by Email Routing) and routing rules (contain personal addresses). Manage in the dashboard.
- **cert-manager DNS01 API token** (`solver-secrets`). Creating API tokens needs token-admin permissions this workspace does not have. Create it by hand with `Zone:DNS:Edit` and `Zone:Read`.
- **Tunnel secret**. `tunnel_secret` is ignored; the connector token lives in `cluster/apps/cloudflare-system/cloudflared/app/cloudflared-secrets.sops.yaml`.
- **Access service token `litellm-ci`**. Created by hand in Zero Trust; `access.tf` only looks it up.
- **external-dns** does not touch Cloudflare (it only writes to Technitium), so there is no record ownership conflict.

## Variables

Set on the `workspace-factory` TFC workspace, which copies them to this workspace as write-only values (never stored in the factory state or plan). After changing any of them, bump `cloudflare_tfc_variables_version` in [`variables.auto.tfvars`](../workspace-factory/variables.auto.tfvars) so the next factory apply pushes the new values:

| workspace-factory variable    | This workspace          | Notes                         |
| ----------------------------- | ----------------------- | ----------------------------- |
| `cloudflare_api_token`        | `CLOUDFLARE_API_TOKEN`  | env, sensitive                |
| `cloudflare_account_id`       | `cloudflare_account_id` | sensitive                     |
| `cloudflare_zone_name`        | `zone_name`             | sensitive                     |
| `cloudflare_home_ip`          | `home_ip`               | sensitive                     |
| `cloudflare_dns_verification` | `dns_verification`      | sensitive HCL map, keys below |

When the home IP changes, update `cloudflare_home_ip` on workspace-factory, bump `cloudflare_tfc_variables_version`, then run the workspace-factory apply followed by the `cloudflare` apply.

A workspace-factory apply does not start a run here. Push a change under this directory to start one: **New run** in the HCP Terraform UI reuses the last code it received, which can be older than `main`.

`dns_verification` keys: `brevo_code`, `google_site`, `microsoft`, `twilio`, `dmarc_cloudflare_rua`, `nabu_casa_remote_ui_id`. Values are the token parts only (no `brevo-code:` / `MS=` prefixes, no `@dmarc-reports.cloudflare.net` suffix).

### API token permissions

- Account: `Cloudflare Tunnel:Edit`, `Access: Apps and Policies:Edit`, `Access: Service Tokens:Read`, `Access: Organizations, Identity Providers, and Groups:Read`
- Zone: `Zone:Read`, `DNS:Edit`, `Zone Settings:Edit`, `Zone WAF:Edit`, `Cache Rules:Edit`, `Single Redirect:Edit`, `Bot Management:Edit`

## Adding a tunnel route

Add an entry to `local.tunnel_routes` in `tunnel.tf`. That creates both the ingress rule and the proxied CNAME. Do not add routes in the dashboard; the next apply will remove them.

Order matters: cloudflared matches ingress rules top-down, and the `http_status:404` catch-all is always appended last.
