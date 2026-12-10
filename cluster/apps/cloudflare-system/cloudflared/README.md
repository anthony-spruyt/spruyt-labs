# Cloudflared - Cloudflare Tunnel Connector

## Overview

Runs the connectors for the `spruyt-labs-01` tunnel, the only public ingress path into the cluster. Public hostnames reach Traefik through it; the Flux GitHub webhook bypasses Traefik and goes straight to the notification-controller.

## Prerequisites

- Tunnel, ingress routes and their proxied CNAMEs are managed in [`infra/terraform/cloudflare/`](../../../../infra/terraform/cloudflare/README.md). The tunnel is remote-managed (`config_src = "cloudflare"`), so the pods run with only a token and no local ingress config.
- Connector token (`spruyt-labs-01-token`) lives in `app/cloudflared-secrets.sops.yaml`. Terraform ignores `tunnel_secret`, so rotating it is a manual dashboard step followed by a SOPS update here; see [Rotating the connector token](#rotating-the-connector-token).

## Operations

To add a public hostname, add an entry to `local.tunnel_routes` in `infra/terraform/cloudflare/tunnel.tf`. Do not edit routes in the Cloudflare dashboard; the next Terraform apply reverts them.

A new route whose backend is not Traefik also needs an egress rule for cloudflared in `cluster/apps/cloudflare-system/network-policies.yaml` (the Flux webhook route is the existing example).

### Rotating the connector token

1. Refresh the `spruyt-labs-01` tunnel token in the Cloudflare Zero Trust dashboard and copy the new token.
2. Run `sops cluster/apps/cloudflare-system/cloudflared/app/cloudflared-secrets.sops.yaml` and paste the token as-is under `stringData`, key `spruyt-labs-01-token`. Under `data:` it would need base64 encoding, and a raw token there crashes the pods with `Provided Tunnel token not valid`.
3. Commit and push. The Flux webhook arrives through this tunnel, so if the connectors are down Flux never hears the push. Pull it by hand:

   ```bash
   flux reconcile source git flux-system
   flux reconcile kustomization cloudflared -n flux-system
   ```

4. Reloader restarts the pods when the Secret changes. Check they are Ready with `kubectl -n cloudflare-system get pods`, and that the tunnel lists only the new connectors in the dashboard.

## Troubleshooting

1. **New hostname returns 404 from Cloudflare**
   - **Cause**: The `cloudflare` Terraform Cloud run has not applied, or the route sits below a broader match - ingress rules are matched top-down.
   - **Fix**: Check the latest run applied, and route order in `tunnel.tf`.

## References

- [Cloudflare Tunnel](https://developers.cloudflare.com/cloudflare-one/connections/connect-networks/)
