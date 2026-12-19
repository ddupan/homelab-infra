# agentplane 的沙箱身份

agentplane（github.com/ddupan/agent-plane，跑在 hermes VM 上）在 OpenSandbox 租户 `hermes`
（namespace `opensandbox-agent`）里为每个 run 开一个 Kata 沙箱。沙箱里的 Claude Code 用**自己的**
SPIFFE 身份向 iam-login 换 token 访问 `/mcp`，沙箱里不存任何密钥。

## 怎么拿到身份

Kata guest 连不到节点 agent 的 socket（`platform/sandbox-kata/README.md` "Guest 内 SPIFFE 身份"），
所以每个沙箱 Pod 自带一个 guest 内 agent：

1. agentplane 建沙箱时带 label `ddupan.top/spiffe=kata-agent`；`MutatingAdmissionPolicy`
   `agentplane-spire-agent` 给这种 Pod 注入 native sidecar `spire-agent`、`shareProcessNamespace`、
   socket emptyDir（各容器 `/run/spire/sockets/agent.sock`，`SPIFFE_ENDPOINT_SOCKET`）和只挂给 agent 的
   PSAT（aud `spire-server`），并把 ServiceAccount 改成 `spire-kata-agent`。别的租户的沙箱不匹配。
2. agent 以 `k8s_psat` cluster `sandbox/kata` 向中央 server 证明自己，agent ID 含 Pod UID
   （`platform/spire/values.yaml` podAgents 的 allowlist 里有 `opensandbox-agent:spire-kata-agent`）。
3. agentplane 读出 Pod UID，建 `ClusterStaticEntry` `agentplane-<run>`：parent
   `spiffe://ddupan.top/spire/agent/k8s_psat/sandbox/kata/<PodUID>`，SPIFFE ID
   `spiffe://ddupan.top/agent/hermes/run/<run>`，selector `unix:uid:1000`（镜像里的 `agent` 用户）。
   entry 同步到 agent、能取到 SVID 之后才启动 Claude Code；收尾时先删 entry 再删沙箱。
4. 沙箱里 `mcp-auth-headers` 取 JWT-SVID（aud `https://sso.ddupan.top`），以 iam-login 机器客户端
   `agentplane-sre`（spiffeId `spiffe://ddupan.top/agent/hermes/run/*`）换 token；MCPRoute 按 `sub`
   放行这个客户端（`apps/ai-gateway/mcp.yaml`）。

`ClusterStaticEntry` 是集群级的，RBAC 管不住 agentplane 写什么 entry；`ValidatingAdmissionPolicy`
`agentplane-spiffe-entries` 把它限定在 `agent/hermes/run/*`、parent 为 sandbox/kata 的 Pod agent、
只按 unix uid 选择。

## 一次性步骤

agentplane 用 ServiceAccount `agentplane-controller` 的长期 token 访问本集群（`controller.yaml` 里的 HACK）。
Flux 建好 Secret 后，把它写进 Bao，然后不再碰：

```bash
# sandbox1 上以 root 执行；输出直接写入 Bao，不落盘、不打印
s=opensandbox-agent/agentplane-controller-token
k3s kubectl -n ${s%/*} get secret ${s#*/} -o jsonpath='{.data.token}' | base64 -d \
  | bao kv put -mount=kv infra/agent-plane/sandbox token=-
k3s kubectl -n ${s%/*} get secret ${s#*/} -o jsonpath='{.data.ca\.crt}' | base64 -d \
  | bao kv patch -mount=kv infra/agent-plane/sandbox ca=-
```

## 验收

```bash
# 注入是否生效（server-side dry-run 会经过 admission，不创建任何东西）
k3s kubectl -n opensandbox-agent run probe --image=busybox --labels=ddupan.top/spiffe=kata-agent \
  --dry-run=server -o yaml | grep -E 'serviceAccountName|shareProcessNamespace|name: spire-agent'
# 越界的 entry 会被拒（用 agentplane-controller 的身份）
k3s kubectl --as=system:serviceaccount:opensandbox-agent:agentplane-controller create --dry-run=server -f - <<'Y'
apiVersion: spire.spiffe.io/v1alpha1
kind: ClusterStaticEntry
metadata: {name: agentplane-probe}
spec: {className: spire-mgmt-spire, parentID: spiffe://ddupan.top/spire/server, spiffeID: spiffe://ddupan.top/agent/muse, selectors: ["unix:uid:0"]}
Y
```
