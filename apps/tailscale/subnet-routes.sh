#!/usr/bin/env bash
# WHY the laptop rather than VyOS or a PVE node: it learns everything behind VyOS by BGP as
# ordinary kernel routes, so no extra tailnet node is needed.
#
# 10.60.0.0/14 is one summary, not the /24s: per-subnet routes had to be added here by hand
# and the VIP pools were forgotten for weeks; anything carved from the /14 is covered.
# retronet is included on purpose (the alternative is a second VPN or a jump box); it is a
# quarantine network as seen from the LAN, not from the tailnet.
#
# 10.60.0.0/14 is LEARNED BY BGP via the IX (VyOS's summary, next hop VyOS),
# not configured here — check with `ip route show proto bgp`. If VyOS stops
# advertising it this script still reports success while the route blackholes,
# so verify the kernel table too.
#
# ⚠️ Advertising is only half the job. A newly advertised route arrives
# UNAPPROVED and carries no traffic until it is enabled in the admin console
# (Machines -> laptop -> Edit route settings) or matched by an `autoApprovers`
# entry in the tailnet policy file. Approval state is not visible in
# `tailscale debug prefs` — that only shows what was offered. Check what was
# accepted:
#     sudo tailscale debug netmap | jq '.SelfNode.AllowedIPs'
# An advertised-but-unapproved route is simply absent from that list.
#
# Re-running is safe: --advertise-routes replaces the whole list, so this file
# is the complete set, not an increment.
set -euo pipefail

sudo tailscale set --advertise-routes=192.168.10.0/24,10.60.0.0/14

sudo tailscale debug netmap | jq -r '"approved: " + (.SelfNode.AllowedIPs | join(", "))'
