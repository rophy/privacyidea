# privacyIDEA Helm Chart

Deploys privacyIDEA on Kubernetes with MariaDB, optional Redis, and optional
MailHog (fake SMTP for testing email OTP).

## Local Testing with kind

### Prerequisites

- [kind](https://kind.sigs.k8s.io/)
- [kubectl](https://kubernetes.io/docs/tasks/tools/)
- [Helm](https://helm.sh/docs/intro/install/)

### 1. Create a kind cluster

```bash
kind create cluster
```

### 2. Load the privacyIDEA image

If you built the image locally:

```bash
kind load docker-image ghcr.io/rophy/privacyidea:latest
```

### 3. Create secrets

All secrets must exist before `helm install`. The provided script generates
random values and creates them in the target namespace:

```bash
./deploy/helm/init-secrets.sh pi privacyidea kind-kind
```

Arguments: `<release-name>` `<namespace>` `<kubectl-context>`

This creates four secrets:

| Secret | Keys |
|--------|------|
| `pi-privacyidea` | `enckey`, `pepper`, `secret-key` |
| `pi-privacyidea-audit` | `audit-key-private`, `audit-key-public` |
| `pi-privacyidea-db` | `db-password` |
| `pi-privacyidea-mariadb` | `root-password`, `db-password` |

### 4. Install the chart

```bash
helm install pi deploy/helm/privacyidea \
  --namespace privacyidea \
  --kube-context kind-kind \
  --set secrets.secretName=pi-privacyidea \
  --set secrets.auditSecretName=pi-privacyidea-audit \
  --set secrets.dbSecretName=pi-privacyidea-db \
  --set mariadb.enabled=true \
  --set mariadb.auth.existingSecret=pi-privacyidea-mariadb \
  --set mailhog.enabled=true
```

### 5. Access the web UI

```bash
kubectl port-forward -n privacyidea svc/pi-privacyidea 8888:80 --context kind-kind
```

Open http://localhost:8888 in your browser.

### 6. Bootstrap admin account

The first admin must be created from inside a pod:

```bash
kubectl exec -it -n privacyidea deploy/pi-privacyidea -- \
  pi-manage admin create admin -p <password>
```

### 7. Configure email OTP with MailHog

MailHog provides a fake SMTP server (port 1025) and a web UI to inspect
captured emails (port 8025).

**a) Access the MailHog web UI:**

```bash
kubectl port-forward -n privacyidea svc/pi-privacyidea-mailhog 8025:8025 --context kind-kind
```

Open http://localhost:8025 to view captured emails.

**b) Create the SMTP server in privacyIDEA:**

Log in to the admin UI, then use the API (or Config → SMTP Servers in the UI):

```bash
# Get an admin token
TOKEN=$(curl -s -X POST http://localhost:8888/auth \
  -H 'Content-Type: application/json' \
  -d '{"username":"admin","password":"<password>"}' \
  | python3 -c "import json,sys; print(json.load(sys.stdin)['result']['value']['token'])")

# Create SMTP server pointing to MailHog
curl -X POST http://localhost:8888/smtpserver/mailhog \
  -H "Authorization: $TOKEN" \
  -H 'Content-Type: application/json' \
  -d '{
    "server": "pi-privacyidea-mailhog",
    "port": 1025,
    "sender": "privacyidea@example.com",
    "tls": false
  }'
```

**c) Send a test email:**

```bash
curl -X POST http://localhost:8888/smtpserver/send_test_email \
  -H "Authorization: $TOKEN" \
  -H 'Content-Type: application/json' \
  -d '{
    "identifier": "mailhog",
    "server": "pi-privacyidea-mailhog",
    "port": 1025,
    "sender": "privacyidea@example.com",
    "tls": false,
    "recipient": "user@example.com"
  }'
```

Check http://localhost:8025 — the test email should appear.

### Cleanup

```bash
helm uninstall pi --namespace privacyidea --kube-context kind-kind
kubectl delete pvc -n privacyidea --all --context kind-kind
kubectl delete secrets -n privacyidea pi-privacyidea pi-privacyidea-audit pi-privacyidea-db pi-privacyidea-mariadb --context kind-kind
```

## Values Reference

| Key | Description | Default |
|-----|-------------|---------|
| `secrets.secretName` | Secret with `enckey`, `pepper`, `secret-key` | (required) |
| `secrets.auditSecretName` | Secret with `audit-key-private`, `audit-key-public` | (required) |
| `secrets.dbSecretName` | Secret with `db-password` | (required) |
| `mariadb.enabled` | Deploy embedded MariaDB | `false` |
| `mariadb.auth.existingSecret` | Secret with `root-password`, `db-password` | (required if mariadb enabled) |
| `database.host` | External DB host | (required if mariadb disabled) |
| `database.port` | External DB port | `3306` |
| `database.name` | Database name | `privacyidea` |
| `database.user` | Database user | `privacyidea` |
| `database.driver` | SQLAlchemy driver | `mysql+pymysql` |
| `mailhog.enabled` | Deploy MailHog fake SMTP | `false` |
| `redis.enabled` | Deploy Redis | `false` |
| `replicaCount` | Web deployment replicas | `2` |
