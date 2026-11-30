#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.12"
# dependencies = ["PyYAML==6.0.3"]
# ///
"""检查每个 Terraform root 都在 terraform.yml 的 TF_ROOTS 或 TF_ROOTS_EXCLUDED 里。

root = 有 backend 或 provider 块的目录；module 两者都不写，不算。退出码非 0 即有遗漏或失效条目。
"""
import re
import subprocess
import sys
from pathlib import Path

import yaml

REPO = Path(__file__).resolve().parents[2]
WORKFLOW = REPO / '.github/workflows/terraform.yml'
ROOT_BLOCK = re.compile(r'^\s*(backend|provider)\s+"', re.M)


def roots() -> set[str]:
    # 与 terraform.yml 的 fmt/validate 一样只看已跟踪文件，本地的 .terraform/ 不算。
    files = subprocess.run(['git', 'ls-files', '*.tf'], cwd=REPO, check=True,
                           capture_output=True, text=True).stdout.split()
    return {str(Path(f).parent) for f in files if ROOT_BLOCK.search((REPO / f).read_text())}


def main() -> int:
    env = yaml.safe_load(WORKFLOW.read_text())['env']
    wired = env['TF_ROOTS'].split()
    excluded, errors = {}, []
    for line in env.get('TF_ROOTS_EXCLUDED', '').splitlines():
        root, _, reason = line.strip().partition(' ')
        if not root:
            continue
        if not reason.strip():
            errors.append(f'{root}: TF_ROOTS_EXCLUDED 条目缺少原因')
        excluded[root] = reason
    found = roots()
    for r in sorted(found - set(wired) - excluded.keys()):
        errors.append(f'{r}: 未列入，加进 TF_ROOTS，或在 TF_ROOTS_EXCLUDED 写明原因')
    for r in sorted(set(wired) & excluded.keys()):
        errors.append(f'{r}: 同时在 TF_ROOTS 和 TF_ROOTS_EXCLUDED')
    for r in sorted((set(wired) | excluded.keys()) - found):
        errors.append(f'{r}: 列在 terraform.yml 但不是 root（已删除或改名？）')
    for e in errors:
        print(f'::error file=.github/workflows/terraform.yml::{e}')
    if not errors:
        print(f'{len(found)} 个 root：{len(wired)} 个接入，{len(excluded)} 个排除')
    return 1 if errors else 0


if __name__ == '__main__':
    sys.exit(main())
