#!/usr/bin/env bash
set -euo pipefail

kubectl apply -f vlsingle.yaml

helm repo add vm https://victoriametrics.github.io/helm-charts/
helm repo update vm

helm upgrade --install victoria-logs-collector vm/victoria-logs-collector \
  --namespace monitoring \
  --values collector-values.yaml \
  --wait
