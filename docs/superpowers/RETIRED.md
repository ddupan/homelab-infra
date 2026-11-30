# docs/superpowers — RETIRED 2026-07-28

The `plans/` + `specs/` workflow is no longer used. Its one piece of work
shipped, so nothing here is pending — and that CNPG cluster was itself retired on
2026-10-13 (see [archive/cnpg-shared-postgresql/RETIRED.md](https://github.com/ddupan/homelab-infra/tree/02692e9/archive/cnpg-shared-postgresql/RETIRED.md)).

**What it covered:** the 2026-04-18 migration of shared PostgreSQL to
CloudNativePG on OpenEBS ZFS —
`specs/2026-04-18-postgresql-cnpg-zfs-migration-design.md` (design) and
`plans/2026-04-18-postgresql-cnpg-zfs-migration.md` (task-by-task plan).

**Outcome: shipped** (as observed on 2026-07-28). `kubectl get cluster -n shared-db` showed
`shared-postgresql`, 1 instance, *"Cluster in healthy state"*, 101 days old, with
`shared-postgresql-1` Running. The manifests now live in
[archive/cnpg-shared-postgresql/](https://github.com/ddupan/homelab-infra/tree/02692e9/archive/cnpg-shared-postgresql) (`cloudnativepg-cluster.yaml`,
`shared-postgresql-service.yaml`, `serviceaccount.yaml`), and the dump/restore
/cutover/rollback runbook is [archive/cnpg-shared-postgresql/migration.md](https://github.com/ddupan/homelab-infra/tree/02692e9/archive/cnpg-shared-postgresql/migration.md).

**Why retired:** the format carried agent-workflow scaffolding ("REQUIRED
SUB-SKILL", checkbox task lists) that only ever suited one migration. Design
documents now live directly in `docs/` — see `../cicd.md` — and the split that
matters is:

- `CHANGELOG.md` — frozen historical snapshot; Git commits and PRs now record changes
- `CLAUDE.md` — traps and procedures, for agents
- `docs/*.md` — design docs for work not yet built
- `<service>/README.md` — how a service actually works

The two files are kept for the migration rationale, which is still the best
record of why CNPG and ZFS were chosen. Nothing reads them automatically.
