# OCI 集群

OCI 上 k0s 集群（`infrastructure/oci/k0s/`）的 Flux 入口。Flux 版本固定在
`flux-system/gotk-components.yaml`（只装 source/kustomize/helm/notification，没有 image automation）。

## 首次 bootstrap

合并后在 laptop 上执行。admin kubeconfig 在 Bao 的 `kv/infra/oci-k0s` 字段 `kubeconfig`，
由 `infrastructure/oci/k0s/run.py apply` 写入；取出来放 tmpfs，用完删掉：

```bash
kubectl apply --server-side -k clusters/oci/flux-system
```

第一次会报 GitRepository/Kustomization 的 "resource mapping not found"（CRD 刚建，还没注册好），
再执行一次即可。之后 Flux 自己管理自己（root Kustomization 包含 `flux-system`）。GitRepository 匿名读取公开仓库，
不需要 Git 凭据。root Kustomization 保持 `prune: false`，各组件在 `apps/<name>.yaml` 里自己决定。
