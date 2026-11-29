# cert-manager — certificate issuance

Gives LAN services on `ad.ddupan.top` real, auto-renewing X.509 certs. Added 2026-07-25
so NetBox could be served at `https://netbox.ad.ddupan.top` without a hand-issued cert.

- Chart: `jetstack/cert-manager` (version pinned in `helmrelease.yaml`), namespace `cert-manager`
- Two `ClusterIssuer`s, because the homelab has two ACME sources

| issuer | CA | challenge | use it when |
|---|---|---|---|
| `letsencrypt` | Let's Encrypt (public) | DNS-01 via Cloudflare | browsers must trust it with no CA install |
| `bao-acme` | OpenBao internal PKI (`../../infrastructure/openbao`) | HTTP-01 via the shared gateway | no WAN dependency, or the name must stay out of CT logs |

## The wildcards, and why

`certificate-wildcard-lab.yaml` and `certificate-wildcard-ad.yaml` each issue **one** wildcard
cert into `envoy-gateway-system`, served by the shared Gateway's `https-lab` (`*.lab.ddupan.top`,
for new names) and `https` (legacy `*.ad.ddupan.top`) listeners. The few exact public names
have their own `certificate-*.yaml`; which listener uses which Secret is in
`../envoy-gateway/gateway.yaml`.

Consequences worth understanding:

- **Adding a service costs no certificate work.** An `HTTPRoute` on the `https-lab` listener is
  the whole job; external-dns publishes its `lab.ddupan.top` name. No Gateway edit.
- **Internal hostnames stay out of Certificate Transparency logs.** Every Let's Encrypt
  issuance is published publicly; per-host certs would make the internal estate
  enumerable by anyone. One wildcard entry leaks one name per zone.
- The Secret **must** live in `envoy-gateway-system` (the Gateway's namespace): a listener may only reference a
  Secret in the Gateway's own namespace unless a `ReferenceGrant` exists.
- `*.ad.ddupan.top` matches one label only, so the apex `ad.ddupan.top` is listed as an
  explicit second SAN.

## Two traps that will cost you an hour each

**1. DNS-01 self-check must not use the cluster resolver.**
cert-manager polls authoritative nameservers for its `_acme-challenge` TXT record before
asking the CA to validate. In-cluster, `ad.ddupan.top` is routed straight to the Samba AD
DC (`../k3s/coredns-custom.yaml`), which is authoritative internally and knows nothing
about a TXT record written into the **public** Cloudflare zone — so the self-check spins
forever while the record is plainly there. Fixed in `values.yaml`:

```yaml
dns01RecursiveNameservers: "1.1.1.1:53,8.8.8.8:53"
dns01RecursiveNameserversOnly: true
```

**2. DNS-01, not HTTP-01, for Let's Encrypt here.** `ad.ddupan.top` resolves only on the
LAN, so LE cannot reach the host to validate. DNS-01 needs no inbound reachability and is
the only challenge that can issue a wildcard.

## Deploy

### Flux 接管

release 由 Flux HelmRelease 管理，chart 版本以 `helmrelease.yaml` 为准。接管时先以
暂停状态登记，确认 chart artifact Ready、Helm revision 未变且 workload Pod 均未被替换，
再通过独立 PR 解除暂停。

Issuer 与 Certificate 清单随本目录的 Kustomization 由 Flux 管理；现有 Cloudflare
token Secret 只被引用，本次接管不改变其所有权。删除保护期间保持 `prune: false`，且
CRD 同时启用 chart 的 `crds.keep` 与 Flux Helm action 的 `CreateReplace`。

Cloudflare token 平时由 ESO 从 Bao `kv/k8s/cert-manager-cloudflare` 同步（`external-secret.yaml`），
下面的 `secret.yaml` 只在 Bao 不可用时使用。

以下命令保留为 break-glass 手工恢复流程；正常变更应提交 Git。命令以仓库根为 cwd：

```bash
helm repo add jetstack https://charts.jetstack.io && helm repo update jetstack
# <version> 取 helmrelease.yaml 的 spec.chart.spec.version
helm upgrade --install cert-manager jetstack/cert-manager --version <version> \
  -n cert-manager --create-namespace -f platform/cert-manager/values.yaml

cp platform/cert-manager/secret.example.yaml platform/cert-manager/secret.yaml   # then fill in the token
kubectl apply -f platform/cert-manager/secret.yaml
kubectl apply -f platform/cert-manager/clusterissuer-letsencrypt.yaml \
               -f platform/cert-manager/clusterissuer-bao-acme.yaml
kubectl apply -f platform/cert-manager/certificate-wildcard-ad.yaml
```

The Cloudflare token is the same one `cloudflared/terraform` uses. Extract it with:

```bash
sed -nE 's/^[[:space:]]*cloudflare_api_token[[:space:]]*=[[:space:]]*"([^"]*)".*/\1/p' \
  cloudflared/terraform/terraform.tfvars
```

> A naive `cut -d= -f2` also swallows the trailing comment on that line and yields a
> 126-character "token" that fails with `Invalid format for Authorization header`.

The Secret must be in the **cert-manager** namespace — a ClusterIssuer resolves solver
Secret refs where cert-manager runs, not where the Certificate lives.

## ⚠ Token scope

That token carries **Account·Cloudflare Tunnel:Edit** as well as Zone·DNS:Edit, so
anything able to read the Secret could rewrite tunnel routing, not just DNS. Reusing it
was a deliberate call to avoid blocking; minting a token scoped to Zone·DNS:Edit on
`ddupan.top` and swapping it in is a clean, self-contained follow-up.

## Verify

```bash
kubectl get clusterissuer                                   # both Ready=True
kubectl -n envoy-gateway-system get certificate              # wildcard Ready=True
kubectl -n envoy-gateway-system get order,challenge          # empty once issued

kubectl -n envoy-gateway-system get secret wildcard-ad-ddupan-top-tls \
  -o jsonpath='{.data.tls\.crt}' | base64 -d | openssl x509 -noout -subject -issuer -enddate
```

Renewal is automatic at 30 days remaining (`renewBefore: 720h`), a deliberately wide
window so a flaky WAN has many chances to retry.

## Using the internal CA instead

Point a Certificate at `bao-acme` when CT-log exposure or WAN dependence matters:

```yaml
issuerRef:
  name: bao-acme
  kind: ClusterIssuer
```

`values.yaml` 必须保持 `config.gatewayAPI.enabled: true`。`bao-acme` 的 HTTP-01
solver 通过共享 Gateway 创建临时 HTTPRoute；关闭该项不会让 ClusterIssuer 变为
NotReady，而是会让每个 Challenge 卡在 `gateway api is not enabled`。

Issuance is capped by `default_directory_policy = role:bao-server`
(`../../infrastructure/openbao/terraform/pki.tf`), which permits `ad.ddupan.top` subdomains only. Clients
need the internal CA in their trust store — already true for the PVE nodes, the DC and
iam-login, generally **not** for a browser.
