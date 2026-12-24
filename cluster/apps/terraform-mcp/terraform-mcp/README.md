# terraform-mcp - HCP Terraform MCP Server

## Overview

Gives agents read access to TFC workspaces, runs and plan/apply logs, and lets them apply, discard or cancel runs. Our workspaces are VCS-driven, so the `terraform` CLI can't apply them. Served behind the LiteLLM MCP gateway; the only ingress this pod accepts is from LiteLLM.

## Prerequisites

- `TFE_TOKEN` in `app/terraform-mcp-secrets.sops.yaml` is an **owners** team token created in HCP Terraform (see Operations). The free TFC plan has no custom teams, so no narrower token can apply runs.

## Operations

- Declared as `mcp_servers.terraform` in the LiteLLM `config.yaml`, pointing at `http://terraform-mcp.terraform-mcp.svc:8080/mcp`; see [litellm README](../../litellm/README.md#mcp-servers). `ENABLE_TF_OPERATIONS=true` and `--toolsets=all` expose every tool, including deletes and `force_unlock_workspace`. Restrict tools per key or team with LiteLLM access groups, not in this pod.

- **Create or rotate the token** (also needed before it expires):

  1. In HCP Terraform, open Organization settings -> API tokens -> Team Tokens. Create a token for team `owners` with description `terraform-mcp` and an expiry date. Descriptions are unique per team, so when rotating, delete the existing `terraform-mcp` token first; its TFC tools fail until the steps below are done.
  2. From the repo root, run `sops cluster/apps/terraform-mcp/terraform-mcp/app/terraform-mcp-secrets.sops.yaml` and set `TFE_TOKEN`.
  3. Commit, push, and once Flux has reconciled, restart the deployment:

     ```bash
     kubectl rollout restart deployment/terraform-mcp -n terraform-mcp
     ```

## Troubleshooting

1. **Every TFC tool returns 401**
   - **Cause**: The team token expired or was deleted.
   - **Fix**: Follow the create or rotate steps above.

## References

- [terraform-mcp-server GitHub](https://github.com/hashicorp/terraform-mcp-server)
- [Terraform MCP server docs](https://developer.hashicorp.com/terraform/mcp-server)
