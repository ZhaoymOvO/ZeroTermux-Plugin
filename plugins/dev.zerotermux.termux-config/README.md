# Terminal config (dev.zerotermux.termux-config)

Reads `~/.termux/termux.properties` (`extra-keys`) and
`~/.termux/colors.properties` inside the current environment and asks the app
to apply the supported settings to terminal preferences.

## What it does

- Adds **Load terminal config** to the terminal More menu.
- On `info`, checks whether `$HOME/.termux/colors.properties` exists or
  `$HOME/.termux/termux.properties` contains an uncommented `extra-keys` entry.
- On `action`, parses both files following Termux's properties, key-alias, and
  color rules:
  - `extra-keys` in `termux.properties` is converted into the app's key-row
    format (`UP`/`DOWN`/`LEFT`/`RIGHT` to arrows, ` ` to `SPACE`, aliases such
    as `ESCAPE` and `RETURN`). Features without an app equivalent (`popup`,
    `macro`, `display`, `KEYBOARD`, `DRAWER`, `PASTE`, `SCROLL`, `SHIFT`, `FN`)
    are reported as skipped.
  - `colors.properties` (`foreground`, `background`, `color0`..`color15`)
    supports `#RGB`, `#RRGGBB`, `#RRRGGGBBB`, `#RRRRGGGGBBBB`, and
    `rgb:R/G/B` values. Missing entries are filled from the current terminal
    scheme in the request. `cursor` and `color16`..`color255` are reported as
    skipped.
  - Any format error rejects only the file it sits in and reports the file
    name and 1-based starting line number.
- Sends the converted `extraKeys` and `colorScheme` in the `apply` response
  field so the app asks for confirmation before changing terminal settings.

## Supported environments

All script-capable environments (Debian, Ubuntu, Kali, Arch, Fedora, Rocky,
openEuler, openSUSE, Void, Alpine, and native Termux). Requires only POSIX `sh`
and `awk`.

## Files changed

None inside the environment. The plugin only reads `$HOME/.termux/` and
requests terminal setting updates through the app's `apply` protocol field.

## Reverting

Open app Settings and pick a built-in color scheme or extra-keys layout, or
cancel the confirmation dialog before applying.

## Manual testing

```sh
export ZT_PROTOCOL=2 ZT_KIND=action ZT_LOCALE=en \
  ZT_OS_ID=debian ZT_OS_ID_LIKE= ZT_OS_VERSION_ID=13 \
  ZT_RUNTIME=proot ZT_ROOT=1 \
  ZT_PLUGIN_DIR=/opt/zerotermux/plugins/dev.zerotermux.termux-config \
  ZT_PLUGIN_DATA=/var/lib/zerotermux/plugins/dev.zerotermux.termux-config \
  ZT_PLUGIN_LIB=/opt/zerotermux/lib/zt.sh
printf '{"protocol":2,"kind":"action","locale":"en","environment":{"id":1,"os":{"id":"debian","idLike":[],"versionId":"13"},"runtime":"proot","root":true},"values":{},"terminal":null,"session":null}\n' \
  | sh "$ZT_PLUGIN_DIR/scripts/termux-config.sh"
```

Set `ZT_KIND=info` to test the presence check.

## Icon

`icon.svg` is the "tune" icon of Material Icons by Google, licensed under
the Apache License 2.0.
