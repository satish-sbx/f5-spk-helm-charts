{{/*
Expand the name of the chart.
*/}}
{{- define "bdosd.name" -}}
{{- printf "%s-%s" .Release.Name .Chart.Name | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/*
Create bdosd labels
*/}}
{{- define "bdosd.labels" -}}
app.kubernetes.io/name: {{ include "bdosd.name" . }}
helm.sh/chart: {{ printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end -}}

{{/*
Expand bdosd app name.
*/}}
{{- define "bdosd.appName" -}}
{{- default (include "bdosd.name" .) .Values.bdosd.name -}}
{{- end -}}

{{/*
Create bdosd labels with component
*/}}
{{- define "bdosd.labelsWithComponent" -}}
{{- $component := .component -}}
{{- $context := .context -}}
app.kubernetes.io/name: {{ include "bdosd.name" $context }}
helm.sh/chart: {{ printf "%s-%s" $context.Chart.Name $context.Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
app.kubernetes.io/managed-by: {{ $context.Release.Service }}
app.kubernetes.io/instance: {{ $context.Release.Name }}
app.kubernetes.io/component: {{ $component }}
{{- end -}}

{{/*
Expand statscollector app name.
*/}}
{{- define "bdosd.statscollectorName" -}}
{{- .Values.bdosd.statscollector_sidecar.name -}}
{{- end -}}

{{/*
Expand fluentbit app name.
*/}}
{{- define "bdosd.fluentbitName" -}}
{{- .Values.bdosd.fluentbit_sidecar.name -}}
{{- end -}}

{{/*
Create the name of the service account
*/}}
{{- define "bdosd.serviceAccountName" -}}
{{- if .Values.global.serviceAccount.create -}}
    {{ default (include "bdosd.name" .) .Values.global.serviceAccount.name }}
{{- else -}}
    {{ default "default" .Values.global.serviceAccount.name }}
{{- end -}}
{{- end -}}

{{/*
BDOSD GRPC service name
*/}}
{{- define "bdosd.grpcServiceName" -}}
{{- .Values.global.bdosd.grpc.name -}}
{{- end -}}

{{/*
List of scrape table names (constant, not overridable via values)
*/}}
{{- define "bdosd.scrapeTableNames" -}}
bdos_hist256_stat,bdos_hist64_stat,bdos_counters_stat,bdos_signature_corr_stat,dos_stat,tmm_stat
{{- end -}}

{{/*
Create the name of the bdosd log level configmap
*/}}
{{- define "bdosd.logsConfigName" -}}
{{ printf "%s-logs-config" (include "bdosd.appName" .) }}
{{- end -}}
