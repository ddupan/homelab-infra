# agent-memory

编码代理与个人代理共用的长期记忆服务：MCP（streamable HTTP）在 `https://memory.lab.ddupan.top/mcp`。
代码、镜像构建与设计文档在 GitHub [panxiao81/agent-memory](https://github.com/panxiao81/agent-memory)；
部署由本目录经 Flux 管理（`clusters/homelab/apps/agent-memory.yaml`）。

- **镜像**：`kustomization.yaml` 的 `images`（`ghcr.io/panxiao81/agent-memory:sha-*`，CI 在 main 上推送）。
  initContainer 与主容器共用这一处。
- **认证**：服务自己是 iam-login 的 OAuth 资源服务器（RFC 9728），网关不做认证。令牌的 audience 必须是
  `https://memory.lab.ddupan.top/mcp`（已在 `../iam-login/application.yaml` 的资源白名单里），`sub` 必须在
  `AGENT_MEMORY_ALLOWED_SUBJECTS` 里。
- **数据库**：pg-prod 上的 `agent_memory`（Ayatori 租户，`clusters/ayatori-prod/agent-memory.yaml`，带
  vector、pgroonga、btree_gist），凭据经 `database.yaml` 同步为 `agent-memory-pgprod`。应用经连接池 6432；
  initContainer `agent-memory migrate` 以租户角色直连 5432。
- **Embeddings**：经 AI 网关 `https://ai.lab.ddupan.top/v1`（模型默认值在代码里），网关 key 见
  `external-secret.yaml`。
- **出问题时**：`serve` 启动时先校验配置（退出码 2，列出全部缺失项），再检查 gitleaks 与数据库（退出码 3），
  所以 CrashLoopBackOff 先看 `kubectl -n agent-memory logs deploy/agent-memory --previous`。
  initContainer 卡在等锁：上一次迁移被中断，留下了 yoyo 的锁行（`deployment.yaml` 的注释）。
