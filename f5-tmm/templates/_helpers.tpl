{{/*
Expand the name of the chart.
*/}}
{{- define "tmm.name" -}}
{{- printf "%s-%s" .Release.Name .Chart.Name | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/*
Expand tmm service name.
*/}}
{{- define "tmm.serviceName" -}}
{{- default (include "tmm.name" .) .Values.tmm.service.name }}
{{- end -}}

{{/*
Create tmm labels
*/}}
{{- define "tmm.labels" -}}
app.kubernetes.io/name: {{ include "tmm.name" . }}
helm.sh/chart: {{ .Chart.Name }}-{{ .Chart.Version }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end -}}

{{/*
Expand tmm app name.
*/}}
{{- define "tmm.appName" -}}
{{- default (include "tmm.name" .) .Values.tmm.name -}}
{{- end -}}

{{/*
Create the name of the service account
*/}}
{{- define "tmm.serviceAccountName" -}}
{{- if .Values.tmm.serviceAccount.create -}}
    {{ default (include "tmm.name" .) .Values.tmm.serviceAccount.name }}
{{- else -}}
    {{ default "default" .Values.tmm.serviceAccount.name }}
{{- end -}}
{{- end -}}

{{/*
Expand the observer configmap name
*/}}
{{- define "tmm.observerConfigName" -}}
{{- $observerName := .Values.observer.name | default "observer" -}}
{{- printf "%s-%s-config" (include "tmm.name" .) $observerName -}}
{{- end -}}

{{/*
Expand the fluentbit configmap name
*/}}
{{- define "tmm.fluentbitConfigName" -}}
{{- printf "%s-fluentbit-config" (include "tmm.name" .) -}}
{{- end -}}

{{- define "enableObserver" -}}
{{- and (or (not (index .Values "f5-toda-logging" "enabled" | default false))
            (not (index .Values "f5-toda-logging" "tmstats" "enabled" | default false)))
            (index .Values "observer" "enabled" | default false) -}}
{{- end -}}
{{- define "tmm.logsConfigName" -}}
{{ printf "%s-logs-config" (include "tmm.name" .) }}
{{- end }}

{{/*
Expand the name of the tmm deployment name
*/}}
{{- define "tmm.deployName" -}}
{{- printf "%s-%s" .Release.Name .Chart.Name | trunc 63 | trimSuffix "-" -}}
{{- end -}}


{{/*
Expand the name of the init tcl configmap
*/}}
{{- define "tmm.initTclConfigMapName" -}}
{{- printf "%s-%s-%s" .Release.Name .Chart.Name "init" | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/*
Expand the name of the grpc service name
*/}}
{{- define "tmm.grpcSvcName" -}}
{{- printf "%s-%s-%s" .Release.Name .Chart.Name "grpc-svc" | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/*
Expand the name of the dynamic routing configmap
*/}}
{{- define "tmm.f5drConfigMapName" -}}
{{- printf "%s-%s-%s" .Release.Name .Chart.Name "dr" | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{- define "tmm.f5drTemplateConfigMapName" -}}
{{- printf "%s-%s-%s" .Release.Name .Chart.Name "dr-template" | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/*
Expand the name of the k8s routes prehook service account
*/}}
{{- define "tmm.k8sRoutesPrehookServiceAccount" -}}
{{- printf "%s-%s" .Release.Name "tmm-k8s-routes-prehook-sa" | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/*
Get the name of the stats container to include in annotations.
If tmstats is enabled under f5-toda-logging, use f5-toda-tmstats; otherwise use observer.
*/}}
{{- define "tmm.statsContainer" -}}
{{- $toda := (index .Values "f5-toda-logging") | default (dict) -}}
{{- $tmstats := (index $toda "tmstats") | default (dict) -}}
{{- $tmstatsEnabled := (index $tmstats "enabled") | default false -}}
{{- if $tmstatsEnabled -}}f5-toda-tmstats{{- else -}}{{- default "observer" .Values.observer.name -}}{{- end -}}
{{- end -}}

{{/*
Create a safe name with namespace that fits within 63 characters.
Takes a prefix and appends a truncated namespace with a hash for uniqueness.
Usage: {{ include "tmm.nameWithNamespace" (dict "prefix" "tmm-k8s-routes-prehook-job" "context" .) }}
*/}}
{{- define "tmm.nameWithNamespace" -}}
{{- $prefix := .prefix -}}
{{- $namespace := .context.Release.Namespace -}}
{{- $namespaceHash := $namespace | sha256sum | trunc 5 -}}
{{- $namespaceTrunc := $namespace | trunc 18 | trimSuffix "-" -}}
{{- printf "%s-%s-%s" $prefix $namespaceTrunc $namespaceHash -}}
{{- end -}}
