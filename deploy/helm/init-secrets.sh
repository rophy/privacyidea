#!/usr/bin/env bash
# Create privacyIDEA K8s secrets for local Helm chart testing.
# Usage: ./init-secrets.sh [release-name] [namespace] [context]
#   release-name  defaults to "pi"
#   namespace     defaults to "privacyidea"
#   context       defaults to current kubectl context
set -euo pipefail

RELEASE="${1:-pi}"
NAMESPACE="${2:-privacyidea}"
CONTEXT_ARGS=()
if [ -n "${3:-}" ]; then
    CONTEXT_ARGS=(--context "$3")
fi

KUBECTL=(kubectl "${CONTEXT_ARGS[@]}" -n "$NAMESPACE")

echo "Creating namespace $NAMESPACE (if needed)..."
kubectl "${CONTEXT_ARGS[@]}" create namespace "$NAMESPACE" --dry-run=client -o yaml | kubectl "${CONTEXT_ARGS[@]}" apply -f -

echo "Generating secrets..."

ENC_KEY=$(openssl rand -hex 48)
PEPPER=$(openssl rand -hex 16)
SECRET_KEY=$(openssl rand -hex 32)
DB_ROOT_PASSWORD=$(openssl rand -hex 12)
DB_PASSWORD=$(openssl rand -hex 12)

AUDIT_PRIVATE=$(openssl genrsa 2048 2>/dev/null)
AUDIT_PUBLIC=$(echo "$AUDIT_PRIVATE" | openssl rsa -pubout 2>/dev/null)

echo "Creating secret: ${RELEASE}-privacyidea"
"${KUBECTL[@]}" create secret generic "${RELEASE}-privacyidea" \
    --from-literal=enckey="$ENC_KEY" \
    --from-literal=pepper="$PEPPER" \
    --from-literal=secret-key="$SECRET_KEY" \
    --dry-run=client -o yaml | "${KUBECTL[@]}" apply -f -

echo "Creating secret: ${RELEASE}-privacyidea-audit"
"${KUBECTL[@]}" create secret generic "${RELEASE}-privacyidea-audit" \
    --from-literal=audit-key-private="$AUDIT_PRIVATE" \
    --from-literal=audit-key-public="$AUDIT_PUBLIC" \
    --dry-run=client -o yaml | "${KUBECTL[@]}" apply -f -

echo "Creating secret: ${RELEASE}-privacyidea-db"
"${KUBECTL[@]}" create secret generic "${RELEASE}-privacyidea-db" \
    --from-literal=db-password="$DB_PASSWORD" \
    --dry-run=client -o yaml | "${KUBECTL[@]}" apply -f -

echo "Creating secret: ${RELEASE}-privacyidea-mariadb"
"${KUBECTL[@]}" create secret generic "${RELEASE}-privacyidea-mariadb" \
    --from-literal=root-password="$DB_ROOT_PASSWORD" \
    --from-literal=db-password="$DB_PASSWORD" \
    --dry-run=client -o yaml | "${KUBECTL[@]}" apply -f -

cat <<EOF

Secrets created. Install with:

  helm install $RELEASE deploy/helm/privacyidea \\
    --namespace $NAMESPACE \\
    --set secrets.secretName=${RELEASE}-privacyidea \\
    --set secrets.auditSecretName=${RELEASE}-privacyidea-audit \\
    --set secrets.dbSecretName=${RELEASE}-privacyidea-db \\
    --set mariadb.enabled=true \\
    --set mariadb.auth.existingSecret=${RELEASE}-privacyidea-mariadb

EOF
