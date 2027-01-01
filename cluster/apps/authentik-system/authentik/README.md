# authentik - Identity Provider

## Overview

Single sign-on for every web UI in the cluster. All providers, applications and groups are declared as blueprints in `app/blueprints/`; nothing is configured by hand in the Authentik UI. This README is the reference for wiring a new app into SSO (OAuth2, proxy/forward-auth, or SAML) and for the OAuth client-secret rotation job.

Paths below starting with `app/` are relative to this directory; other paths are relative to `cluster/apps/`.

Admin UI and admin API paths on the public host are limited by a Cloudflare WAF rule in `infra/terraform/cloudflare/rulesets.tf`.

## Database Credentials

The `authentik` Postgres login is ESO-generated (`sl_` prefix) into `authentik-cnpg-owner` by `app/cnpg-roles-eso.yaml`; nothing is in SOPS and superuser access is off. `bootstrap.initdb.secret` points CNPG at it, so CNPG no longer generates `authentik-cnpg-cluster-app`.

The database is deliberately not a db-mcp source: it holds sessions, tokens and provider secrets. Use `kubectl cnpg psql authentik-cnpg-cluster -n authentik-system`.

To rotate, delete both the Secret and the ExternalSecret (`kubectl -n authentik-system delete secret,externalsecret authentik-cnpg-owner`). Flux recreates the ExternalSecret with a new password and CNPG applies it. Then `kubectl -n authentik-system rollout restart deploy -l app.kubernetes.io/name=authentik` - Reloader ignores a recreated Secret. Logins fail until the pods restart.

## Adding SSO Integration (Blueprints)

### Step 1: Create Blueprint

Create `app/blueprints/<app>-sso.yaml`:

```yaml
# yamllint disable-file
version: 1
metadata:
  name: <App> SSO
entries:
  - id: <app>_admins_group
    model: authentik_core.group
    identifiers:
      name: <App> Admins
    attrs:
      name: <App> Admins

  - id: <app>_provider
    model: authentik_providers_oauth2.oauth2provider
    identifiers:
      name: <App>
    attrs:
      authorization_flow:
        !Find [
          authentik_flows.flow,
          [slug, "default-provider-authorization-implicit-consent"],
        ]
      invalidation_flow:
        !Find [
          authentik_flows.flow,
          [slug, "default-provider-invalidation-flow"],
        ]
      client_type: confidential
      redirect_uris:
        - url: https://<app>.lan.${EXTERNAL_DOMAIN}/oauth/callback
          matching_mode: strict
      client_id: !Env <APP>_OAUTH_CLIENT_ID
      client_secret: !Env <APP>_OAUTH_CLIENT_SECRET
      property_mappings:
        - !Find [
            authentik_core.propertymapping,
            [name, "authentik default OAuth Mapping: OpenID 'openid'"],
          ]
        - !Find [
            authentik_core.propertymapping,
            [name, "authentik default OAuth Mapping: OpenID 'profile'"],
          ]
        - !Find [
            authentik_core.propertymapping,
            [name, "authentik default OAuth Mapping: OpenID 'email'"],
          ]

  - id: <app>_application
    model: authentik_core.application
    identifiers:
      slug: <app>
    attrs:
      name: <App>
      provider: !KeyOf <app>_provider
      meta_launch_url: https://<app>.lan.${EXTERNAL_DOMAIN}

  # Policy binding to restrict access to group members only
  - model: authentik_policies.policybinding
    identifiers:
      target: !KeyOf <app>_application
      order: 0
    attrs:
      group: !KeyOf <app>_admins_group
      negate: false
      enabled: true
      timeout: 30
```

### Step 2: Create Dedicated OAuth Secret

Create a separate SOPS-encrypted secret for least-privilege cross-namespace access.

Generate credentials:

```bash
openssl rand -hex 32  # client_id
openssl rand -hex 32  # client_secret (the rotation job replaces it with sl_ + 64 alphanumerics)
```

Create `app/authentik-<app>-oauth.sops.yaml`:

```yaml
apiVersion: v1
kind: Secret
metadata:
  name: authentik-<app>-oauth
  namespace: authentik-system
stringData:
  <APP>_OAUTH_CLIENT_ID: <generated>
  <APP>_OAUTH_CLIENT_SECRET: <generated>
```

Add to `app/kustomization.yaml` resources:

```yaml
- ./authentik-<app>-oauth.sops.yaml
```

### Step 3: Mount in Authentik

Add to `app/values.yaml` under `global.env`:

```yaml
- name: <APP>_OAUTH_CLIENT_ID
  valueFrom:
    secretKeyRef:
      name: authentik-<app>-oauth
      key: <APP>_OAUTH_CLIENT_ID
- name: <APP>_OAUTH_CLIENT_SECRET
  valueFrom:
    secretKeyRef:
      name: authentik-<app>-oauth
      key: <APP>_OAUTH_CLIENT_SECRET
```

**IMPORTANT:** Update BOTH files to mount the blueprint:

1. Add to `app/kustomization.yaml` configMapGenerator files list:

```yaml
configMapGenerator:
  - name: authentik-blueprints
    files:
      - blueprints/<app>-sso.yaml # Add here
```

2. Add to `app/values.yaml` volume mount items list:

```yaml
volumes:
  - name: blueprints-custom
    configMap:
      name: authentik-blueprints
      items:
        - key: <app>-sso.yaml # Add here
          path: <app>-sso.yaml
```

Missing either step will cause the blueprint to not be discovered by Authentik.

### Step 4: Cross-Namespace Secret Sync (if app is in different namespace)

Create in the consumer app's directory:

**ServiceAccount + SecretStore:**

```yaml
apiVersion: v1
kind: ServiceAccount
metadata:
  name: authentik-secret-reader
  namespace: <consumer-namespace>
---
apiVersion: external-secrets.io/v1
kind: SecretStore
metadata:
  name: <app>-oauth-store
  namespace: <consumer-namespace>
spec:
  provider:
    kubernetes:
      remoteNamespace: authentik-system
      server:
        url: "https://kubernetes.default.svc"
        caProvider:
          type: ConfigMap
          name: kube-root-ca.crt
          key: ca.crt
      auth:
        serviceAccount:
          name: authentik-secret-reader
```

**ExternalSecret:**

```yaml
apiVersion: external-secrets.io/v1
kind: ExternalSecret
metadata:
  name: <app>-oauth-credentials
  namespace: <consumer-namespace>
spec:
  refreshInterval: 5m
  secretStoreRef:
    kind: SecretStore
    name: <app>-oauth-store
  target:
    name: <app>-oauth-credentials
    creationPolicy: Owner
  data:
    - secretKey: <APP>_OAUTH_CLIENT_ID
      remoteRef:
        key: authentik-<app>-oauth
        property: <APP>_OAUTH_CLIENT_ID
    - secretKey: <APP>_OAUTH_CLIENT_SECRET
      remoteRef:
        key: authentik-<app>-oauth
        property: <APP>_OAUTH_CLIENT_SECRET
```

**RBAC (in authentik-system)** - append a Role/RoleBinding pair to `app/external-secrets-rbac.yaml`, which holds one pair per consumer:

```yaml
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata:
  name: <app>-oauth-reader
  namespace: authentik-system
rules:
  - apiGroups: [""]
    resources: ["secrets"]
    resourceNames: ["authentik-<app>-oauth"]
    verbs: ["get", "list", "watch"]
  - apiGroups: ["authorization.k8s.io"]
    resources: ["selfsubjectrulesreviews"]
    verbs: ["create"]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  name: <app>-oauth-reader
  namespace: authentik-system
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: Role
  name: <app>-oauth-reader
subjects:
  - kind: ServiceAccount
    name: authentik-secret-reader
    namespace: <consumer-namespace>
```

This ensures each app can only read its own OAuth credentials.

### Step 5: Configure Application

Use internal K8s URLs for server-to-server calls:

```yaml
auth_url: https://auth.${EXTERNAL_DOMAIN}/application/o/authorize/ # External (browser)
token_url: http://authentik-server.authentik-system/application/o/token/ # Internal
api_url: http://authentik-server.authentik-system/application/o/userinfo/ # Internal
```

The authorize, token and userinfo endpoints have no app slug in the path. Mount credentials via `envFrom` or similar mechanism.

### OAuth2Provider Required Attrs

- `authorization_flow`, `invalidation_flow` - Required flows
- `client_type: confidential` - For server-side apps
- `redirect_uris` - List with `url` and `matching_mode: strict`
- `property_mappings` - Required, or userinfo returns no claims (see the Step 1 blueprint)

**Blueprint file format**: `# yamllint disable-file` must be on line 1.

### Debugging Blueprint Errors

```bash
kubectl exec -n authentik-system deploy/authentik-server -- ak shell -c "
from authentik.blueprints.v1.importer import Importer
from authentik.blueprints.models import BlueprintInstance
bp = BlueprintInstance.objects.filter(name='Name').first()
print(Importer.from_string(bp.retrieve(), bp.context).apply())
"
```

### Blueprint Status and Force Reload

To list all blueprints and their status:

```bash
kubectl exec -n authentik-system deploy/authentik-server -- ak shell -c "
from authentik.blueprints.models import BlueprintInstance
[print(f'{b.pk} - {b.name} - {b.status}') for b in BlueprintInstance.objects.all()]
"
```

To force re-apply a specific blueprint by name:

```bash
kubectl exec -n authentik-system deploy/authentik-server -- ak shell -c "
from authentik.blueprints.models import BlueprintInstance
from authentik.blueprints.v1.importer import Importer
bp = BlueprintInstance.objects.filter(name='Headlamp SSO').first()
if bp:
    importer = Importer.from_string(bp.retrieve(), bp.context)
    print(importer.apply())
else:
    print('Blueprint not found')
"
```

## Retiring an App

Deleting a blueprint file only stops Authentik managing its objects; it does not delete them.

1. Replace the old blueprint with `app/blueprints/<name>-removal.yaml`. Its entries use `state: absent` with the original `identifiers`, ordered dependents first (for example outpost, application, provider, group). Deleting the application also deletes its policy bindings. Example: commit `f338ceaf` (`bull-board-sso-removal.yaml`).

2. Wire it in like any other blueprint: the `blueprints/` list in `app/kustomization.yaml` and the blueprint volume items in `app/values.yaml`. Remove the old blueprint's wiring in the same commit.

3. After the rollout, check that the blueprint instance applied (see Blueprint Status and Force Reload). A new blueprint file may not be discovered until a worker restart, because the old worker can consume the startup discovery task. If the instance is missing, trigger discovery:

   ```bash
   kubectl exec -n authentik-system deploy/authentik-worker -- ak shell -c "
   from authentik.blueprints.v1.tasks import blueprints_discovery
   blueprints_discovery.send()
   "
   ```

   If the instance shows `error` because the old worker took the apply task without having the file, run `apply_blueprint.send(<instance pk>)` from the same module instead. It also updates the status.

4. Confirm the objects are gone, in the Authentik UI or with an `ak shell` ORM query.

5. Delete the removal blueprint and its wiring in a follow-up commit.

## OAuth Credential Rotation

A CronJob (`app/oauth-secret-rotation/cronjob.yaml`) rotates each OAuth provider's `client_secret`. Only the secret is rotated - `client_id` remains stable (required for integrations like kube-apiserver OIDC).

### How It Works

1. CronJob generates new client_secret
2. Looks up the OAuth2 provider by **name** and updates it via REST API
3. Patches the app's dedicated OAuth secret (e.g., `authentik-grafana-oauth`)
4. Forces ExternalSecret sync in consumer namespace

The first argument to `rotate_oauth` must match the provider `name` in the blueprint exactly. Renaming a provider in a blueprint without updating the CronJob breaks rotation for that app.

### Rotation Prerequisites

- `OAUTH_ROTATION_API_TOKEN` in `authentik-secrets.sops.yaml`
- OAuth Rotation Service Account blueprint applied (creates limited-permission service account)
- ExternalSecret configured in consumer namespace (Step 4 above)

### Service Account Blueprint

The rotation CronJob uses a dedicated service account with minimal permissions, defined in `app/blueprints/oauth-rotation-service-account.yaml`:

- **Role**: `OAuth Rotation` - permissions for `view_oauth2provider` and `change_oauth2provider` only
- **Group**: `OAuth Rotation Service Accounts`
- **User**: `oauth-rotation-service` (service account type)
- **Token**: `oauth-rotation-token` - API token set via `OAUTH_ROTATION_API_TOKEN` env var

Generate the token value and add to `authentik-secrets.sops.yaml`:

```bash
openssl rand -hex 32  # OAUTH_ROTATION_API_TOKEN
```

### Adding a New App to Rotation

1. **Update CronJob script** (`app/oauth-secret-rotation/cronjob.yaml`):

Add a call to the `rotate_oauth` function (includes ExternalSecret sync):

```bash
rotate_oauth "<App>" "authentik-<app>-oauth" "<APP>_OAUTH_CLIENT_SECRET" "<app>-oauth-credentials" "<app-namespace>"
```

2. **Add RBAC for ExternalSecret patching** (in consumer app directory):

```yaml
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata:
  name: oauth-secret-rotation
  namespace: <consumer-namespace>
rules:
  - apiGroups: ["external-secrets.io"]
    resources: ["externalsecrets"]
    resourceNames: ["<app>-oauth-credentials"]
    verbs: ["get", "patch"]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  name: oauth-secret-rotation
  namespace: <consumer-namespace>
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: Role
  name: oauth-secret-rotation
subjects:
  - kind: ServiceAccount
    name: oauth-secret-rotation
    namespace: authentik-system
```

3. **Update CronJob Role** (`app/oauth-secret-rotation/role.yaml`):

Add the app's `authentik-<app>-oauth` secret name to `resourceNames`, or the patch step is forbidden.

## File Reference

| Component                | Location                                             |
| ------------------------ | ---------------------------------------------------- |
| Blueprint                | `app/blueprints/<app>-sso.yaml`                      |
| OAuth Secret             | `app/authentik-<app>-oauth.sops.yaml`                |
| Core Secrets             | `app/authentik-secrets.sops.yaml`                    |
| OAuth Reader RBAC        | `app/external-secrets-rbac.yaml`                     |
| Rotation Service Account | `app/blueprints/oauth-rotation-service-account.yaml` |
| Rotation CronJob         | `app/oauth-secret-rotation/cronjob.yaml`             |
| Rotation RBAC            | `app/oauth-secret-rotation/role.yaml`                |

Worked OAuth2 examples: Grafana (`observability/victoria-metrics-k8s-stack/app/`), Vaultwarden (`vaultwarden/vaultwarden/app/`), Headlamp (`headlamp-system/headlamp/app/`), Coder (`coder-system/coder/app/`), LiteLLM (`litellm/litellm/app/`). Each consumer directory has `authentik-secret-store.yaml`, `externalsecret-<app>-oauth.yaml` and `oauth-rotation-rbac.yaml`.

**Vaultwarden-specific notes:**

- `access_token_validity: minutes=10` required (Bitwarden clients detect 5min expiry)
- `signing_key` required - must use RS256 (HS256 incompatible with Vaultwarden)
- Include `offline_access` scope for refresh tokens
- Callback URL: `https://vaultwarden.${EXTERNAL_DOMAIN}/identity/connect/oidc-signin`

**Headlamp-specific notes:**

- Requires RS256 signing (HS256 incompatible with Headlamp)
- Uses kube-apiserver OIDC for user impersonation - see `talos/patches/control-plane/05-configure-api-server.yaml.tpl`
- Only `client_secret` rotates - `client_id` must be stable (referenced in kube-apiserver config)
- Requires custom email mapping for `email_verified: true` (see below)

## Adding SSO via Proxy Provider (Forward-Auth)

For applications that don't support OAuth2 natively (e.g., RedisInsight), use Authentik's Proxy Provider with Traefik forward-auth and standalone outposts.

### Architecture

```text
User -> Traefik -> forwardAuth middleware -> Standalone Outpost (same namespace)
                                                  |
                                                  v (authenticated)
                   Traefik <- headers injected <- Outpost
                      |
                      v
                   Application (reads X-authentik-email header)
```

### Step 1: Create RBAC for Outpost Deployment

Authentik needs permissions to deploy outposts to the target namespace. Create `<app>/app/authentik-outpost-rbac.yaml`:

```yaml
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata:
  name: authentik-outpost-deployer
  namespace: <app-namespace>
rules:
  - apiGroups: [""]
    resources: [secrets, services, configmaps]
    verbs: [get, create, delete, list, patch]
  - apiGroups: [apps]
    resources: [deployments]
    verbs: [get, create, delete, list, patch]
  - apiGroups: [traefik.io]
    resources: [middlewares]
    verbs: [get, create, delete, list, patch]
  - apiGroups: [monitoring.coreos.com]
    resources: [servicemonitors]
    verbs: [get, create, delete, list, patch]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  name: authentik-outpost-deployer
  namespace: <app-namespace>
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: Role
  name: authentik-outpost-deployer
subjects:
  - kind: ServiceAccount
    name: authentik
    namespace: authentik-system
```

### Step 2: Create Proxy Provider Blueprint with Standalone Outpost

Create `app/blueprints/<app>-sso.yaml`:

```yaml
# yamllint disable-file
version: 1
metadata:
  name: <App> SSO
entries:
  - id: <app>_users_group
    model: authentik_core.group
    identifiers:
      name: <App> Users
    attrs:
      name: <App> Users
  - id: <app>_provider
    model: authentik_providers_proxy.proxyprovider
    identifiers:
      name: <App>
    attrs:
      authorization_flow:
        !Find [
          authentik_flows.flow,
          [slug, "default-provider-authorization-implicit-consent"],
        ]
      invalidation_flow:
        !Find [
          authentik_flows.flow,
          [slug, "default-provider-invalidation-flow"],
        ]
      mode: forward_single
      external_host: https://<app>.${EXTERNAL_DOMAIN}
  - id: <app>_application
    model: authentik_core.application
    identifiers:
      slug: <app>
    attrs:
      name: <App>
      provider: !KeyOf <app>_provider
      meta_launch_url: https://<app>.${EXTERNAL_DOMAIN}

  # Policy binding to restrict access to group members only
  - model: authentik_policies.policybinding
    identifiers:
      target: !KeyOf <app>_application
      order: 0
    attrs:
      group: !KeyOf <app>_users_group
      negate: false
      enabled: true
      timeout: 30

  # Standalone outpost deployed to app namespace
  - id: <app>_outpost
    model: authentik_outposts.outpost
    identifiers:
      name: <App> Outpost
    attrs:
      type: proxy
      service_connection:
        !Find [
          authentik_outposts.kubernetesserviceconnection,
          [name, "Local Kubernetes Cluster"],
        ]
      config:
        authentik_host: https://auth.${EXTERNAL_DOMAIN}/
        kubernetes_namespace: <app-namespace>
      providers:
        - !KeyOf <app>_provider
```

**Note:** No OAuth secrets needed - proxy providers use session-based auth.

### Step 3: Create Traefik ForwardAuth Middleware

Include the base middleware `traefik/traefik/ingress/base/authentik-forward-auth.yaml` in `traefik/traefik/ingress/<app-namespace>/kustomization.yaml` and patch its namespace and address (the base ships a placeholder address):

```yaml
resources:
  - ../base/authentik-forward-auth.yaml
patches:
  - target:
      kind: Middleware
      name: authentik-forward-auth
    patch: |
      - op: replace
        path: /metadata/namespace
        value: <app-namespace>
      - op: replace
        path: /spec/forwardAuth/address
        value: http://ak-outpost-<app>-outpost.<app-namespace>.svc.cluster.local:9000/outpost.goauthentik.io/auth/traefik
```

The address must be an FQDN - Traefik resolves it from its own namespace.

**Outpost service naming:** Authentik creates services named `ak-outpost-<slug>` where slug is the lowercase, hyphenated outpost name. Example: "RedisInsight Outpost" → `ak-outpost-redisinsight-outpost`.

### Step 4: Update Application Ingress

Add outpost route and middleware to application's IngressRoute:

```yaml
spec:
  routes:
    # Authentik outpost path - required for SSO auth flow
    - kind: Rule
      match: Host(`<app>.${EXTERNAL_DOMAIN}`) && PathPrefix(`/outpost.goauthentik.io/`)
      services:
        - name: ak-outpost-<app>-outpost
          passHostHeader: true
          port: 9000
    # Main route with forward-auth
    - kind: Rule
      match: Host(`<app>.${EXTERNAL_DOMAIN}`)
      middlewares:
        - name: authentik-forward-auth
      services:
        - name: <app>
          port: 80
```

### Step 5: Add Flux Dependency and Outpost Network Policies

The app's Kustomization must `dependsOn: authentik` so the outpost RBAC exists before Authentik tries to deploy the outpost.

The outpost pod is covered by the app namespace's default-deny, so it needs its own CiliumNetworkPolicies (selector `app.kubernetes.io/managed-by: goauthentik.io`): Traefik ingress on 9000/9443, egress to `authentik-system` on 9000/9443, world 443 egress, and vmagent ingress on 9300. Copy the `allow-outpost-*` policies from `temporal-system/temporal/app/network-policies.yaml`.

### Step 6: Configure Application

The application receives trusted headers from Authentik:

- `X-authentik-email` - User's email address
- `X-authentik-username` - Username
- `X-authentik-name` - Display name
- `X-authentik-groups` - Group memberships

Configure the application to trust and use these headers for authentication.

**RedisInsight Example Files:**

| Component      | Location                                                    |
| -------------- | ----------------------------------------------------------- |
| Blueprint      | `app/blueprints/redisinsight-sso.yaml`                      |
| Outpost RBAC   | `redisinsight/redisinsight/app/authentik-outpost-rbac.yaml` |
| ForwardAuth    | `traefik/traefik/ingress/redisinsight/kustomization.yaml`   |
| Ingress Routes | `traefik/traefik/ingress/redisinsight/ingress-routes.yaml`  |

## Adding SSO via SAML Provider

For applications with native SAML2 support (e.g., Ceph Dashboard), use Authentik's SAML Provider.

### SAML Architecture

```text
User -> Traefik (TLS) -> Application -> SAML redirect -> Authentik
                                      <- SAML assertion <-
```

### Step 1: Create SAML Provider Blueprint

Create `app/blueprints/<app>-sso.yaml`:

```yaml
# yamllint disable-file
version: 1
metadata:
  name: <App> SSO
entries:
  - id: <app>_users_group
    model: authentik_core.group
    identifiers:
      name: <App> Users
    attrs:
      name: <App> Users
  - id: <app>_provider
    model: authentik_providers_saml.samlprovider
    identifiers:
      name: <App>
    attrs:
      authorization_flow:
        !Find [
          authentik_flows.flow,
          [slug, "default-provider-authorization-implicit-consent"],
        ]
      invalidation_flow:
        !Find [
          authentik_flows.flow,
          [slug, "default-provider-invalidation-flow"],
        ]
      acs_url: https://<app>.lan.${EXTERNAL_DOMAIN}/auth/saml2
      issuer: https://auth.${EXTERNAL_DOMAIN}
      audience: https://<app>.lan.${EXTERNAL_DOMAIN}/auth/saml2/metadata
      sp_binding: post
      signing_kp:
        !Find [
          authentik_crypto.certificatekeypair,
          [name, "authentik Self-signed Certificate"],
        ]
      sign_assertion: true
      sign_response: true
      property_mappings:
        - !Find [
            authentik_providers_saml.samlpropertymapping,
            [name, "authentik default SAML Mapping: Email"],
          ]
        - !Find [
            authentik_providers_saml.samlpropertymapping,
            [name, "authentik default SAML Mapping: Name"],
          ]
        - !Find [
            authentik_providers_saml.samlpropertymapping,
            [name, "authentik default SAML Mapping: Username"],
          ]
  - id: <app>_application
    model: authentik_core.application
    identifiers:
      slug: <app>
    attrs:
      name: <App>
      provider: !KeyOf <app>_provider
      meta_launch_url: https://<app>.lan.${EXTERNAL_DOMAIN}

  # Policy binding to restrict access to group members only
  - model: authentik_policies.policybinding
    identifiers:
      target: !KeyOf <app>_application
      order: 0
    attrs:
      group: !KeyOf <app>_users_group
      negate: false
      enabled: true
      timeout: 30
```

### SAML Provider Key Attributes

| Attribute           | Description                                                       |
| ------------------- | ----------------------------------------------------------------- |
| `acs_url`           | Assertion Consumer Service URL (where SAML response is POSTed)    |
| `issuer`            | Authentik's entity ID (your auth domain)                          |
| `audience`          | Must match SP entity ID exactly (often the metadata URL)          |
| `sp_binding`        | `post` for HTTP-POST binding                                      |
| `signing_kp`        | Key pair for signing assertions (use self-signed cert)            |
| `property_mappings` | **Required** - Email, Name, Username mappings for SAML assertions |

### Step 2: Configure Traefik for HTTPS Protocol Headers

When the application is behind TLS termination (Traefik terminates HTTPS), the backend sees HTTP traffic. SAML libraries (like python-saml) validate that the SAML response destination matches the request protocol.

**Add the `https-proto-header` middleware** to set `X-Forwarded-Proto: https`:

```yaml
# In traefik/traefik/ingress/<app-namespace>/kustomization.yaml
resources:
  - ../base/https-proto-header.yaml # Add this

patches:
  - target:
      kind: Middleware
      name: https-proto-header
    patch: |
      - op: replace
        path: /metadata/namespace
        value: <app-namespace>
```

```yaml
# In ingress-routes.yaml
middlewares:
  - name: https-proto-header # Add before other middlewares
  - name: lan-ip-whitelist
  - name: compress
```

**Without this middleware**, SAML login fails with:

```text
"The response was received at http://... instead of https://..."
```

### Step 3: Configure Application SAML

Configure the application to use Authentik's SAML metadata endpoint:

```text
Metadata URL: https://auth.${EXTERNAL_DOMAIN}/application/saml/<app-slug>/metadata/
```

For applications with CLI-based SAML setup (like Ceph Dashboard), automation via sidecar is recommended. See `rook-ceph/rook-ceph-cluster/app/release.yaml` for an example using Flux postRenderers.

### SAML vs OAuth2 vs Proxy Provider

| Aspect          | OAuth2 Provider      | Proxy Provider                 | SAML Provider          |
| --------------- | -------------------- | ------------------------------ | ---------------------- |
| App support     | Native OAuth2/OIDC   | Any (header-based)             | Native SAML2           |
| Secrets needed  | Yes (client creds)   | No                             | No                     |
| Outpost needed  | No                   | Yes (standalone)               | No                     |
| Ingress changes | None                 | Forward-auth middleware        | X-Forwarded-Proto only |
| Common apps     | Grafana, Vaultwarden | RedisInsight, apps without SSO | Ceph Dashboard         |

**Ceph Dashboard Example Files:**

| Component          | Location                                                |
| ------------------ | ------------------------------------------------------- |
| Blueprint          | `app/blueprints/ceph-dashboard-sso.yaml`                |
| SSO Config Sidecar | `rook-ceph/rook-ceph-cluster/app/release.yaml`          |
| HTTPS Header MW    | `traefik/traefik/ingress/base/https-proto-header.yaml`  |
| Ingress Routes     | `traefik/traefik/ingress/rook-ceph/ingress-routes.yaml` |

## Group-Based Access Control

Every SSO blueprint includes an `authentik_policies.policybinding` on the application (see the blueprints above). Without it, any authenticated Authentik user can access the application.

### Group Hierarchy

Parent/child group relationships allow role-based access with inheritance:

- Users in **child groups** automatically have access to applications bound to the **parent group**
- Use for apps with multiple roles (e.g., Grafana with Admin/Editor roles)

**Grafana Example:**

```yaml
# Parent group - all Grafana users
- id: grafana_users_group
  model: authentik_core.group
  identifiers:
    name: Grafana Users

# Child groups inherit parent access
- id: grafana_admins_group
  model: authentik_core.group
  attrs:
    parent: !KeyOf grafana_users_group

- id: grafana_editors_group
  model: authentik_core.group
  attrs:
    parent: !KeyOf grafana_users_group

# Policy binds to parent - all users in parent OR children can access
- model: authentik_policies.policybinding
  attrs:
    group: !KeyOf grafana_users_group
```

Users in `Grafana Admins` or `Grafana Editors` can access the application. Grafana then maps these groups to internal roles via the `groups` scope.

## Custom Scope Mappings

### Custom Headers for Proxy Providers

Proxy providers can inject custom HTTP headers to downstream applications using scope mappings. This is useful for:

- Shared accounts (multiple users appearing as one)
- Injecting user attributes into headers
- Custom authentication schemes

**Step 1: Create Scope Mapping**

Add to the blueprint:

```yaml
- id: <app>_custom_header_scope
  model: authentik_providers_oauth2.scopemapping
  identifiers:
    name: <App> Custom Header
  attrs:
    name: <App> Custom Header
    scope_name: ak_proxy
    description: Custom header for <app>
    expression: |
      return {
          "ak_proxy": {
              "user_attributes": {
                  "additionalHeaders": {
                      "X-Custom-Header": "static-value"
                  }
              }
          }
      }
```

For dynamic values, use Python expressions:

```python
expression: |
  return {
      "ak_proxy": {
          "user_attributes": {
              "additionalHeaders": {
                  "X-App-User": request.user.username,
                  "X-App-Email": request.user.email
              }
          }
      }
  }
```

**Step 2: Add to Provider property_mappings**

Include BOTH the default proxy scope AND custom scope:

```yaml
- id: <app>_provider
  model: authentik_providers_proxy.proxyprovider
  attrs:
    # ... other attrs ...
    property_mappings:
      # Default proxy scope - REQUIRED for proxy auth to work
      - !Find [
          authentik_providers_oauth2.scopemapping,
          [managed, "goauthentik.io/providers/proxy/scope-proxy"],
        ]
      # Custom scope mapping
      - !KeyOf <app>_custom_header_scope
```

**Important**: Omitting the default proxy scope breaks authentication. Always include both.

**Step 3: Add Header to Traefik authResponseHeaders**

Traefik only forwards headers explicitly listed in `authResponseHeaders`. Add a patch to the app's ingress kustomization:

```yaml
# In traefik/traefik/ingress/<app-namespace>/kustomization.yaml
patches:
  - target:
      kind: Middleware
      name: authentik-forward-auth
    patch: |
      # ... existing patches ...
      - op: add
        path: /spec/forwardAuth/authResponseHeaders/-
        value: X-Custom-Header
```

### email_verified Claim

**Problem**: Some OIDC consumers (notably Kubernetes API server) reject tokens with `email_verified: false`. Authentik v2025.10+ returns `email_verified: false` by default and has **no native email verification system**.

**Solution**: Create a custom scope mapping that overrides the default email mapping:

```yaml
- id: <app>_email_mapping
  model: authentik_providers_oauth2.scopemapping
  identifiers:
    name: "<App> OAuth Mapping: email verified"
  attrs:
    scope_name: email
    description: "Email claim with email_verified always true"
    expression: |
      return {
          "email": request.user.email,
          "email_verified": True,
      }
```

Then reference it in the provider's `property_mappings` using `!KeyOf` instead of the default email mapping:

```yaml
property_mappings:
  - !Find [
      authentik_core.propertymapping,
      [name, "authentik default OAuth Mapping: OpenID 'openid'"],
    ]
  - !Find [
      authentik_core.propertymapping,
      [name, "authentik default OAuth Mapping: OpenID 'profile'"],
    ]
  # Use custom email mapping instead of default
  - !KeyOf <app>_email_mapping
```

**Security note**: This is safe when:

1. Users must be in an application-specific group (via `policybinding`)
2. Authentik has no built-in email verification - the claim is purely informational
3. Environment is a trusted homelab

**Applications requiring this**: Headlamp (kube-apiserver OIDC rejects `email_verified: false`)

## Troubleshooting

1. **Blueprint shows error but no logs** - Errors stored in DB, use debug command above
2. **Blueprint never discovered** - The file is missing from either the `configMapGenerator` list or the `blueprints-custom` volume `items` (Step 3)
3. **SAML schema validation error** - Check `audience` matches SP entity ID exactly, ensure `property_mappings` are included
4. **SAML HTTP vs HTTPS mismatch** - Add `https-proto-header` middleware to Traefik ingress
5. **User can access app without being in group** - Missing `policybinding` in blueprint; add policy binding to application
6. **Rotation job fails with "Could not find OAuth2 provider"** - The `rotate_oauth` provider name no longer matches the blueprint provider `name`

## References

- [authentik Documentation](https://goauthentik.io/docs/)
- [Blueprint Schema](https://raw.githubusercontent.com/goauthentik/authentik/refs/heads/main/blueprints/schema.json)
