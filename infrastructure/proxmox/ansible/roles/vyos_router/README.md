# vyos_router — the only CLI-config writer for vyos-rtr

VyOS is driven over `ansible.netcommon.network_cli`, not ssh/python — the box has no Python
interpreter. Prefer `vyos_config` with explicit `set` lines over the collection's resource
modules, which lag upstream syntax.

This role is vyos-rtr's **one** CLI-config writer (`infrastructure/oci` only reads wg42's public
key). It runs `vyos_config match: enforce` against the running config cut down to
`vyos_owned_paths`, so under an owned path the template is the whole truth: removing a line
deletes it from the router, and changing a multi-value node (`name-server`, `wins-server`)
replaces the old value. Consequences:

- Never add a second writer: anything it sets under an owned path is **deleted** next run.
- Never widen `vyos_owned_paths` over something the box makes itself (wg42's `private-key`,
  `system login`, `hw-id`) — deleting the private key drops the tunnel.
- Always `--check` first and read the `delete` lines.
- A plain set-lines `vyos_config` (no enforce) cannot change a multi-value node at all — `set`
  appends, and the old value stays live.

⚠ `cli-shell-api showConfig --show-active-only --show-cfg1 load-balancing` 在现场并未限定为
LB 子树，而是输出完整配置（含密钥）。不要把尾随节点名当作过滤条件；先在路由器端严格提取所需
配置段，再返回输出，不将完整配置送入工具日志。
