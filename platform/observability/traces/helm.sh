#!/usr/bin/env bash
set -euo pipefail

kubectl apply -f vtsingle.yaml
kubectl -n monitoring wait --for=jsonpath='{.status.updateStatus}'=operational vtsingle/main --timeout=120s || true
kubectl apply -f otel-collector.yaml
