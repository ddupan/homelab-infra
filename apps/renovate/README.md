# Renovate

Self-hosted Renovate against Gitea as the restricted user `renovate-bot`, run hourly (`:17`) as a
CronJob in the OCI k0s cluster. Global config: `config.js`; per-repo rules: each repo's `renovate.json`
(repos without one get an onboarding PR first). Repositories on GitHub are not handled here.

History: a CronJob on the laptop k3s until memory pressure moved it to oci-arm (#642, systemd timer +
`docker run`), then here when oci-arm was retired.

**Credentials**: ESO reads `kv/k8s/renovate` from Bao through the `openbao` ClusterSecretStore
(policy `infrastructure/openbao/terraform/policies/oci-external-secrets.hcl`). If Bao or the WAN is
down, the Secret already synced keeps working.

**Scope = renovate-bot's collaborator list.** A restricted Gitea user sees only repos it was
explicitly added to, so adding/removing a repo is a collaborator change in Gitea, not a
config change.

PRs are never auto-merged: IaC goes through review like any other change, and every PR
costs a CI run (hence `prHourlyLimit`/`prConcurrentLimit`).

## Bootstrap (once)

```bash
# 1. Account. Password login is disabled site-wide, so the random password is never used.
kubectl -n gitea exec deploy/gitea -- gitea admin user create \
  --username renovate-bot --fullname 'Renovate Bot' \
  --email renovate-bot@users.noreply.ddupan.top \
  --random-password --random-password-length 40 --must-change-password=false --restricted >/dev/null

# 2. Token straight into Bao — never echoed. Scopes per Renovate's Gitea platform docs.
#    pipefail: without it a failed generate still writes an EMPTY token to Bao.
set -o pipefail
kubectl -n gitea exec deploy/gitea -- gitea admin user generate-access-token \
  --username renovate-bot --token-name renovate --raw \
  --scopes write:repository,write:issue,read:user,read:organization \
  | tr -d '\n' | bao kv put kv/k8s/renovate token=-   # --raw ends with a newline; `token=-` would keep it

# 3. Scope: write collaborator on each repo it should manage.
for r in gitea-dynamic-runner helm-charts-hardened; do
  tea api -X PUT "/repos/panxiao81/$r/collaborators/renovate-bot" -d '{"permission":"write"}'
done

# 4. GitHub read-only token (fine-grained, public repos, no permissions), typed not echoed:
read -rsp 'GitHub token: ' t && [ -n "$t" ] && printf %s "$t" | bao kv patch kv/k8s/renovate github_com_token=-
```

Run now instead of waiting for `:17`:
`kubectl -n renovate create job --from=cronjob/renovate renovate-manual-$(date +%s)`.
`concurrencyPolicy: Forbid` only guards scheduled runs, so do not start one while another is running.
Logs: `kubectl -n renovate logs job/<name>`.
