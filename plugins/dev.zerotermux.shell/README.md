# Default shell (dev.zerotermux.shell)

Chooses the shell new terminal sessions start with — the same choice the
built-in "Default shell" dialog offers, working like `chsh` inside the
environment.

## What it does

- Terminal → **More** → **Default shell** opens a panel listing the
  shells the environment offers. The shell new sessions currently start
  with is preselected.
- After you save, the choice applies to sessions opened afterwards;
  sessions already running keep their shell.
- Rootfs environments (PRoot, chroot-ng, chroot) store the choice in the
  session user's login-shell field of `/etc/passwd`. The Termux
  environment stores it as the `~/.termux/shell` symlink, the way
  termux-tools' `chsh -s` writes it.
- The list comes from the environment itself: executable entries of
  `/etc/shells` for rootfs environments (deduplicated by the file they
  resolve to, so `/bin/bash` and `/usr/bin/bash` on merged-`/usr` systems
  appear once), and the executable candidates in `$PREFIX/bin` for Termux.
- The write is atomic: rootfs environments get a sibling temporary file
  renamed over `/etc/passwd` with the original permission bits; the
  Termux environment gets a temporary symlink renamed over
  `~/.termux/shell`.

## Files changed

- `/etc/passwd` — only the session user's seventh field, on rootfs
  environments
- `~/.termux/shell` — replaced by a symlink to the chosen shell, on the
  Termux environment

Before each change the plugin copies the original into
`$ZT_PLUGIN_DATA/backup/<environment id>/` — one slot per environment, so a
backup can never be restored into a different environment — and restores it
automatically if the write or the verification fails.

## Reverting

Pick another shell in the panel, or restore by hand from
`$ZT_PLUGIN_DATA/backup/<environment id>/`: `passwd` holds the
`/etc/passwd` copy for rootfs environments; `termux/shell` (or the
`termux/shell.absent` marker) holds the previous `~/.termux/shell` state
for the Termux environment. Deleting `~/.termux/shell` on Termux returns
sessions to the default shell.

## Limitations

- PRoot environments with fake root off run sessions as the app's own
  uid, which stock `/etc/passwd` files have no entry for; saving fails
  there the same way the built-in dialog fails.
- Rootfs files that are root-owned and not writable by the plugin's
  process cannot be written; the save fails with a message instead
  of changing anything.

## Manual testing

```sh
export ZT_PROTOCOL=2 ZT_KIND=panel.load ZT_LOCALE=en \
  ZT_OS_ID=debian ZT_OS_ID_LIKE=debian ZT_OS_VERSION_ID=13 \
  ZT_RUNTIME=proot ZT_ROOT=1 \
  ZT_PLUGIN_DIR=/opt/zerotermux/plugins/dev.zerotermux.shell \
  ZT_PLUGIN_DATA=/var/lib/zerotermux/plugins/dev.zerotermux.shell \
  ZT_PLUGIN_LIB=/opt/zerotermux/lib/zt.sh
sh "$ZT_PLUGIN_DIR/scripts/shell.sh" < /dev/null
```

`panel.submit` additionally needs `ZT_VALUE_shell=<shell path>` (a `value`
from the `options` answer of `panel.load`); `ZT_RUNTIME=termux` selects
the Termux code path.
