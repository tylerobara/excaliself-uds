{{/*
Expand the name of the chart.
*/}}
{{- define "excaliself.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Create a default fully qualified app name.
*/}}
{{- define "excaliself.fullname" -}}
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
Common labels.
*/}}
{{- define "excaliself.labels" -}}
app.kubernetes.io/name: {{ include "excaliself.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
helm.sh/chart: {{ printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Selector labels for the app pods.
*/}}
{{- define "excaliself.selectorLabels" -}}
app.kubernetes.io/name: {{ include "excaliself.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{/*
Selector labels for the bundled Postgres pods.
*/}}
{{- define "excaliself.postgresSelectorLabels" -}}
app.kubernetes.io/name: {{ printf "%s-postgres" (include "excaliself.name" .) }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{/*
Public base URL of the app.
*/}}
{{- define "excaliself.baseUrl" -}}
{{- default (printf "https://excaliself.%s" .Values.domain) .Values.baseUrl }}
{{- end }}
