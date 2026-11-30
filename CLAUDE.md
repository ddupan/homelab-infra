# Working in this repo

Homelab infrastructure-as-code. Independent service folders, no shared build or workspace
manifest. Most of what runs here is **live** — treat it as production for a household, not a
sandbox.

Persistent notes live in `~/.claude/projects/-home-panxiao81-services/memory/`. **Read
`MEMORY.md` first**; it indexes the topology, the incident log, and the traps. Do not re-derive
what is already recorded there.

## Layout

| stack | folders | pattern |
|---|---|---|
| Ansible | `infrastructure/*/ansible/` | `<component>/ansible/{ansible.cfg,inventory/hosts.yml,group_vars/,roles/,*.yml}` |
| Terraform | per-component roots under `apps/` and `infrastructure/` | `<component>/terraform/{versions,main,variables,outputs}.tf`; states remain isolated |
| Kubernetes | `platform/` and `apps/` | manifests or Helm `values.yaml` owned by each component |
| Cinc (Chef) | `infrastructure/chef/` (cookbooks in the `homelab-cookbooks` repo) | policies + locks pushed over SSH by `converge.py`; no server; CI (`chef.yml`) why-runs PRs, applies on merge — see its README |

Single-node **k3s runs on the laptop (192.168.10.127)**, deliberately *not* a Proxmox cluster
member. It is also the NFS server, libvirt host (AD DC, OpenBao, Windows), and netboot.xyz
appliance — the single point of failure for most of the lab.

**Read a component's README/runbook before changing it** — its traps live there, e.g. retro
floppies (`infrastructure/proxmox/ansible/roles/pve_floppy/`), Incus (CI-owned, `pki-incus`),
adding a LAN service (`platform/envoy-gateway/`), IPAM (`infrastructure/network/`), DNS records
(`infrastructure/dns/`), identity (`apps/iam-login/`; Authelia, Keycloak, Casdoor retired).

## Conventions

- **Comment the WHY, not the what.** Roles here explain why a setting exists and what breaks
  without it. Match that density; it is the main defence against re-learning the same traps.
- **文档不记录易过时的事实。** 版本号、pin、digest、当前状态、阶段进度、数量这类值必然与 Git 里的
  清单脱节：改写为指向权威源的指针（如"版本见 `platform/<component>/helmrelease.yaml`"），运行
  状态让读者去 Flux/监控查；文档只写清单表达不了的 WHY 与陷阱。带日期的实测/事故记录可以保留，
  但写成历史，不写成现状。
- **Do not update `CHANGELOG.md`** — a frozen snapshot (one shared file per PR caused conflicts
  and duplicated Git history). Durable service knowledge → component README/runbook; agent
  traps → here; individual changes → commits/PRs.
- **Idempotency is the acceptance test:** a second run reports `changed=0`. A task that cannot be
  idempotent (a reconcile action) says so in a comment.
- **Terraform roots stay per-service, never one central root** (rejected 2026-07-26): roots use
  different providers *and* interactive auth (`bao login -method=oidc`, `az login`, API tokens),
  so a shared root needs every credential valid just to `plan`, and puts OpenBao's PKI in the
  blast radius of every apply.
- **Ownership boundary** (from OpenBao, copy it): Terraform owns API-level configuration;
  Ansible owns the machine and what Terraform must not own — key material, secrets it cannot
  read back.
- Play separation: re-runnable baseline in `site.yml`; one-way or destructive operations get
  their own playbook (`cluster.yml`, `linstor.yml`), often behind an extra `-e` flag.

## Tooling

- **CI 的依赖下载经 Artifact Keeper**（`ci-actions/setup-artifact-keeper`，`https://artifacts.lab.ddupan.top`）：
  pypi、npm、Go 模块、Ansible Galaxy、Terraform provider 都走内部 pull-through 缓存。lockfile 里
  **写公共 registry 的地址是标准形式**，不是绕过代理：npm 按 `.npmrc` 的 `registry=` 把
  `package-lock.json` 里的 `registry.npmjs.org` 改写到代理，uv 用 `UV_DEFAULT_INDEX`。Renovate
  生成的就是公共地址；resolved 地址在公共 registry 与代理之间切换不改变下载路径，不算供应链变化。
- **PR 上的 flux-diff 评论**是 flate 对合并基线与 PR 分别渲染后的差异。合并 main 即由 Flux 上线，
  没有预发环境；HelmRelease 的 upgrade 策略决定失败后自动回滚（remediation）还是原样重试
  （RetryOnFailure），回滚撤不回数据库 migration 和 CRD。只有 CRD 真的变化时才有"CRD 变更"小节。
- Python CLIs via **uv**. Ansible:
  `uv tool install ansible-core --with ansible --with paramiko --with pywinrm --with hvac`
  ⚠️ `uv tool install ansible` alone exposes only `ansible-community`, **not** `ansible-playbook`.
  ⚠️ Without `pywinrm` every `ansible.windows.*` task on `windows_admin` hosts dies with "No
  module named 'winrm'" (missing on 2026-07-26; it also brings `requests-ntlm` for the `ntlm`
  transport). Without `hvac`, `community.hashi_vault` lookups fail with a `no_log`-censored
  error (added 2026-10-04).
- `deb822_repository` is **`ansible.builtin`**, not `community.general`.
- ⚠ **vyos-rtr has one CLI-config writer**, `infrastructure/proxmox/ansible/roles/vyos_router`
  (`match: enforce` over `vyos_owned_paths`): never add a second writer or widen the owned paths —
  read its README first. `cli-shell-api showConfig` 尾随节点名不是过滤条件，会输出含密钥的完整配置。

## Secrets

- **OpenBao** (`bao.lab.ddupan.top`, host .8) is the secrets store and the **internal CA**.
  ⚠ Always by HOSTNAME — its Let's Encrypt cert has DNS SANs only, so `192.168.10.8` and
  `127.0.0.1` fail TLS. The old `bao.ad.ddupan.top` stays valid long-term: AIA/CRL/ACME URLs in
  already-issued certs, and the ACME accounts of cert-manager, PVE and dc1, point at it.
- **On the dev machine, get homelab secrets by logging in to Bao with SPIRE first**
  (`auth/jwt-spire`, role `local-development`, uid 1000 so not under `sudo`; details in
  `platform/spire/README.md`). Don't look elsewhere or ask for a `BAO_TOKEN` unless it fails;
  `bao login -method=oidc` is for a person exceeding that policy (e.g. applying
  `infrastructure/openbao/terraform` locally).
- **Kubernetes Secrets come from OpenBao** via External Secrets Operator (`platform/external-secrets/`),
  authenticating with its own ServiceAccount JWT — no credential stored in the cluster. Gitignored
  `<svc>/secret.yaml` files remain as **break-glass** for when bao is down.
- **Only `infrastructure/openbao/` still uses `ansible-vault`** (password `.vault_pass`,
  gitignored) so no deployer — later CI — needs a password that also opens Bao's bootstrap
  secrets; others read OCI Vault (oci, #838) or Bao at play start (samba-ad, proxmox `pve_auth`,
  VAULT_TOKEN). Don't add a new ansible-vault file.
- Plaintext-but-**gitignored** (nothing consumes them as Ansible vars):
  `infrastructure/proxmox/vyos/credentials.yml` (only an inventory comment refers to it) and
  `infrastructure/proxmox/pxe/answer/*.toml` (read by the PXE installer).
- **Never** print, copy, or commit live credentials. The tailscale-operator OAuth client lives in
  Bao `kv/k8s/tailscale-operator` (Flux since 2026-11-03); a local gitignored
  `apps/tailscale/helm.sh` is obsolete but holds a live copy — delete it, don't reuse it.

**Rebuild order — bao comes first**, rooted in one hardware key (repo + YubiKey →
`.vault_pass.gpg` → ansible-vault → bao → ESO): `infrastructure/openbao/README.md` "Rebuild order".

## Environment constraints

- **The WAN fails at random** (bad ISP): internet fetches need `retries`/`until`. **Do not debug
  the router for this** (`flaky-wan-isp` memory).
- ⚠ **Check the VPN before blaming the WAN.** `openvpn-client@naist` (tun0) once accepted
  **58 pushed routes** incl. CDNs (`104.21/16`, `172.67/16`, `151.101/16`), so a dead tunnel
  broke Gitea and `pypi.org` (2026-07-28). **Since 2026-09-11** `naist.conf` `pull-filter`s keep
  only NAIST's (`163.221.0.0/16`, `192.218.128.0/23`, `2001:df3:540::/48`), but a dead tunnel
  still shows `active running` and NAIST addresses (`www.naist.jp`, 163.221.8.230) blackhole from
  the laptop and **pods** while working from outside. `NaistVpnDown` alerts. Diagnose: `ip route get <failing-ip>` (`dev tun0` = the VPN ate it),
  `journalctl -u openvpn-client@naist` (repeated `TLS key negotiation failed` = no answer on UDP
  1194). openvpn retries every 5 min, so `systemctl restart` rarely helps;
  `~/scripts/netrestart/main.py` bounces the WAN uplink and **cannot** fix this.
- ⚠ **IPv6 is broken on the laptop and looks like a VPN problem but is not.** `br0` has **no
  global IPv6 address** (`net.ipv6.conf.all.forwarding=1` from libvirt/k3s makes `accept_ra`
  `0`, so no SLAAC) yet has a NetworkManager v6 default route, so packets leave `br0` with
  `tun0`'s source address and sockets sit in `SYN-SENT`. **`ip route get` shows `dev br0` and looks innocent — the
  tell is the source address.** Diagnose: `ss -tnp | grep SYN-SENT`, `ip -6 addr show scope global`.
  `curl` hides it (Happy Eyeballs); **`.NET`/`pwsh` does not** — hence
  `DOTNET_SYSTEM_NET_DISABLEIPV6=1` for anything PowerShell. Real fix (unapplied, needs a change
  window): `net.ipv6.conf.br0.accept_ra=2`.
- **Interactive device-code logins deadlock under `!` and plain redirection** (`!` output shows
  only on exit; PowerShell buffers when redirected). Run under a PTY, backgrounded, and grep the
  log for the code: `script -qfc "pwsh -NoProfile -File <script>" /tmp/.../log` (M365 DKIM
  scripts, 2026-07-28).
- **Internal name resolution must never depend on the WAN.** k3s CoreDNS routes `ad.ddupan.top`
  straight to the DC; PVE nodes use the DC first. A pod timing out resolving *anything* → suspect
  DNS search-domain fallout before the service.
- The Proxmox cluster is **almost entirely HA-free**; guests are disposable. **Exception
  (2026-07-26): `vm:100` (`vyos-rtr`) is HA**, so **fencing is armed cluster-wide** — a node
  losing quorum self-reboots, and corosync has a single ring. See `infrastructure/proxmox/README-ha.md`.

## Working rules

- Check end state (`pvesm status`, `linstor node list`, `kubectl get pod`, `show ip route`), and
  **test from a second host before concluding "the network is broken"** — a failure reproduced
  only on the laptop is a laptop problem; `ssh root@192.168.10.4` and retry there.
- **Scan for secrets case-INSENSITIVELY.** A live Postgres password reached a commit because grep
  matched `password` but not `PASSWD:`. Match content, not filenames: the worst finds of
  2026-07-28 were in `values.yaml`, `accounts.json` and `auth.json`.
- **`.gitignore` does not untrack what is already staged** (a rule added after `git add` still
  commits the file), and `git check-ignore` skips indexed
  files — a false all-clear. Use `git check-ignore --no-index` and `git rm --cached`.
- **A `.tfplan` is a zip containing a full `tfstate`** and walks past `*.tfstate` rules. Ignore
  `*.tfplan` everywhere.
- **SPIRE CLI JSON can be an array of response blocks** — never print credential containers or
  put fetched JWTs in argv/Pod logs; extraction recipe in `platform/spire/RUNBOOK.md` §5.
- **Quoting does not survive two ssh hops**: in `ssh pve1 "ssh pve3 'cmd | qm monitor 103'"` the
  tail runs on the **jump host**, silently if stderr is discarded (a `screendump` ran on pve1).
  Send `echo <b64> | base64 -d | bash` and have the remote print freshness proof (an `mtime`).
- ⚠ **`pkill -f <pattern>` matches the shell running it**, even via a *start* command on the same
  line. Bracket a character (`atmodem[.]py --conn[e]ct`) — only works if that bracketed form is
  literally on your command line — and kill in a **separate invocation**.
- **A free-looking port on 192.168.10.127 may not be free.** Non-root `ss` hides `docker-proxy`;
  k3s `LoadBalancer` services (svclb hostPorts, e.g. spire-server on `:8081`) own
  `.127:<port>` purely via iptables. kube-proxy's DNAT runs before Docker's, so a clashing compose
  mapping fails *silently* (bit pdns on 2026-10-04). Check `sudo ss -tlnp`,
  `sudo iptables -t nat -S | grep 'dport <port>'` and `kubectl get svc -A` first.
- **Guard destructive commands.** Before `sgdisk`/`wipefs`/`vgremove`/`dd`, assert the target
  (`lsblk -dno TYPE` == `disk`); a wrong device once destroyed LVM metadata on two live nodes.
  Derive parent disks from **sysfs**, never `lsblk -no PKNAME` without `--nodeps`.
- Don't wait on a `serial: 1` playbook to answer what one `ssh` would settle.
- **Edit YAML with YAML-aware tools** — a regex sweep over multiple literal blocks silently
  corrupted a Helm values file. `helm get values <rel> -n <ns>` is the reliable backup.
- `--check --diff` first on anything touching a live system.
