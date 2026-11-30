#!/usr/bin/env bash
# Requires the metrics/logs/traces backends to exist so the provisioned datasources resolve.
set -euo pipefail

helm repo add grafana https://grafana.github.io/helm-charts
helm repo update grafana

helm upgrade --install grafana grafana/grafana \
  --namespace monitoring \
  --values values.yaml \
  --wait

# Break-glass admin password:
#   kubectl -n monitoring get secret grafana -o jsonpath='{.data.admin-password}' | base64 -d
