{{/* vim: set filetype=mustache: */}}

{{/*
Expand the name of the chart.
*/}}
{{- define "crdconversion.name" -}}
{{- printf "%s-%s" .Release.Name .Chart.Name | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/*
Create labels
*/}}
{{- define "crdconversion.labels" -}}
app.kubernetes.io/name: {{ include "crdconversion.name" . }}
helm.sh/chart: {{ .Chart.Name }}-{{ .Chart.Version }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end -}}

{{/*
Expand service account name.
*/}}
{{- define "crdconversion.serviceAccountName" -}}
{{- default (include "crdconversion.name" .) .Values.crdconversion.serviceAccount.name -}}
{{- end -}}

{{/*
Expand cluster role and cluster role binding name.
*/}}
{{- define "crdconversion.clusterRoleName" -}}
{{- printf "%s-%s-%s" .Release.Name .Chart.Name .Release.Namespace | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{- define "crdconversion.logsConfigName" -}}
{{ printf "%s-logs-config" (include "crdconversion.name" .) }}
{{- end }}