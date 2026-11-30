# pve_floppy — floppy drives for retro guests

**PVE has no floppy drive**, in the UI *or* the config schema, and `-nodefaults` means QEMU
does not create one either. Retro guests get it through the `args` field:

```bash
qm set <vmid> -args "-drive if=floppy,format=raw,file=/mnt/pve/laptop/template/iso/<x>.img"
```

- `args` is appended last, so a trailing `-boot order=a` there also overrides PVE's own `-boot`
  if you need to boot the floppy.
- Changing `args` needs a **power cycle** (`qm reboot` is not enough). Swapping the *medium*
  afterwards does not: `echo "change floppy0 /path/y.img" | qm monitor <vmid>` (`eject floppy0`
  first if you want to write the image from the host). Do not edit the image underneath a
  running guest.

This role puts a small web UI for exactly this on **pve1**
(`https://pve1.ad.ddupan.top:8088` — by hostname, the cert has no IP SAN). One instance covers
the cluster because `pvesh` proxies to whichever node owns the VM.

- It shells out as root rather than using an API token on purpose: **`args` is root@pam-only** —
  the check is a literal `$authuser eq 'root@pam'` and a token's authuser is `root@pam!name`, so
  no token, however privileged, can set it.
- Login is delegated to PVE's `/access/ticket` (via pvedaemon on `127.0.0.1:85`, so no password
  ever lands in a process argv), which means **PAM and AD-over-LDAPS both work with no PAM or
  LDAP code in the app** — plus a `Sys.Modify` on `/` check, because authenticating only proves
  who you are and this app points VMs at host files.
