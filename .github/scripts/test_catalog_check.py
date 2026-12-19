#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.12"
# dependencies = ["PyYAML==6.0.3"]
# ///
"""catalog_check.py 的回归测试：经命令行跑，只断言退出码和输出。"""
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).with_name('catalog_check.py')

COMPONENT = """apiVersion: backstage.io/v1alpha1
kind: Component
metadata:
  name: {name}
spec:
  type: service
  owner: user:default/someone
  lifecycle: production
  system: {system}
  dependsOn: [{deps}]
"""
SYSTEM = """apiVersion: backstage.io/v1alpha1
kind: System
metadata:
  name: core
spec:
  owner: group:default/admins
"""


def run(local: str, external: dict[str, str]) -> subprocess.CompletedProcess:
    with tempfile.TemporaryDirectory() as d:
        lp = Path(d, 'local.yaml')
        lp.write_text(local)
        ext = []
        for name, text in external.items():
            p = Path(d, name)
            p.write_text(text)
            ext.append(str(p))
        return subprocess.run([sys.executable, str(SCRIPT), '--local', str(lp), '--external', *ext],
                              capture_output=True, text=True)


class CatalogCheck(unittest.TestCase):
    def test_valid_with_cross_repo_reference(self):
        local = COMPONENT.format(name='app', system='core', deps='api:other-api, component:lib') + '---\n' + SYSTEM
        other = COMPONENT.format(name='lib', system='core', deps='') + """---
apiVersion: backstage.io/v1alpha1
kind: API
metadata:
  name: other-api
spec:
  type: openapi
  owner: user:default/someone
  lifecycle: production
  definition: '{}'
"""
        r = run(local, {'other': other})
        self.assertEqual(r.returncode, 0, r.stdout)

    def test_missing_reference_fails(self):
        r = run(COMPONENT.format(name='app', system='nope', deps='component:ghost') + '---\n' + SYSTEM, {})
        self.assertEqual(r.returncode, 1)
        self.assertIn("spec.system 'nope' does not exist", r.stdout)
        self.assertIn("spec.dependsOn 'component:ghost' does not exist", r.stdout)

    def test_missing_field_and_bad_lifecycle_fail(self):
        local = SYSTEM + '---\n' + COMPONENT.format(name='app', system='core', deps='').replace(
            '  type: service\n', '').replace('production', 'prod')
        r = run(local, {})
        self.assertEqual(r.returncode, 1)
        self.assertIn('spec.type is required', r.stdout)
        self.assertIn("spec.lifecycle 'prod'", r.stdout)

    def test_duplicate_in_other_repo_is_a_warning(self):
        local = COMPONENT.format(name='app', system='core', deps='') + '---\n' + SYSTEM
        r = run(local, {'other': COMPONENT.format(name='app', system='core', deps='')})
        self.assertEqual(r.returncode, 0, 'duplicate seen first locally is reported on the other repo only')
        self.assertIn('::warning::other: component:default/app is also defined in catalog-info.yaml', r.stdout)

    def test_errors_in_other_repos_are_warnings(self):
        local = COMPONENT.format(name='app', system='core', deps='') + '---\n' + SYSTEM
        r = run(local, {'other': COMPONENT.format(name='x', system='missing', deps='')})
        self.assertEqual(r.returncode, 0, r.stdout)
        self.assertIn('::warning::other', r.stdout)


if __name__ == '__main__':
    unittest.main()
