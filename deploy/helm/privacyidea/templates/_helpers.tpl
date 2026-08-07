{{/*
Expand the name of the chart.
*/}}
{{- define "privacyidea.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Fully qualified app name.
*/}}
{{- define "privacyidea.fullname" -}}
{{- if .Values.fullnameOverride }}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- $name := default .Chart.Name .Values.nameOverride }}
{{- if contains $name .Release.Name }}
{{- .Release.Name | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" }}
{{- end }}
{{- end }}
{{- end }}

{{/*
Chart label value.
*/}}
{{- define "privacyidea.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Common labels.
*/}}
{{- define "privacyidea.labels" -}}
helm.sh/chart: {{ include "privacyidea.chart" . }}
{{ include "privacyidea.selectorLabels" . }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{/*
Selector labels for the web component.
*/}}
{{- define "privacyidea.selectorLabels" -}}
app.kubernetes.io/name: {{ include "privacyidea.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{/*
ServiceAccount name.
*/}}
{{- define "privacyidea.serviceAccountName" -}}
{{- if .Values.serviceAccount.create }}
{{- default (include "privacyidea.fullname" .) .Values.serviceAccount.name }}
{{- else }}
{{- default "default" .Values.serviceAccount.name }}
{{- end }}
{{- end }}

{{/*
Construct a full image reference with optional global registry prefix.
Usage: {{ include "privacyidea.image" (dict "image" .Values.image "global" .Values.global "chart" .Chart) }}
*/}}
{{- define "privacyidea.image" -}}
{{- $registry := .global.imageRegistry | default "" -}}
{{- $repository := .image.repository -}}
{{- $tag := .image.tag | default .chart.AppVersion -}}
{{- if $registry -}}
{{- printf "%s/%s:%s" $registry $repository $tag -}}
{{- else -}}
{{- printf "%s:%s" $repository $tag -}}
{{- end -}}
{{- end }}

{{/*
Construct image reference for subchart components (no appVersion fallback).
Usage: {{ include "privacyidea.subImage" (dict "image" .Values.mariadb.image "global" .Values.global) }}
*/}}
{{- define "privacyidea.subImage" -}}
{{- $registry := .global.imageRegistry | default "" -}}
{{- $repository := .image.repository -}}
{{- $tag := .image.tag -}}
{{- if $registry -}}
{{- printf "%s/%s:%s" $registry $repository $tag -}}
{{- else -}}
{{- printf "%s:%s" $repository $tag -}}
{{- end -}}
{{- end }}

{{/*
PI secrets name (enckey, pepper, secret-key).
*/}}
{{- define "privacyidea.secretName" -}}
{{- required "secrets.secretName is required" .Values.secrets.secretName -}}
{{- end }}

{{/*
PI audit secrets name (audit-key-private, audit-key-public).
*/}}
{{- define "privacyidea.auditSecretName" -}}
{{- required "secrets.auditSecretName is required" .Values.secrets.auditSecretName -}}
{{- end }}

{{/*
DB password secret name (db-password).
*/}}
{{- define "privacyidea.dbSecretName" -}}
{{- required "secrets.dbSecretName is required" .Values.secrets.dbSecretName -}}
{{- end }}

{{/*
DB host — embedded MariaDB service or external.
*/}}
{{- define "privacyidea.dbHost" -}}
{{- if .Values.mariadb.enabled -}}
{{- printf "%s-mariadb" (include "privacyidea.fullname" .) -}}
{{- else -}}
{{- required "database.host is required when mariadb.enabled is false" .Values.database.host -}}
{{- end -}}
{{- end }}

{{/*
DB name.
*/}}
{{- define "privacyidea.dbName" -}}
{{- if .Values.mariadb.enabled -}}
{{- .Values.mariadb.auth.database -}}
{{- else -}}
{{- .Values.database.name -}}
{{- end -}}
{{- end }}

{{/*
DB user.
*/}}
{{- define "privacyidea.dbUser" -}}
{{- if .Values.mariadb.enabled -}}
{{- .Values.mariadb.auth.username -}}
{{- else -}}
{{- .Values.database.user -}}
{{- end -}}
{{- end }}

{{/*
Common secret volume mounts shared across all PI containers.
*/}}
{{- define "privacyidea.secretVolumeMounts" -}}
- name: secrets
  mountPath: /run/secrets/enckey
  subPath: enckey
  readOnly: true
- name: secrets
  mountPath: /run/secrets/pepper
  subPath: pepper
  readOnly: true
- name: secrets
  mountPath: /run/secrets/secret_key
  subPath: secret-key
  readOnly: true
- name: audit-secrets
  mountPath: /run/secrets/audit_key_private
  subPath: audit-key-private
  readOnly: true
- name: audit-secrets
  mountPath: /run/secrets/audit_key_public
  subPath: audit-key-public
  readOnly: true
- name: db-secret
  mountPath: /run/secrets/db-password
  subPath: db-password
  readOnly: true
{{- end }}

{{/*
Common secret volumes shared across all PI deployments.
*/}}
{{- define "privacyidea.secretVolumes" -}}
- name: secrets
  secret:
    secretName: {{ include "privacyidea.secretName" . }}
- name: audit-secrets
  secret:
    secretName: {{ include "privacyidea.auditSecretName" . }}
- name: db-secret
  secret:
    secretName: {{ include "privacyidea.dbSecretName" . }}
{{- end }}

{{/*
Redis URL (if enabled).
*/}}
{{- define "privacyidea.redisUrl" -}}
{{- if .Values.redis.enabled -}}
{{- if .Values.redis.password -}}
{{- printf "redis://:%s@%s-redis:6379/0" .Values.redis.password (include "privacyidea.fullname" .) -}}
{{- else -}}
{{- printf "redis://%s-redis:6379/0" (include "privacyidea.fullname" .) -}}
{{- end -}}
{{- end -}}
{{- end }}
