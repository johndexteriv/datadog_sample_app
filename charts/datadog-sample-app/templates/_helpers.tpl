{{/* Chart name, overridable. */}}
{{- define "app.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{- define "app.fullname" -}}
{{- if .Values.fullnameOverride -}}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- $name := default .Chart.Name .Values.nameOverride -}}
{{- if contains $name .Release.Name -}}
{{- .Release.Name | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" -}}
{{- end -}}
{{- end -}}
{{- end -}}

{{- define "app.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{- define "app.labels" -}}
helm.sh/chart: {{ include "app.chart" . }}
app.kubernetes.io/name: {{ include "app.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end -}}

{{- define "app.serviceAccountName" -}}
{{- if .Values.serviceAccount.create -}}
{{- default (include "app.fullname" .) .Values.serviceAccount.name -}}
{{- else -}}
{{- default "default" .Values.serviceAccount.name -}}
{{- end -}}
{{- end -}}

{{- define "app.image" -}}
{{- printf "%s:%s" .Values.image.repository (default .Chart.AppVersion .Values.image.tag) -}}
{{- end -}}

{{/*
Kubernetes object name for one entry in .Values.services.
Call with: (dict "root" $ "name" <serviceEntryName>)
*/}}
{{- define "app.componentName" -}}
{{- printf "%s-%s" (include "app.fullname" .root) .name | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/*
Cluster DNS for the next hop. Empty when the entry is terminal, which the app reads as
"stop here". Derived rather than hardcoded so the chart works in any namespace and under
any release name.
Call with: (dict "root" $ "name" <downstreamName>)
*/}}
{{- define "app.downstreamURL" -}}
{{- if .name -}}
{{- printf "http://%s.%s.svc.cluster.local" (include "app.componentName" .) .root.Release.Namespace -}}
{{- end -}}
{{- end -}}

{{/*
Validates .Values.services before anything renders. A `downstream` typo would otherwise
produce a chain that dead-ends on a DNS error, which is indistinguishable from "the
backend is not receiving traces" and expensive to diagnose.
*/}}
{{- define "app.validateChain" -}}
{{- if not .Values.services -}}
{{- fail "services must contain at least one entry" -}}
{{- end -}}
{{- $names := list -}}
{{- range $i, $svc := .Values.services -}}
{{- if not (kindIs "map" $svc) -}}
{{- fail (printf "services[%d] is not a mapping. Overriding one list entry with --set replaces it wholesale and blanks out its siblings; use a values file (-f) to change the chain instead." $i) -}}
{{- end -}}
{{- range $field := list "name" "role" "ddService" -}}
{{- if not (get $svc $field) -}}
{{- fail (printf "services[%d] is missing required field %q" $i $field) -}}
{{- end -}}
{{- end -}}
{{- if has $svc.name $names -}}
{{- fail (printf "services[%d].name=%q is a duplicate; names must be unique because Kubernetes object names derive from them" $i $svc.name) -}}
{{- end -}}
{{- $names = append $names $svc.name -}}
{{- end -}}
{{- range .Values.services -}}
{{- if and .downstream (not (has .downstream $names)) -}}
{{- fail (printf "services[%s].downstream=%q does not match any entry in services (known: %s)" .name .downstream (join ", " $names)) -}}
{{- end -}}
{{- if and .downstream (eq .downstream .name) -}}
{{- fail (printf "services[%s].downstream points at itself, which would loop forever" .name) -}}
{{- end -}}
{{- end -}}
{{- end -}}
