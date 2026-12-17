# Mirror switcher (dev.zerotermux.mirrors)

Chooses the package mirror for a Linux environment: lists the mirrors
the plugin knows, measures their response time and switches the
environment's package configuration to the mirror you pick.

## What it does

- Environment details shows one **Mirror switcher** row with the current
  mirror's localized name below its name; tapping it opens a page showing
  the current mirror, a **Use fastest mirror** button and the mirror list.
  The list opens immediately sorted by your region (inferred from locale
  and timezone), then streams measured latencies in batches and re-sorts
  within each region. Once every probe finishes, unreachable mirrors
  leave the list; the **Unreachable mirrors** row at the bottom opens a
  page that lists them as plain, non-selectable rows.
- Tap **Use fastest mirror** to switch to the lowest-latency reachable
  mirror after confirmation, or tap any row in the list and confirm.
- On Termux, official mirror groups (auto-rotating, recommended) appear
  at the top alongside individual mirrors.
- After you confirm, the plugin rewrites the distribution's package
  configuration, then refreshes the package index in the background and
  reports progress. The new mirror takes effect immediately for package
  operations.
- When measuring finishes and no mirror is reachable, the list reads
  **No reachable mirrors** and **Use fastest mirror** is hidden. Hiding the
  button needs ZeroTermux-Next 1.0.0-ep.3 or later; older versions keep
  showing it.
- The measurement sends one HTTP request per mirror (8 seconds timeout,
  4 seconds on Termux); a mirror already known to be unreachable cannot
  be picked.

## Mirror list

The lists live in `data/mirrors/<os>.txt`, one mirror per line:

```
<id>|<region>|<label>|<zh_label>|<key>=<value> ...
```

`<os>` is the os-release `ID`; environments whose `ID` has no file fall
back to each word of `ID_LIKE` (for example `archarm` uses `arch.txt`,
`opensuse-*` uses `opensuse.txt`, `rocky` uses `rocky.txt`). The script
resolves the file at run time from `ZT_OS_ID`/`ZT_OS_ID_LIKE`.

`<region>` uses a fixed vocabulary so the panel can group entries:
`global`, `asia`, `europe`, `north-america`, `south-america`, `africa`,
`oceania`. Transcontinental countries are assigned to their primary
continent (Russia and Turkey to `asia`). Entries are sorted by measured
latency, so no single region fills the first screen; mirrors located in
China are tagged `asia` like every other Asian mirror and never exceed
the average count of the other regions in the same file.

Keys depend on the package family:

| Family | Distributions | Key | Meaning |
| --- | --- | --- | --- |
| apt | Debian, Ubuntu, Kali | `repo=` | mirror base URL (`scheme://authority[/path]`); it replaces the one in every deb URI, the path is kept |
| pacman | Arch Linux ARM | `server=` | `Server =` template for `/etc/pacman.d/mirrorlist` (`$repo`/`$arch` kept literal) |
| apk | Alpine | `main=`/`community=` | repository URLs; `@V@` becomes the release directory (`v3.25`) |
| dnf | Fedora, Rocky, openEuler | `root=` | URL prefix swapped into `baseurl=`/`gpgkey=`; Fedora has a `metalink` entry and Rocky a `mirrorlist` entry that restore the stock configuration |
| zypper | openSUSE | `root=` | same prefix swap in zypper `.repo` files |
| xbps | Void | `root=` | URL prefix swapped into `repository=` lines |
| termux | Termux | `main=` | the deb line written to `sources.list`; mirrors come from `$PREFIX/etc/termux/mirrors/` at run time, not from a data file |

To add a mirror, append a line to the matching file — the script only
needs the keys its family uses.

## Mirror data provenance

Every data file is curated by hand from the distribution's official
mirror list; the plugin never fetches mirror data at run time. Each
file header records its source and fetch date (all lists fetched
2026-12-10):

| File | Official list |
| --- | --- |
| `debian.txt` | https://www.debian.org/mirror/list |
| `ubuntu.txt` | Ubuntu ports mirror list (Launchpad `ubuntu-ports/+archivemirrors`); only mirrors verified to serve `/ubuntu-ports` |
| `kali.txt` | https://www.kali.org/docs/community/kali-linux-mirrors/ |
| `alpine.txt` | https://dl-cdn.alpinelinux.org/alpine/MIRRORS.txt |
| `arch.txt` | https://archlinuxarm.org/mirrors/ plus verified `/archlinuxarm` carriers |
| `fedora.txt` | https://mirrors.fedoraproject.org metalink (`repo=fedora-45`, `arch=aarch64`, per-country queries) |
| `rocky.txt` | https://mirrors.rockylinux.org/mirrorlist (`arch=aarch64`, `repo=BaseOS-10.3`, per-country queries) |
| `opensuse.txt` | https://download-repositories.opensuse.org mirror lists for `/ports/aarch64/tumbleweed`; only mirrors verified to serve the aarch64 ports repositories |
| `openeuler.txt` | https://openeuler.org/api/mirrors/?mirrorstats=true (enabled https mirrors only) |
| `void.txt` | https://xmirror.voidlinux.org |

Notes on specific lists:

- `ubuntu.txt`: the official Ubuntu ports list is heavily China-based
  and the Launchpad mirror API was unreachable at fetch time, so the
  file keeps only mirrors verified to serve `/ubuntu-ports` over https.
- `opensuse.txt`: openSUSE on aarch64 uses the ports repositories,
  which only some mirrors carry; the file keeps only mirrors verified
  to serve `/ports/aarch64` over https.
- `openeuler.txt`: the official list is also China-heavy; China entries
  are capped so they do not exceed the average of the other regions.
- `arch.txt`: the official Arch Linux ARM list contains only geo
  subdomains of `mirror.archlinuxarm.org`, which serve http only (the
  https certificate does not match the name); the remaining entries are
  third-party carriers verified to serve `/archlinuxarm/aarch64`.
- `debian.txt`: the official `ftp.*.debian.org` country aliases serve
  http only and are kept as `http` entries; every other entry is https.

## Updating the mirror data

1. Run `python3 tools/update-mirrors.py [out-dir]` to download fresh
   copies of every official list (Debian, Ubuntu ports, Kali, Alpine,
   Arch Linux ARM, Fedora metalink per country, Rocky mirrorlist per
   country, openSUSE, openEuler, Void) into `mirrors-upstream/`.
2. For each distribution, pick mirrors that are usable (https preferred;
   the exceptions documented above), cover every region the official
   list has, and keep China-located entries at or below the average
   count of the other regions.
3. Verify each candidate serves its repository path (for example
   `https://<mirror>/debian/dists/<suite>/InRelease`,
   `.../ports/aarch64/tumbleweed/repo/oss/repodata/repomd.xml`) before
   adding it; drop mirrors that fail.
4. Update the fetch date in each file's header comment and in the
   provenance table above.

## Files changed

- Debian/Ubuntu/Kali: `/etc/apt/sources.list` and
  `/etc/apt/sources.list.d/*` — the mirror authority in every deb URI
- Arch: `/etc/pacman.d/mirrorlist` — rewritten with the chosen server
- Alpine: `/etc/apk/repositories` — rewritten with the mirror's
  `main`/`community` URLs
- Fedora/Rocky/openEuler: `.repo` files under `/etc/yum.repos.d`,
  `/etc/dnf/repos.d`, `/usr/share/dnf*/repos.d`, `/usr/lib*/dnf*/repos.d`
- openSUSE: `.repo` files under `/etc/zypp/repos.d`
- Void: `/etc/xbps.d/*-repository-*.conf` (copied from
  `/usr/share/xbps.d/` when absent)
- Termux: `$PREFIX/etc/termux/chosen_mirrors` symlink and the deb URIs in
  `$PREFIX/etc/apt/sources.list` rewritten to the mirror's `MAIN`
- package index — refreshed by the distribution's package manager

Before the first change the plugin copies the original files into
`$ZT_PLUGIN_DATA/backup/`; a failed switch restores them automatically.

## Reverting

Pick another mirror (the stock/official entry is always in the list), or
restore by hand from `$ZT_PLUGIN_DATA/backup/` — it holds a one-time
pristine copy of every file the plugin touches. For Termux, deleting
`$PREFIX/etc/termux/chosen_mirrors` restores the default mirror.

## Manual testing

```sh
export ZT_PROTOCOL=2 ZT_KIND=ui.load ZT_LOCALE=zh-CN ZT_ENV_ID=1 \
  ZT_OS_ID=debian ZT_OS_ID_LIKE=debian ZT_OS_VERSION_ID=13 \
  ZT_RUNTIME=proot ZT_ROOT=1 \
  ZT_PLUGIN_DIR=/opt/zerotermux/plugins/dev.zerotermux.mirrors \
  ZT_PLUGIN_DATA=/var/lib/zerotermux/plugins/dev.zerotermux.mirrors \
  ZT_PLUGIN_LIB=/opt/zerotermux/lib/zt.sh
sh "$ZT_PLUGIN_DIR/scripts/mirrors.sh" < /dev/null
```

`ui.event` additionally needs `ZT_VALUE_component=mirrors` and
`ZT_VALUE_item=<mirror id>` (or `ZT_VALUE_component=fastest`); `info`
uses `scripts/mirrors-info.sh`, and the unreachable page uses
`scripts/unreachable.sh`.

## Icon

`icon.svg` is the "swap_horiz" icon of Material Icons by Google, licensed under
the Apache License 2.0.
