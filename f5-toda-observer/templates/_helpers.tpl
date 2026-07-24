{{/*
Whole Combined Values
*/}}
{{- define "wholeValues" -}}
release: {{ .Release | toYaml | nindent 2 }}
chart: {{ .Chart | toYaml | nindent 2 }}
values: {{ .Values | toYaml | nindent 2 }}
{{ include "topology" . }}
{{- end }}

{{/*
Selector labels
*/}}
{{- define "selectorLabels" -}}
app.kubernetes.io/name: {{ (index . 0).name }}
app.kubernetes.io/instance: {{ (index . 1).release.Name }}
{{- end }}

{{/*
Create chart name and version as used by the chart label.
*/}}
{{- define "chartLabelValue" -}}
{{- $name    := .Name    | default .name -}}
{{- $version := .Version | default .version -}}
{{- printf "%s-%s" $name $version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Values extra labels
*/}}
{{- define "extraLabels" -}}
{{- if (index . 1).values.extra.labels }}
{{- tpl ((index . 1).values.extra.labels | toYaml) (index . 1).values }}
{{- end }}
{{- end }}

{{/*
Values extra pod labels
*/}}
{{- define "extraPodLabels" -}}
{{- if (index . 1).values.extra.podLabels }}
{{- tpl ((index . 1).values.extra.podLabels | toYaml) (index . 1).values }}
{{- end }}
{{- end }}

{{/*
Common labels
*/}}
{{- define "observer.labels" -}}
helm.sh/chart: {{ include "chartLabelValue" (index . 1).chart }}
{{- $appVersion := (index . 1).chart.AppVersion | default (index . 1).chart.appVersion }}
{{- if $appVersion }}
app.kubernetes.io/version: {{ $appVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ (index . 1).release.Service }}
{{ include "selectorLabels" . }}
{{- include "extraLabels" . }}
{{- end }}

{{- define "observer.logsConfigName" -}}
{{ printf "%s-logs-config" (.name) }}
{{- end }}