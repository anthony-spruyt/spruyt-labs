# db-mcp - Read-only Database MCP Server

## Overview

One pod that gives agents read-only SQL access through the LiteLLM MCP gateway, so debugging a database needs no `kubectl exec` and no credential handling. DBHub serves every Postgres source from one process.

LiteLLM's built-in catalog entry for Postgres is not usable: the LiteLLM image has no `npx` and `@modelcontextprotocol/server-postgres` is deprecated.

## Operations

### Endpoints

| LiteLLM server | URL                                 | Backs                                                         |
| -------------- | ----------------------------------- | ------------------------------------------------------------- |
| `postgres`     | `http://db-mcp.db-mcp.svc:8080/mcp` | Postgres: `temporal`, `temporal_visibility`, `agent_platform` |

With more than one source, DBHub suffixes each tool with the source id (`execute_sql_temporal`, `search_objects_temporal_visibility`); add new ones to `allowed_tools` in the LiteLLM `config.yaml` when a source is added.

The server is declared in the LiteLLM `config.yaml` (`mcp_servers.postgres`) - see [litellm README](../../litellm/README.md#mcp-servers). Restrict it to its read tools with LiteLLM's tool allowlist.

### Security model

Access is controlled in three layers:

1. `allow-litellm-ingress` CNP - only the LiteLLM proxy reaches the pod.
2. A read-only database login per source (below) - writes fail at the database.
3. The LiteLLM tool allowlist.

DBHub's `readonly = true` is defence in depth; the role itself must be read-only.

Read-only still means readable: whatever a source holds can land in an agent's context and the LLM provider's logs. Databases that store credentials (`coder`, `authentik`) are deliberately not sources. `pg_read_all_data` cannot exclude tables.

### Credentials - one copy per password

Each database owns its `mcp` password; nothing is stored in SOPS for this app.

| Source                                  | Login                                                 | Generated into (owner ns)               | Synced to `db-mcp` |
| --------------------------------------- | ----------------------------------------------------- | --------------------------------------- | ------------------ |
| temporal Postgres (all three databases) | CNPG managed role `mcp`, member of `pg_read_all_data` | `temporal-cnpg-mcp` (`temporal-system`) | `db-mcp-temporal`  |

Passwords come from an ESO `Password` generator with `refreshPolicy: CreatedOnce`, so they are generated once and not refreshed on a timer. The template adds the `sl_` prefix (64 alphanumerics after it), so the LiteLLM secret-masking middleware recognises them as ours.

To rotate, delete both the `<cluster>-mcp` Secret and ExternalSecret (they share a name); Flux recreates the ExternalSecret, which generates a new password, and CNPG applies it to the role. `db-mcp` restarts when its synced copy changes (within 5 minutes).

### Adding a database

Postgres (same pattern as temporal):

1. In the owning app: `Password` generator + `ExternalSecret` (basic-auth, `cnpg.io/reload` label), a `managed.roles` entry `mcp` in `pg_read_all_data`, a Role/RoleBinding letting `db-mcp`'s reader ServiceAccount read that one secret, and a CNP allowing ingress from `db-mcp`.
2. Here: ServiceAccount + `SecretStore` + `ExternalSecret` in `secret-stores.yaml`, an egress CNP, a `[[sources]]` + `[[tools]]` block in `dbhub.toml` and the password env var on the `dbhub` container.
3. In the LiteLLM `config.yaml`, add the new source's `execute_sql_<id>` and `search_objects_<id>` tools to `mcp_servers.postgres.allowed_tools`.

## Troubleshooting

1. **DBHub 403 "Host ... is not allowed"**

   - **Cause**: LiteLLM called the pod by a hostname not in `--allowed-hosts`.
   - **Fix**: register the server with the exact `db-mcp.db-mcp.svc` host shown above.

2. **`password authentication failed for user "mcp"`**

   - **Cause**: CNPG had not applied the role password yet, or the generated secret was recreated after the role was set.
   - **Fix**: check the Cluster's managed roles status with `kubectl cnpg status <cluster> -n <namespace>`.

## References

- [DBHub](https://github.com/bytebase/dbhub)
- [CNPG declarative role management](https://cloudnative-pg.io/documentation/current/declarative_role_management/)
- [ESO Password generator](https://external-secrets.io/latest/api/generator/password/)
