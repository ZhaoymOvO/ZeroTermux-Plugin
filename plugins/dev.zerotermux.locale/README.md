# System language (dev.zerotermux.locale)

Sets the system language inside a Linux environment: installs the locale
data for the language you pick and makes it the default for new terminals.

## What it does

- Environment details shows one **System language** row with the current
  language below its name; tapping it opens a picker with the languages the
  plugin supports, each labelled in its own language. The current language
  is preselected; when none is set yet, nothing is selected and **Apply**
  stays unavailable until you pick one.
- After you confirm, the plugin runs in the background: it installs the
  language data with the distribution's package manager, regenerates the
  locale, writes the distribution's locale configuration file and a
  `/etc/profile.d/` snippet, then reports progress. The new language takes
  effect in terminals opened afterwards; already-running sessions keep
  their environment.

## Supported languages

The list lives in `data/locales.txt`, one locale per line:

```
<locale name>|<name in its own language>|<dnf langpack suffix>
```

It covers the app's six interface languages (English, Simplified and
Traditional Chinese, French, Indonesian, Japanese, Korean) plus common
others: German, Spanish, Portuguese (Brazil), Russian, Italian, Dutch,
Polish, Turkish, Vietnamese, Thai, Ukrainian, Arabic and Hindi. To add a
language, append a line — every distribution's locale tooling accepts any
locale name glibc knows.

## Supported distributions

| Family | Distributions | What the script does |
| --- | --- | --- |
| apt | Debian, Ubuntu, Kali (and derivatives) | installs `locales` if missing, uncomments the locale in `/etc/locale.gen`, runs `locale-gen`, writes `LANG=` to `/etc/locale.conf` and `/etc/default/locale` |
| dnf | Fedora, Rocky Linux, openEuler | installs `glibc-langpack-<suffix>`, writes `LANG=` to `/etc/locale.conf` |
| pacman | Arch Linux, Arch Linux ARM | uncomments the locale in `/etc/locale.gen`, runs `locale-gen`, writes `LANG=` to `/etc/locale.conf` |
| zypper | openSUSE | installs `glibc-locale`, writes `LANG=` to `/etc/sysconfig/language` and `/etc/locale.conf` |
| xbps | Void Linux | installs `glibc-locales`, enables the locale in `/etc/default/libc-locales`, runs `xbps-reconfigure -f glibc-locales` to rebuild the locale archive, writes `LANG=` to `/etc/locale.conf` |
| apk | Alpine Linux | installs `musl-locales`, writes `LANG=` to `/etc/locale.conf` |

On every distribution the plugin also writes
`/etc/profile.d/zerotermux-locale.sh` exporting `LANG`; terminal sessions
are login shells, so this is what makes the language apply to new
sessions regardless of the distribution's own locale plumbing.

## Where it does not appear

- **Termux** and **chroot-ng** environments: `requires.root` hides the
  plugin where `environment.root` is false. Termux runs on Android's C
  library, which has no locale mechanism to configure; chroot-ng has no
  root, so package installs and system files cannot be changed reliably.
- The manifest `environments` list covers the download catalog's rootfs
  distributions only.

## Files changed

- `/etc/locale.gen` (apt, pacman) — the chosen locale uncommented
- `/etc/default/libc-locales` (Void Linux) — the chosen locale uncommented
- `/etc/locale.conf`, `/etc/default/locale` — `LANG=<locale>`
- `/etc/sysconfig/language` (openSUSE) — `LANG=<locale>`
- `/etc/profile.d/zerotermux-locale.sh` — `export LANG=<locale>`
- package database — the language package listed above

## Reverting

Pick another language in the panel, or restore by hand: delete
`/etc/profile.d/zerotermux-locale.sh`, remove the `LANG=` line from the
locale configuration file, and re-comment the locale in `/etc/locale.gen`
then run `locale-gen` again (apt/pacman). Installed language packages can
stay; they only add data.

Before the first change the plugin copies the files it may touch into
`$ZT_PLUGIN_DATA/backup/`; a failed switch restores them automatically and
removes files the plugin created where nothing existed before.

## Manual testing

```sh
export ZT_PROTOCOL=2 ZT_KIND=panel.load ZT_LOCALE=en \
  ZT_OS_ID=debian ZT_OS_ID_LIKE= ZT_OS_VERSION_ID=13 \
  ZT_RUNTIME=proot ZT_ROOT=1 \
  ZT_PLUGIN_DIR=/opt/zerotermux/plugins/dev.zerotermux.locale \
  ZT_PLUGIN_DATA=/var/lib/zerotermux/plugins/dev.zerotermux.locale \
  ZT_PLUGIN_LIB=/opt/zerotermux/lib/zt.sh
sh "$ZT_PLUGIN_DIR/scripts/language.sh" < /dev/null
```

`panel.submit` additionally needs `ZT_VALUE_language=<locale>`; `info`
uses `scripts/language-info.sh`.

## Icon

`icon.svg` is the "language" icon of Material Icons by Google, licensed under
the Apache License 2.0.
