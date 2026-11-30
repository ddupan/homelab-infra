#!/usr/bin/env bash
# The kube-state-metrics chart ships a ServiceMonitor; the VM operator's Prometheus converter turns that
# into a VMServiceScrape automatically, so no hand-written scrape CR is needed here.
set -euo pipefail

helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
helm repo update prometheus-community

helm upgrade --install kube-state-metrics prometheus-community/kube-state-metrics \
  --namespace monitoring \
  --set prometheus.monitor.enabled=true \
  --wait
