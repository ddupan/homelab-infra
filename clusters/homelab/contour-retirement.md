# Contour 退役清理（已完成）

本文是历史记录。Envoy Gateway 接管全部 `Gateway` 和 `HTTPRoute` 之后，Contour 在集群中只剩
gateway provisioner、RBAC、旧 `GatewayClass` 和没有实例的 CRD，不再承载流量；这些残留随后
被清理。2026-11-29 现场核实主集群已无任何 Contour 残留：没有 `projectcontour` namespace、
没有 `contour` GatewayClass，`projectcontour.io` 的五个 CRD 已删除，全集群按 `contour`
关键字扫描资源零命中。

清理当时按以下顺序执行：

1. 应用更新后的 `platform/cert-manager/clusterissuer-bao-acme.yaml`，把 OpenBao
   HTTP-01 solver 改到 `envoy-gateway-system/eg` 的 `http` listener；
2. 确认 `Gateway/eg` 为 `Programmed=True`，所有现用 `HTTPRoute` 保持正常；
3. 删除 `GatewayClass/contour`；
4. 删除 `projectcontour` namespace；
5. 删除名称包含 `contour` 的遗留 ClusterRole/ClusterRoleBinding；
6. 确认所有 Contour 自定义资源均为空后，删除 `projectcontour.io` 的五个 CRD；
7. 复查 Envoy Gateway、证书、DNS 和现用入口。

这些对象是 Flux 启用前留下的孤立资源，所以由本机 `kubectl` 手工清理，而不是交给 Flux：
root Kustomization 当时保持 `prune: false`，不会借 bootstrap 顺带删除 brownfield 资源。
