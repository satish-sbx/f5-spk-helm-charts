{{/*
Expand the name of the chart.
*/}}
{{- define "coremond.name" -}}
{{- .Values.image.name | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Create a default fully qualified app name.
We truncate at 63 chars because some Kubernetes name fields are limited to this (by the DNS naming spec).
If release name contains chart name it will be used as a full name.
*/}}
{{- define "coremond.fullname" -}}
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
Create chart name and version as used by the chart label.
*/}}
{{- define "coremond.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Common labels
*/}}
{{- define "coremond.labels" -}}
helm.sh/chart: {{ include "coremond.chart" . }}
{{ include "coremond.selectorLabels" . }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{/*
Selector labels
*/}}
{{- define "coremond.selectorLabels" -}}
app.kubernetes.io/name: {{ include "coremond.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{/*
Create the name of the service account to use
*/}}
{{- define "coremond.serviceAccountName" -}}
{{- if .Values.serviceAccount.create }}
{{- default (include "coremond.fullname" .) .Values.serviceAccount.name }}
{{- else }}
{{- default "default" .Values.serviceAccount.name }}
{{- end }}
{{- end }}

{{/*
Return  the proper Storage Class
*/}}
{{- define "coremond.storageClass" -}}
{{- if .Values.persistence.storageClass -}}
    {{- if (eq "-" .Values.persistence.storageClass) -}}
        {{- printf "storageClassName: \"\"" -}}
    {{- else }}
        {{- printf "storageClassName: %s" .Values.persistence.storageClass -}}
    {{- end -}}
{{- end -}}
{{- end -}}

{{- define "coremond.logsConfigName" -}}
{{ printf "%s-logs-config" (include "coremond.fullname" .) }}
{{- end }}

{{/*
Validate deployment configuration
*/}}
{{- define "coremond.validateConfig" -}}
{{- if and (eq .Values.kind "Deployment") .Values.initContainers.enabled }}
  {{- fail "ERROR: initContainers can only be enabled with DaemonSet kind. Set kind to 'DaemonSet' or disable initContainers." }}
{{- end }}
{{- if and (eq .Values.platformType "ocp") (ne .Values.kind "DaemonSet") }}
  {{- fail "ERROR: OpenShift (OCP) platform requires kind to be 'DaemonSet'." }}
{{- end }}
{{- end }}


