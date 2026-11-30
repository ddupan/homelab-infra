#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.11"
# dependencies = ["pymysql==1.1.2"]
# ///
"""在 laptop 上执行 k0sctl，凭据全部临时取：

1. SPIRE JWT → Bao（role local-development），读/生成 kv/infra/oci-k0s 的 kine 密码；
2. 用 MySQL.Free 管理员确保 kine 库和用户存在（幂等，每次都把密码对齐到 Bao）；
3. 签 15 分钟的 ai-agent SSH 证书，写 tmpfs 里的 ssh 配置给 k0sctl 的 openSSH；
4. 执行 k0sctl；apply 成功后把 admin kubeconfig 写回 kv/infra/oci-k0s。

密码、token、证书都不进 argv 和日志。用法：
    infrastructure/oci/k0s/run.py apply [--dry-run]
    infrastructure/oci/k0s/run.py <其他 k0sctl 子命令…>
"""
import json
import os
import secrets
import string
import subprocess
import sys
import tempfile
from pathlib import Path

import pymysql

HERE = Path(__file__).resolve().parent
BAO_ADDR = 'https://bao.lab.ddupan.top:8200'
SPIRE_SOCKET = '/run/spire/agent-sockets/spire-agent.sock'
KV_PATH = 'infra/oci-k0s'
MYSQL_HOST = '10.0.0.136'  # terraform output mysql_endpoint


def sh(args, env, **kw):
    return subprocess.run(args, env=env, check=True, capture_output=True, text=True, **kw).stdout


def bao_login(env):
    out = sh(['spire-agent', 'api', 'fetch', 'jwt', '-audience', 'openbao',
              '-socketPath', SPIRE_SOCKET, '-output', 'json'], env)
    blocks = json.loads(out)
    jwt = (blocks[0] if isinstance(blocks, list) else blocks)['svids'][0]['svid']
    # jwt 从 stdin 传，不进 argv。
    env['BAO_TOKEN'] = sh(['bao', 'write', '-field=token', 'auth/jwt-spire/login',
                           'role=local-development', 'jwt=-'], env, input=jwt).strip()


def kv_get(env, path):
    r = subprocess.run(['bao', 'kv', 'get', '-mount=kv', '-format=json', path],
                       env=env, capture_output=True, text=True)
    if r.returncode:
        return None, 0
    d = json.loads(r.stdout)['data']
    return d['data'], d['metadata']['version']


def kv_put(env, path, data, cas):
    # 整份写回（CAS 防并发覆盖），值走 stdin。
    sh(['bao', 'kv', 'put', '-mount=kv', f'-cas={cas}', path, '-'], env, input=json.dumps(data))


def policy_ok(p):
    # MySQL.Free 默认开 validate_password：要有大小写、数字和特殊字符。
    # 特殊字符只用 `_`：它在 kine 的 DSN 里不用转义，k0sctl 的 envsubst 也不会当成变量（`$` 会）。
    return (len(p) >= 12 and '_' in p and any(c.isdigit() for c in p)
            and any(c.islower() for c in p) and any(c.isupper() for c in p))


def new_password():
    alphabet = string.ascii_letters + string.digits
    while True:
        p = ''.join(secrets.choice(alphabet) for _ in range(30)) + '_' + secrets.choice(string.digits)
        if policy_ok(p):
            return p


def ensure_kine_db(admin_password, kine_password):
    # VCN 私网端点经 WireGuard 到达；OCI MySQL 的证书是自签的，没有可校验的 CA，只加密不验证。
    conn = pymysql.connect(host=MYSQL_HOST, user='admin', password=admin_password,
                           ssl={'check_hostname': False}, connect_timeout=15)
    with conn, conn.cursor() as c:
        c.execute('CREATE DATABASE IF NOT EXISTS kine')
        c.execute("CREATE USER IF NOT EXISTS 'kine'@'%%' IDENTIFIED BY %s", (kine_password,))
        c.execute("ALTER USER 'kine'@'%%' IDENTIFIED BY %s", (kine_password,))
        c.execute("GRANT ALL PRIVILEGES ON kine.* TO 'kine'@'%'")  # 无参数时 pymysql 不做 % 转义
        c.execute('SELECT @@max_connections')
        print(f'MySQL max_connections={c.fetchone()[0]}', file=sys.stderr)


def main():
    if len(sys.argv) < 2:
        raise SystemExit(__doc__)
    env = dict(os.environ, BAO_ADDR=BAO_ADDR)
    bao_login(env)
    try:
        data, version = kv_get(env, KV_PATH)
        data = data or {}
        if not policy_ok(data.get('kine_mysql_password', '')):
            data['kine_mysql_password'] = new_password()
            kv_put(env, KV_PATH, data, version)
            data, version = kv_get(env, KV_PATH)
        admin = sh(['bao', 'kv', 'get', '-mount=kv', '-field=mysql_admin_password',
                    'infra/terraform/oci'], env)
        ensure_kine_db(admin, data['kine_mysql_password'])

        with tempfile.TemporaryDirectory(dir=f'/run/user/{os.getuid()}') as tmp:
            key = Path(tmp, 'id')
            sh(['ssh-keygen', '-q', '-t', 'ed25519', '-N', '', '-f', str(key)], env)
            cert = sh(['bao', 'write', '-field=signed_key', 'ssh-client-signer/sign/ai-agent',
                       f'public_key=@{key}.pub', 'valid_principals=ubuntu', 'ttl=15m'], env)
            Path(f'{key}-cert.pub').write_text(cert)
            ssh_config = Path(tmp, 'ssh_config')
            # 只用这把临时证书：不碰人的 agent，也不让 ssh 去试别的 key。
            ssh_config.write_text(
                'Host *\n'
                '  User ubuntu\n'
                f'  IdentityFile {key}\n'
                f'  CertificateFile {key}-cert.pub\n'
                '  IdentitiesOnly yes\n'
                '  IdentityAgent none\n'
                f'  UserKnownHostsFile {HERE / "known_hosts"}\n'
                '  StrictHostKeyChecking accept-new\n'
                '  ConnectTimeout 20\n')
            run_env = dict(env, K0S_SSH_CONFIG=str(ssh_config),
                           KINE_MYSQL_PASSWORD=data['kine_mysql_password'])
            run_env.pop('BAO_TOKEN')
            rc = subprocess.run(['k0sctl', *sys.argv[1:], '--config', str(HERE / 'k0sctl.yaml')],
                                env=run_env).returncode
            if rc == 0 and sys.argv[1] == 'apply' and '--dry-run' not in sys.argv:
                kubeconfig = sh(['k0sctl', 'kubeconfig', '--config', str(HERE / 'k0sctl.yaml')], run_env)
                bao_login(env)  # apply 远超 5 分钟的 token 寿命
                data, version = kv_get(env, KV_PATH)
                if data.get('kubeconfig') != kubeconfig:
                    data['kubeconfig'] = kubeconfig
                    kv_put(env, KV_PATH, data, version)
                    print(f'admin kubeconfig 已写入 kv/{KV_PATH}', file=sys.stderr)
            raise SystemExit(rc)
    finally:
        subprocess.run(['bao', 'token', 'revoke', '-self'], env=env, capture_output=True)


if __name__ == '__main__':
    main()
