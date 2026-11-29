# Homelab 集群

这里是单节点 k3s 集群的 Flux reconciliation 入口。Flux 版本固定在
`flux-system/gotk-components.yaml`；k3s 不由本仓库安装，运行版本以
`kubectl version` 为准。

## 首次 bootstrap

仓库经过 PR 审查并合并后，在本机从合并后的 `main` 执行：

```bash
sudo k3s kubectl apply -f clusters/homelab/flux-system/gotk-components.yaml
sudo k3s kubectl apply -f clusters/homelab/flux-system/gotk-sync.yaml
```

`GitRepository/flux-system` 匿名读取公开仓库（地址见 `flux-system/gotk-sync.yaml`），不需要
长期 token。源暂时不可达时，已经应用的资源继续运行，Flux 在源恢复后重新同步。

root Kustomization 从 `./clusters/homelab` 开始 reconciliation。初始设置
`prune: false`；在逐项审计现有资源和 field ownership 之前不得开启全局 prune。

计划中的 reconciliation 顺序：

1. namespaces 和 CRD；
2. platform controllers；
3. secret references 和 storage；
4. applications。

首次部署后的最低验证：

```bash
sudo k3s kubectl -n flux-system get pods
sudo k3s kubectl -n flux-system get gitrepositories,kustomizations
```

`gotk-components.yaml` 头部 `Components` 列出的全部 controller、GitRepository 和 root
Kustomization 都必须为 Ready，随后才能
通过单独 PR 引入低风险 canary workload。

## 状态与 prune 策略

本文不记录各组件的接管进度或版本：哪些组件已纳入 Flux 见本目录 `kustomization.yaml`
与 `apps/*.yaml`，运行状态以 `flux get kustomizations,helmreleases -A` 为准，版本以各组件
HelmRelease / source 清单为准。

root Kustomization（`flux-system/gotk-sync.yaml`）保持 `prune: false`；子 Kustomization
是否开启 prune 由各自 `apps/<name>.yaml` 的 `spec.prune` 决定，brownfield 组件在逐项
审计 field ownership 之前保持 `false`。`http-echo` 是最早验证 merge 后自动部署、replicas
漂移修复与 `prune: true` 删除行为的 canary。
