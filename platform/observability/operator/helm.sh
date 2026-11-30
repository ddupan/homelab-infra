#!/usr/bin/env bash
set -euo pipefail

kubectl apply -f ../namespace.yaml

helm repo add vm https://victoriametrics.github.io/helm-charts/
helm repo update vm

helm upgrade --install vm-operator vm/victoria-metrics-operator \
  --namespace monitoring \
  --values values.yaml \
  --wait
