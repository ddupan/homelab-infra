# doco-cd — laptop 上 compose 栈的合并即部署

[doco-cd](https://doco.cd) 每 5 分钟拉一次 GitHub `main`，`.doco-cd.yaml` 里列出的栈有变化就 `docker compose up`。
合并到 main 就是上线，和 Flux（k3s）、chef.yml（Cinc 节点）、host-deploy（Ansible 版本变量）一样。
Renovate 改 compose 里的 image 后，合并即生效。

## 为什么是 doco-cd（DEV-29，2026-12-17）

之前所有 compose 栈都靠人在 `~/services` 里 `docker compose up`。那是多个会话共用的工作副本，跟踪的是已经冻结的
Gitea 远端，所以 main 上的升级（例如 pdns 5.0.11）合并后不会上线，线上还有没进 git 的改动。

- **不选扩展 host-deploy**：CI 要能用 SSH 操作 laptop 的 docker，等于拿到单点 laptop 的 root；而且 host-deploy
  只收"坏一次代价小"的组件，blocky（全屋 DNS）不符合。
- **不选全部搬进 k3s**：blocky 故意留在 compose（见 `apps/blocky/README.md`），netboot 需要 host 网络做 proxyDHCP，
  搬完仍剩一类东西要另一种机制。
- **拉取式**：不需要从外部访问 laptop；拉取失败只是这一轮不部署，正在跑的容器不受影响。
  选 doco-cd 而不是 Komodo：只有一台主机，用不上 Komodo 的 UI 和多主机管理。

信任边界和 Flux 相同：能合并到 main 的人可以在 laptop 上跑任意容器（Flux 已经能在同一台机器上的 k3s 里做到）。

## 加一个栈之前

1. image 钉 tag 和 digest（`name:tag@sha256:…`），Renovate 才能跟踪。
2. **会写数据的挂载不能用相对路径。** doco-cd 每个版本从各自的目录部署，相对路径的 bind mount 在下一个版本就换了
   目录，写进去的数据等于丢了。数据用命名卷（写 `name:`，与 project 名脱钩）或绝对路径；只读的配置文件可以用相对路径，
   内容变了容器会重建。注意这些文件在容器里属于 root：只认文件属主的程序（netboot 的 `--tftp-secure` TFTP）会拒绝它们。
3. deployment 的 `name` 要等于现有的 compose project 名（`docker compose ls`），这样接管的是同一个 project，
   命名卷和容器名都不变。
4. 线上与 main 的差异先收回 git 或确认丢弃，接管的第一次部署就是把 main 原样推上去。
5. 需要密钥的栈：值从 Bao 取，写进 laptop 上的 `/etc/doco-cd/secrets/<栈>.env`（root、0600），deployment 里用
   `env_files: [/etc/doco-cd/secrets/<栈>.env]` 做变量替换。仓库是公开的，密钥不进 git，SOPS 加密的也不进。
   轮换时改这个文件，再推一个碰到该栈的提交（或 `docker restart doco-cd`），它才会重新部署。

## 首次启动（只需一次）

doco-cd 会部署自己（`SELF_UPDATE_ENABLED`），所以只有第一次要手动：

```bash
git clone --depth 1 https://github.com/ddupan/homelab-infra.git /tmp/doco-bootstrap
cd /tmp/doco-bootstrap/apps/doco-cd && docker compose -p doco-cd up -d
```

第一轮轮询后它会从自己的数据目录重新部署自己，之后 `/tmp/doco-bootstrap` 可以删除。

## 出问题时

- 告警：`DocoCdUnavailable`、`DocoCdDeploymentFailing`、`DocoCdPollStalled`（`platform/observability/metrics/rules/doco-cd.yaml`）。
- `docker logs doco-cd` 里有每次部署的 compose 输出。
- 失败时的行为（2026-12-17 用 0.141.1 实测）：
  - **拉不到 image**（tag 写错、WAN 断）：旧容器原样运行，每轮轮询重试，`doco_cd_deployment_errors_total` 持续增长。
  - **新容器起来但 unhealthy**：旧容器已经被替换，doco-cd 只报失败并重启新容器，**不会回滚**。
    回退的唯一方式是修 main（revert 或修复）。
- 临时停止自动部署：`docker stop doco-cd`。重新启动后它会把 main 推上去。
