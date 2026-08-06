# privacyIDEA Helm Chart Design

## Overview

A production-grade Helm chart for deploying privacyIDEA on Kubernetes, targeting
corporate environments with 5000+ developer machines using email OTP for
sudo/UAC enforcement.

Chart location: `deploy/helm/privacyidea`

## Versioning

- Chart version (`version` in Chart.yaml): independent semver, starts at `0.1.0`
- App version (`appVersion` in Chart.yaml): tracks upstream privacyIDEA release
- Chart is published to GHCR as OCI artifact: `ghcr.io/rophy/privacyidea/charts/privacyidea:<chart-version>`
- CI triggers on push to `master`, reads version from Chart.yaml, skips if already published
- No git tags for chart releases

## Components

| Component | Resource Type | Default | Purpose |
|-----------|--------------|---------|---------|
| PI web | Deployment + Service | enabled | Gunicorn web server (port 8080) |
| PI cron | Deployment (1 replica) | enabled | Audit rotation, challenge cleanup |
| Redis | StatefulSet + Service | disabled | Caching, HA session store |
| MariaDB | StatefulSet + Service | disabled | Dev/test only embedded database |
| Ingress | Ingress | disabled | TLS-terminated external access |

### PI web

- Runs gunicorn via the upstream entrypoint.sh
- Configurable replica count (default: 2)
- Liveness probe: HTTP GET on `/`` (or health endpoint)
- Readiness probe: same
- Resource requests/limits configurable
- All privacyIDEA config via env vars and mounted secrets

### PI cron

- Same image as PI web
- Single replica, runs with `PI_CRON_MODE=true` env var
- Handles: audit log rotation, challenge cleanup, periodic tasks
- No service exposure needed

### Redis

- Optional (`redis.enabled: false` by default)
- Uses official `redis` image
- Single replica StatefulSet with PVC
- Headless service for stable DNS
- Connected to PI via `PI_REDIS_URL` env var

### MariaDB

- Optional (`mariadb.enabled: false` by default)
- Uses official `mariadb` image (10.11 LTS)
- Single replica StatefulSet with PVC
- Headless service for stable DNS
- Not for production — users should provide external managed DB

## Image Configuration

```yaml
global:
  imageRegistry: ""          # corporate registry prefix, e.g. "registry.corp.example.com"
  imagePullSecrets: []       # pull secrets for private registries

image:
  repository: ghcr.io/rophy/privacyidea
  tag: ""                    # defaults to Chart.appVersion
  pullPolicy: IfNotPresent

redis:
  image:
    repository: redis
    tag: "7-alpine"

mariadb:
  image:
    repository: mariadb
    tag: "10.11"
```

When `global.imageRegistry` is set, all image repositories are prefixed:
- `ghcr.io/rophy/privacyidea` becomes `registry.corp.example.com/ghcr.io/rophy/privacyidea`
- `redis` becomes `registry.corp.example.com/redis`

This supports corporate pull-through registries without modifying individual image values.

## Secrets Management

Two modes, controlled by `secrets.create`:

### Mode 1: Chart-managed Secrets (`secrets.create: true`)

Chart creates Kubernetes Secret resources from values:

```yaml
secrets:
  create: true
  encKey: ""              # 96 random bytes, base64. Auto-generated if empty.
  pepper: ""              # random string. Auto-generated if empty.
  secretKey: ""           # random hex string. Auto-generated if empty.
  auditKeyPrivate: ""     # PEM-encoded RSA private key
  auditKeyPublic: ""      # PEM-encoded RSA public key
```

Auto-generation uses Helm's `randAlphaNum` / `genPrivateKey` functions with
`lookup` to preserve values across upgrades.

### Mode 2: External Secrets (`secrets.create: false`)

User pre-creates Kubernetes Secrets (e.g. via Vault, External Secrets Operator):

```yaml
secrets:
  create: false
  existingSecret: "my-privacyidea-secrets"       # must contain: enckey, pepper, secret-key
  existingAuditSecret: "my-privacyidea-audit"     # must contain: audit-key-private, audit-key-public
```

## Database Configuration

### External database (default)

```yaml
database:
  host: ""                    # required when mariadb.enabled=false
  port: 3306
  name: privacyidea
  user: privacyidea
  driver: "mysql+pymysql"
  extraParams: ""             # e.g. "charset=utf8"
  password: ""                # only if not using existingSecret
  existingSecret: ""          # Secret name containing key "db-password"
```

### Embedded MariaDB (dev/test)

```yaml
mariadb:
  enabled: false
  auth:
    rootPassword: ""          # auto-generated if empty
    database: privacyidea
    username: privacyidea
    password: ""              # auto-generated if empty
  persistence:
    enabled: true
    size: 10Gi
    storageClass: ""
```

When `mariadb.enabled: true`, the chart auto-configures `database.*` values
to point to the embedded instance.

## Ingress

```yaml
ingress:
  enabled: false
  className: ""
  annotations: {}
  hosts:
    - host: privacyidea.example.com
      paths:
        - path: /
          pathType: Prefix
  tls: []
```

## Security Context

All pods run as non-root (matching the upstream Dockerfile):

```yaml
securityContext:
  runAsNonRoot: true
  runAsUser: 65534
  fsGroup: 65534

containerSecurityContext:
  allowPrivilegeEscalation: false
  readOnlyRootFilesystem: true
  capabilities:
    drop: [ALL]
```

## Template File Structure

```
deploy/helm/privacyidea/
  Chart.yaml
  values.yaml
  templates/
    _helpers.tpl              # naming, labels, image helpers
    deployment-web.yaml       # PI web Deployment
    deployment-cron.yaml      # PI cron Deployment
    service-web.yaml          # PI web Service
    ingress.yaml              # Ingress (conditional)
    secret.yaml               # PI secrets (conditional)
    secret-db.yaml            # DB password secret (conditional)
    configmap.yaml            # Non-secret PI config
    serviceaccount.yaml       # ServiceAccount
    mariadb-statefulset.yaml  # MariaDB (conditional)
    mariadb-service.yaml      # MariaDB Service (conditional)
    mariadb-secret.yaml       # MariaDB auth secret (conditional)
    redis-statefulset.yaml    # Redis (conditional)
    redis-service.yaml        # Redis Service (conditional)
```

## Helper Functions (_helpers.tpl)

Key helpers:

- `privacyidea.fullname` — release-qualified resource name
- `privacyidea.image` — constructs full image ref: `{{ global.imageRegistry }}/{{ .repository }}:{{ .tag }}`
- `privacyidea.labels` — standard Helm labels (app.kubernetes.io/*)
- `privacyidea.selectorLabels` — subset for matchLabels
- `privacyidea.secretName` — resolves to created or existing secret name
- `privacyidea.databaseUrl` — constructs SQLALCHEMY_DATABASE_URI from components

## Environment Variables

PI web and cron containers share these env vars:

| Env Var | Source | Purpose |
|---------|--------|---------|
| PI_DB_USER | values / configmap | DB username |
| PI_DB_HOST | values / configmap | DB hostname |
| PI_DB_NAME | values / configmap | DB name |
| PI_DB_PORT | values / configmap | DB port |
| PI_DB_DRIVER | values / configmap | SQLAlchemy driver |
| PI_DB_PASSWORD_FILE | secret mount | DB password |
| PI_ENCFILE | secret mount | Encryption key file path |
| PI_PEPPER_FILE | secret mount | Pepper file path |
| PI_SECRET_KEY_FILE | secret mount | Flask secret key file path |
| PI_AUDIT_KEY_PRIVATE | secret mount | Audit signing private key path |
| PI_AUDIT_KEY_PUBLIC | secret mount | Audit signing public key path |
| PI_REDIS_URL | values / configmap | Redis connection URL (optional) |

Secrets are mounted as files under `/run/secrets/` to match DockerConfig's expectations.
