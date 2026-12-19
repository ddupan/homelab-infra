# 外部看守

laptop 是整个 lab 的单点，同时也是监控栈所在地：它挂了，"没有告警"和"一切正常"无法区分。
这里在 OCI k0s 上跑一套独立的 Prometheus + Alertmanager + blackbox_exporter，自己发 Telegram，
与 laptop 不共享任何组件。2026-12 之前它在 homelab-vm 上由 Ansible 装 Ubuntu 包运行，经 Tailscale 接收告警。

**dead-man**：laptop 的 vmalert 有一条永远在响的 `Watchdog`（severity none，laptop 的
Alertmanager 把它丢进 blackhole），同时推给这里的 `10.0.0.20:9093`（内网 NLB，`service.yaml`）。
这里的 `LabWatchdogMissing` 也永远在响，但被 Watchdog **抑制**。vmalert 给每条告警的 `endsAt` 是
发送时间 + 4×评估间隔（约 2 分钟）；Watchdog 停止到达后抑制解除，约 2–7 分钟内发出告警。
能发现：laptop 离线、k3s / monitoring 命名空间故障、vmalert 停止、VMSingle 查询失败
（`vector(1)` 也要经它执行）、laptop 到 OCI 的线路（VyOS wg42）中断。恢复后告警重新被抑制，
**不会发"已恢复"**。

**其余职责**：

- 经 Cloudflare 从外部探测公网入口，持续 10 分钟失败才报，因为家宽本身会随机掉线。
- 代发 laptop 告警链路自身的故障（`AlertmanagerTelegramDeliveryFailed` 等）：laptop →
  Telegram 坏了的时候，由 laptop 自己发等于没发。laptop 推过来的其余告警一律丢弃，避免重复。

反过来，这里不可达时 laptop 的 vmalert 会累计发送错误，触发 `AlertmanagerErrors`，由 laptop 报出。

规则测试：`promtool test rules apps/outside-watcher/rules.test.yml`（CI 不跑）。

**秘密**：Telegram token 来自 OCI Vault 的 `ansible-outside-watcher`（`external-secret.yaml`），不读 Bao。

⚠ **顺序**：新建或重建时先让 laptop 侧能推到这里，再让这里能发 Telegram；反过来
`LabWatchdogMissing` 会立刻发到生产频道（2026-10-04 首次部署就这样发了一条）。
维护 laptop 监控栈期间临时静默：

```bash
kubectl -n outside-watcher exec deploy/outside-watcher -c alertmanager -- \
  amtool --alertmanager.url=http://127.0.0.1:9093 silence add alertname=LabWatchdogMissing --duration=2h --comment=维护
```
