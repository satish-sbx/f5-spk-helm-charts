{{/*
Expand the name of the chart.
*/}}
{{- define "cwc.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Create a default fully qualified app name.
We truncate at 63 chars because some Kubernetes name fields are limited to this (by the DNS naming spec).
If release name contains chart name it will be used as a full name.
*/}}
{{- define "cwc.fullname" -}}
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
{{- define "cwc.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Common labels
*/}}
{{- define "cwc.labels" -}}
helm.sh/chart: {{ include "cwc.chart" . }}
{{ include "cwc.selectorLabels" . }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{/*
Selector labels
*/}}
{{- define "cwc.selectorLabels" -}}
app.kubernetes.io/name: {{ include "cwc.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{/*
Create the name of the service account to use
*/}}
{{- define "cwc.serviceAccountName" -}}
{{- if .Values.serviceAccount.create -}}
    {{ default (include "cwc.name" .) .Values.serviceAccount.name }}
{{- else -}}
    {{ default "default" .Values.serviceAccount.name }}
{{- end -}}
{{- end -}}

{{/*
Return  the proper Storage Class
*/}}
{{- define "cwc.util.storageClass" -}}
{{- if .Values.persistence.storageClass -}}
    {{- if (eq "-" .Values.persistence.storageClass) -}}
        {{- printf "storageClassName: \"\"" -}}
    {{- else }}
        {{- printf "storageClassName: %s" .Values.persistence.storageClass -}}
    {{- end -}}
{{- end -}}
{{- end -}}

{{/*
Create service name
*/}}
{{- define "cwc.svcName" -}}
{{- printf "%s-%s.%s" "f5" .Values.cwc.image.name .Release.Namespace | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Create cluster role and namespace role name
*/}}
{{- define "cwc.clusterRoleName" -}}
{{- printf "%s-%s-%s" "f5" (include "cwc.name" .) "clusterrole" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{- define "cwc.roleName" -}}
{{- printf "%s-%s-%s-%s" "f5" (include "cwc.name" .) "role" .Release.Namespace | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Create clusterrolebinding and rolebinding name
*/}}
{{- define "cwc.clusterRoleBindingName" -}}
{{- printf "%s-%s-%s" "f5" (include "cwc.name" .) "clusterrolebinding" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{- define "cwc.roleBindingName" -}}
{{- printf "%s-%s-%s-%s" "f5" (include "cwc.name" .) "rolebinding" .Release.Namespace | trunc 63 | trimSuffix "-" }}
{{- end }}

{{- define "cwc.logsConfigName" -}}
{{ printf "%s-%s-logs-config" "f5" (include "cwc.name" .) }}
{{- end }}

{{- define "cwc.shouldRestrictNodes" -}}
{{- and
    (eq .Values.rbac.multiNSDeployment false)
    .Values.rbac.nodes
    (gt (len .Values.rbac.nodes) 0)
-}}
{{- end }}
