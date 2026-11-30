# DNS 声明与权威边界

记录跟着它的 owner 走：谁创建资源，谁在自己的代码里注册名字；没有母资源的主机手动注册。
不要为了"一览"把记录重新集中到一个文件——那是 AD 时代的折中，2026-10-09 已拆除；同一条规则也是全仓库没有 `terraform_remote_state` 的原因。
`records.yml` 原是 AD DNS 时代的统一清单，现在只剩 split horizon（生成到 Blocky 与 CoreDNS）；
地址池已移到 `../network/ipam.yml`：

| 视图 | 权威或递归服务 | 配置方式 |
|---|---|---|
| 公网 `ddupan.top` | Cloudflare | 直接写在 `infrastructure/cloudflared/terraform`：tunnel 的 CNAME 与 tunnel 路由共用同一份主机名列表（`local.tunnel_ingress`）；`oci-*` 与 `git` 记录由 `infrastructure/oci/terraform/dns.tf` 管理 |
| 内部 `lab.ddupan.top` | PowerDNS（`apps/blocky/`，经 Blocky 条件转发） | zone 与没有母资源的主机在 `terraform/hosts.tf`（手动注册）；有 owner 的记录在 owner 的 root（incus：ayatori-*，etcd `lxc.yml`：etcd-pve*）；HTTPRoute 名由 external-dns 写，临时记录用 Poweradmin |
| AD `ad.ddupan.top` | Samba internal DNS（迁移完成后只剩 AD 自身记录） | `infrastructure/samba-ad/ansible/group_vars/all/dns.yml`，`samba_dns_record` module；incus 的 `incus.ad` 由 `infrastructure/incus/ansible/dns.yml` 自行注册。新名字不再进 AD |
| LAN split horizon | Blocky | 由生成器维护 `customDNS.mapping` 标记块 |
| Kubernetes Pod split horizon | CoreDNS | 由生成器维护 `.server` 标记块 |

## 生成配置

安装了 `uv` 后，在仓库根目录运行：

```bash
uv run infrastructure/dns/generate.py
uv run infrastructure/dns/generate.py --check
```

脚本使用内嵌锁定版本的 PyYAML 和 Jinja2，从 `records.yml` 渲染两个目标：

- `apps/blocky/config.yml` 中带 marker 的 LAN split-horizon mapping；
- `platform/k3s/coredns-custom.yaml` 中带 marker 的 Pod split-horizon server blocks；

公网与 `lab.ddupan.top` 都不经生成器。CI 的 `tf.py` 给 dns 与 incus root 从 bao `kv/k8s/powerdns` 取 API key；
新增一个注册 lab 记录的 root 时把它加进那个判断。

生成文件需要提交进 Git，以便 PR 直接审阅最终配置。CI 执行 `--check`，任何手工修改生成块、
漏跑生成器或非确定性输出都会失败。Jinja 使用 `[[ ... ]]` 作为变量定界符，避免与 CoreDNS
模板表达式 `{{ .Name }}` 冲突。

`backends` 是分阶段接管开关，而不是第二份记录数据：只有已经完成
零变更接管的后端才会生成。把记录加入新的后端前，应先完成相应的 live/state 对账。

## 地址分配（IPAM）

地址规划与 IPAM 见 [`../network/README.md`](../network/README.md)；`generate.py` 仍在这里，
生成 DNS 时一并校验 `../network/ipam.yml`。

## 安全边界

- Samba module 只管理明确列出的 RRset（samba-ad `dns.yml`、incus `dns.yml`），不遍历或清理 zone。
- `_ldap`、`_kerberos`、域控制器 locator 等由 Samba 自动维护的记录不进入 inventory。
- 一个受管 RRset 默认使用 `exact: true`：同名同类型的额外值会被删除，但其他名称和类型
  不受影响。
- DHCP 切换不属于本阶段。Blocky 仍未成为 LAN 客户端的正式 resolver。

## 分阶段接管

1. 用 Samba module 接管现有静态 A RRset，首次 check mode 应为零变更。
2. ~~将 Cloudflare 已有 tunnel DNS 记录导入 Terraform~~：已由 cloudflared root 直接管理。
3. Blocky 与 CoreDNS 已从 `split_horizon.records` 生成；通过 `backends` 分阶段扩展。
4. 验证公网、LAN、Pod、AD 四个视图后，再单独修改 DHCP。

当前 inventory 明确保留一个既有差异：`obj.ddupan.top` 的 `backends` 只有 Blocky，CoreDNS
尚无对应覆盖。本阶段不改变线上语义；后续验证 Pod 侧入口后再加入 `coredns`。

CoreDNS split-horizon 的原因是避免集群内请求经 Cloudflare 公网绕回同一个集群。尤其 Gitea
启动时会访问 OIDC discovery URL（当时为 Authelia，现为 iam-login），公网路径故障曾令其启动失败；生成块仍返回相同 LAN A
记录，并对 AAAA 返回 NOERROR/no-data。

## 服务名迁移：`*.ad.ddupan.top` → `*.lab.ddupan.top`

Samba 最终只保留 AD 自身记录。迁移期间新旧名并存：HTTPRoute 同时挂 `https` 与 `https-lab`
两个监听器（一个监听器只有一个 hostname），lab 记录由 external-dns 自动发布；旧名的 Samba
A 记录等所有客户端切走后再删。

| 批次 | 服务 | 状态 / 还差什么 |
|---|---|---|
| 1 | dns、nexus、s3、metrics-write | 双名。已切：所有 TF backend、seaweedfs provider、nexus TF `nexus_url`（本地已有 `.terraform` 的需 `terraform init -reconfigure`）、zot `regionendpoint`、sandbox vmagent remoteWrite（sandbox 节点用 DC 解析，DC forwarder 已是 Blocky）。批次 1 客户端全部切完 |
| 2 | grafana、backstage | 均随 iam-login 迁移切到 lab，ad 名 301 跳转（Samba A 记录待删） |
| 3 | zot、zot-push | 双名已就绪（HTTPRoute 同时挂 ad 与 lab）；各发布方与部署随各自下一次发版改用 lab 名，清单见 `apps/zot/README.md`；全部切完后再切 `externalUrl`/bearer realm 并退役 ad 名 |
| 4 | spire-server、ayatori-*、sandbox*、nats、pg-prod/dev、bao、spire-oidc、incus | 已完成：sandbox*/ayatori-*/spire-server 的 ad 记录已退役；nats、pg-prod/dev、bao 证书含 ad+lab 双名，bao 的 API/CA 客户端已切到 `bao.lab`。待办：Ayatori 租户 `host`（Ayatori 侧）；bao 的 PKI AIA/CRL/ACME URL 与 ACME directory（`bao.ad` 长期保留）；bao 与 incus 的 OIDC 回调随 IdP 迁移；spire-oidc issuer 已迁到公网名 `spire-oidc.ddupan.top`（`platform/spire/README.md`），lab 名只留给取 JWKS |

Tailnet 客户端靠 MagicDNS split DNS 解析 `lab.ddupan.top`（配置见 `infrastructure/tailscale/terraform/main.tf`）。
