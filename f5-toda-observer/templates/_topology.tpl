{{- define "topology" -}}
topology:
  - name: "f5-observer"
    replicas: {{ .Values.replicas }}
    labels: 
      io.observer.discovery: "true"
    annotations:
      io.observer.target: '{"addr":"f5-observer.{{ .Release.Namespace }}.svc.{{ .Values.clusterDomain }}:8088","group":"aggregator","role":"Aggregator","servername":"f5-observer.{{ .Release.Namespace }}"}'
    headless: true
    serviceAccountName: {{ .Values.serviceAccounts.observer.name | default "f5-observer" }}
    resources: 
      {{ toYaml .Values.resources.observer | nindent 6 }}
    tolerations: 
      {{ toYaml .Values.tolerations.observer | nindent 6 }}
    affinity: 
      {{ toYaml .Values.affinity.observer | nindent 6 }}
    nodeSelector: 
      {{ .Values.nodeSelector.observer | toYaml | indent 2 }}
    config:
      plugins:
        io.observer.insights.scrape: {}
        io.observer.core.dialotel:
          address: {{ .Values.otelAddress }}
        io.observer.aggr.aggr: {}
  - name: "f5-observer-operator"
    replicas: 1
    kind: Deployment
    serviceAccountName: {{ .Values.serviceAccounts.operator.name | default "f5-observer-operator" }}
    resources: 
      {{ toYaml .Values.resources.operator | nindent 6 }}
    tolerations: 
      {{ toYaml .Values.tolerations.operator | nindent 6 }}
    affinity: 
      {{ toYaml .Values.affinity.operator | nindent 6 }}
    nodeSelector: 
      {{ .Values.nodeSelector.operator | toYaml | indent 2 }}
    config:
      plugins:
        io.observer.insights.scrape: {}
        io.observer.operator.operator:
          default_collect_interval: 1m
          sync_delay: 10s
          namespace: {{ .Release.Namespace }}
          namespaces: {{ .Values.watchNamespaces | default (list) | toJson }}
          targets_namespaces: {{ .Values.targets_namespaces | default (list) | toJson }}
          disable_scrape_class: {{ .Values.customResource.disableScrapeClass }}
  - name: "f5-observer-receiver"
    replicas: {{ .Values.replicas }}
    labels: 
      io.observer.discovery: "true"
    annotations:
      io.observer.target: '{"addr":"f5-observer-receiver.{{ .Release.Namespace }}.svc.{{ .Values.clusterDomain }}:8088","group":"receiver","role":"Receiver","servername":"f5-observer-receiver.{{ .Release.Namespace }}"}'
    headless: true
    mountStats: true
    serviceAccountName: {{ .Values.serviceAccounts.receiver.name | default "f5-observer-receiver" }}
    resources: 
      {{ toYaml .Values.resources.receiver | nindent 6 }}
    tolerations: 
      {{ toYaml .Values.tolerations.receiver | nindent 6 }}
    affinity: 
      {{ toYaml .Values.affinity.receiver | nindent 6 }}
    nodeSelector: 
      {{ .Values.nodeSelector.receiver | toYaml | indent 2 }}
    config:
      plugins:
        io.observer.insights.scrape: {}
        io.observer.receiver.targetsscraper: {}
        io.observer.receiver.receiver: {}
{{- end}}
