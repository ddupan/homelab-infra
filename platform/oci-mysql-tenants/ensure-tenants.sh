#!/bin/sh
# 幂等：建库、建用户、把密码和连接上限对齐到 OCI Vault 里的值、授权本库。
set -eu
umask 077
{
  echo '[client]'
  echo 'host=10.0.0.136'
  echo "user=$(cat /secrets/admin-username)"
  echo "password=$(cat /secrets/admin-password)"
  echo 'connect-timeout=15'
} > /tmp/admin.cnf
grep -v '^#' /config/tenants | while read -r tenant maxconn; do
  [ -n "$tenant" ] || continue
  password=$(cat "/secrets/$tenant")
  # 名字和密码直接拼进 SQL，只允许不需要转义的字符（mysql.tf 的密码只用字母数字和 `_`）。
  case "$tenant$password$maxconn" in *[!A-Za-z0-9_]*) echo "$tenant: unexpected characters" >&2; exit 1 ;; esac
  mysql --defaults-extra-file=/tmp/admin.cnf <<SQL
CREATE DATABASE IF NOT EXISTS \`$tenant\`;
CREATE USER IF NOT EXISTS '$tenant'@'%' IDENTIFIED BY '$password';
ALTER USER '$tenant'@'%' IDENTIFIED BY '$password' WITH MAX_USER_CONNECTIONS $maxconn;
GRANT ALL PRIVILEGES ON \`$tenant\`.* TO '$tenant'@'%';
SQL
  echo "$tenant: ok"
done
