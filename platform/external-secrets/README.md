# External Secrets Operator

External Secrets Operator（ESO）把 OpenBao `kv/k8s/*` 下的值投影为 Kubernetes
Secret。`ClusterSecretStore/openbao` 使用 `external-secrets` ServiceAccount 的短期
JWT 登录 OpenBao，不在 Git 中保存长期凭据。

## Flux 接管

release 最初于 2026-07-28 手工安装，现由 Flux HelmRelease 管理，chart 版本以
`helmrelease.yaml` 为准。接管前审计确认：本目录 `values.yaml` 与 Helm stored user values
一致；用固定 chart 渲染的 manifest 与 stored manifest 只有末尾空行差异。

接管分两阶段。第一阶段以 `suspend: true` 登记 HelmRepository、values ConfigMap 与
HelmRelease；合并后确认 source Ready、release revision 未变，Pod UID 保持
不变且零重启。第二阶段只移除 `suspend`，允许 Flux 修正 Helm stored ownership 并
启用 drift detection；chart、values 和子 Kustomization 的 `prune: false` 均不变。

`ClusterSecretStore/openbao` 由本 Kustomization 管理（2026-11-03 纳入；此前手工 apply，
纳入前 `kubectl diff` 确认 spec 一致）。各 ExternalSecret 放在使用方自己的目录里，随其
Kustomization 部署。
