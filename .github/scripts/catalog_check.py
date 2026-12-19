#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.12"
# dependencies = ["PyYAML==6.0.3"]
# ///
"""校验本仓库的 catalog-info.yaml：必填字段、名字格式、重名，以及 system / dependsOn / providesApis 等引用的实体存在。

被引用的实体可能定义在 ddupan 组织的其他仓库里（例如 iam-login 仓库的 api:iam-management），所以默认从 GitHub
读取组织里每个仓库根目录的 catalog-info.yaml，与 Backstage 的 GitHub 发现范围一致；--external 改为读本地文件（测试用）。
User / Group 由 Backstage 从 AD 同步，不在任何 catalog-info.yaml 里，这里不检查它们是否存在。
其他仓库自己的错误只打印为 warning，不让本仓库的 CI 失败。退出码非 0 即本仓库有错误。
"""
import argparse
import json
import os
import re
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

import yaml

REPO = Path(__file__).resolve().parents[2]
LOCAL = REPO / 'catalog-info.yaml'
ORG = 'ddupan'
SELF = 'homelab-infra'

NAME = re.compile(r'^[A-Za-z0-9]([A-Za-z0-9._-]{0,61}[A-Za-z0-9])?$')
LIFECYCLES = {'experimental', 'production', 'deprecated'}
REQUIRED = {
    'Component': ('type', 'owner', 'lifecycle'),
    'API': ('type', 'owner', 'lifecycle', 'definition'),
    'Resource': ('type', 'owner'),
    'System': ('owner',),
    'Domain': ('owner',),
    'Location': (),
}
# spec field -> default kind of its references (Backstage catalog-model conventions).
REFS = {
    'system': 'system',
    'domain': 'domain',
    'subcomponentOf': 'component',
    'dependsOn': None,
    'dependencyOf': None,
    'providesApis': 'api',
    'consumesApis': 'api',
}
EXTERNAL_KINDS = {'user', 'group'}


def ref_key(ref: str, default_kind: str | None) -> str | None:
    kind, sep, rest = ref.partition(':')
    if not sep:
        kind, rest = default_kind, ref
    if kind is None:
        return None
    ns, sep, name = rest.partition('/')
    if not sep:
        ns, name = 'default', rest
    return f'{kind.lower()}:{ns.lower()}/{name.lower()}'


def entity_key(e: dict) -> str:
    m = e.get('metadata') or {}
    return f"{str(e.get('kind', '')).lower()}:{str(m.get('namespace', 'default')).lower()}/{str(m.get('name', '')).lower()}"


def http_get(url: str, token: str | None) -> bytes | None:
    headers = {'User-Agent': 'catalog-check'}
    if token:
        headers['Authorization'] = f'Bearer {token}'
    for attempt in range(4):
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers=headers), timeout=30) as resp:
                return resp.read()
        except urllib.error.HTTPError as err:
            if err.code == 404:
                return None
            if attempt == 3:
                raise
        except OSError:
            if attempt == 3:
                raise
        time.sleep(2 ** attempt)
    return None


def fetch_org(token: str | None) -> dict[str, str]:
    repos, page = [], 1
    while True:
        body = http_get(f'https://api.github.com/orgs/{ORG}/repos?per_page=100&page={page}', token)
        batch = json.loads(body or b'[]')
        if not batch:
            break
        repos += [r for r in batch if not r['archived'] and r['name'] != SELF]
        page += 1
    files = {}
    for r in repos:
        body = http_get(f"https://raw.githubusercontent.com/{ORG}/{r['name']}/{r['default_branch']}/catalog-info.yaml", token)
        if body is not None:
            files[r['name']] = body.decode()
    return files


def load(source: str, text: str) -> tuple[list[dict], list[str]]:
    try:
        docs = [d for d in yaml.safe_load_all(text) if d is not None]
    except yaml.YAMLError as err:
        return [], [f'{source}: YAML: {err}']
    bad = [f'{source}: document {i + 1} is not a mapping' for i, d in enumerate(docs) if not isinstance(d, dict)]
    return [d for d in docs if isinstance(d, dict)], bad


def check_shape(source: str, e: dict) -> list[str]:
    errs = []
    kind = e.get('kind')
    m = e.get('metadata') or {}
    name = m.get('name')
    where = f'{source}: {kind}/{name}'
    if str(e.get('apiVersion', '')).partition('/')[0] != 'backstage.io':
        errs.append(f'{where}: apiVersion must be backstage.io/*')
    if kind not in REQUIRED:
        errs.append(f'{where}: unknown kind {kind!r}')
        return errs
    if not isinstance(name, str) or not NAME.match(name):
        errs.append(f'{where}: metadata.name must match {NAME.pattern}')
    spec = e.get('spec') or {}
    for field in REQUIRED[kind]:
        if not spec.get(field):
            errs.append(f'{where}: spec.{field} is required')
    if kind in ('Component', 'API') and spec.get('lifecycle') and spec['lifecycle'] not in LIFECYCLES:
        errs.append(f"{where}: spec.lifecycle {spec['lifecycle']!r} not in {sorted(LIFECYCLES)}")
    return errs


def check_refs(source: str, e: dict, known: set[str]) -> list[str]:
    errs = []
    spec = e.get('spec') or {}
    where = f"{source}: {e.get('kind')}/{(e.get('metadata') or {}).get('name')}"
    for field, default_kind in REFS.items():
        value = spec.get(field)
        for ref in ([value] if isinstance(value, str) else value or []):
            key = ref_key(str(ref), default_kind)
            if key is None:
                errs.append(f'{where}: spec.{field} {ref!r} needs an explicit kind')
            elif key.split(':')[0] not in EXTERNAL_KINDS and key not in known:
                errs.append(f'{where}: spec.{field} {ref!r} does not exist')
    return errs


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument('--local', type=Path, default=LOCAL, help='this repository\'s catalog file')
    ap.add_argument('--external', nargs='*', type=Path,
                    help='catalog files standing in for the other repositories (default: fetch from GitHub)')
    args = ap.parse_args()

    if args.external is None:
        others = fetch_org(os.environ.get('GITHUB_TOKEN'))
    else:
        others = {p.name: p.read_text() for p in args.external}

    errors, warnings = [], []
    local, bad = load('catalog-info.yaml', args.local.read_text())
    errors += bad
    external: list[tuple[str, dict]] = []
    for repo, text in sorted(others.items()):
        docs, bad = load(repo, text)
        warnings += bad
        external += [(repo, d) for d in docs]

    seen: dict[str, str] = {}
    for source, e, sink in [('catalog-info.yaml', d, errors) for d in local] + [(r, d, warnings) for r, d in external]:
        sink += check_shape(source, e)
        key = entity_key(e)
        if key in seen:
            sink.append(f'{source}: {key} is also defined in {seen[key]}')
        seen.setdefault(key, source)

    known = set(seen)
    for d in local:
        errors += check_refs('catalog-info.yaml', d, known)
    for repo, d in external:
        warnings += check_refs(repo, d, known)

    for w in warnings:
        print(f'::warning::{w}')
    for e in errors:
        print(f'::error file=catalog-info.yaml::{e}')
    print(f'{len(local)} local entities, {len(external)} from {len(others)} other repositories; '
          f'{len(errors)} errors, {len(warnings)} warnings')
    return 1 if errors else 0


if __name__ == '__main__':
    sys.exit(main())
