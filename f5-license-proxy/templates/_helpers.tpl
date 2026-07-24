{{/*
Create chart name and version as used by the chart label.
*/}}
{{- define "f5-license-proxy.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
f5-license-proxy labels that should be applied to all resources.
*/}}
{{- define "f5-license-proxy.labels" -}}
helm.sh/chart: {{ include "f5-license-proxy.chart" . }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end -}}