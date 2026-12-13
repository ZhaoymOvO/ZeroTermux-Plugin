# dev.zerotermux.shell shared helpers. Entry scripts source zt.sh first:
#   . "$ZT_PLUGIN_LIB"
#   . "$ZT_PLUGIN_DIR/scripts/lib.sh"
# POSIX sh only; user-visible strings go through zt_pick (ZT_LOCALE).
#
# The plugin mirrors the app's built-in "default shell" feature
# (environment/data/LoginShell.kt): rootfs environments store the session
# user's login shell in /etc/passwd, the Termux environment stores the
# choice as the ~/.termux/shell symlink termux-tools' chsh writes. Every
# check runs inside the guest, so the helpers below are the guest-side
# twins of the app's host-side ones.

PASSWD=/etc/passwd
SHELLS_FILE=/etc/shells
# One backup slot per environment: $ZT_PLUGIN_DATA is shared by every
# environment the plugin runs in, and a passwd copy only restores the
# environment it came from.
BACKUP_DIR="$ZT_PLUGIN_DATA/backup/${ZT_ENV_ID:-default}"
TERMUX_PREFIX="${PREFIX:-/data/data/com.termux/files/usr}"
# The Termux home is a fixed guest path (the env's home/ dir is bound there),
# not whatever HOME a profile happens to carry.
TERMUX_HOME_DIR=/data/data/com.termux/files/home
SHELL_LINK="$TERMUX_HOME_DIR/.termux/shell"

# rootfs for the passwd-backed runtimes, termux for the native Termux
# environment; plugin runtimes and AVF have no shell choice.
detect_mode() {
    case $ZT_RUNTIME in
        termux) MODE=termux; return 0 ;;
        proot|chroot-ng|chroot) MODE=rootfs; return 0 ;;
    esac
    return 1
}

# The uid whose /etc/passwd line sessions use — the guest-side twin of
# rootfsSessionUid: every engine presents uid 0 to sessions except PRoot
# with fake root off, where the process keeps the app's own uid. Only PRoot
# makes that choice per profile, so only there does id -u answer it; the
# other runtimes always present uid 0 and get it spelled out.
rootfs_uid() {
    case $ZT_RUNTIME in
        proot) id -u ;;
        *) printf '0' ;;
    esac
}

# Prints $1 with every symlink component resolved, like the app's
# resolveGuestPath: absolute link texts resolve inside the guest view and
# relative ones against the link's directory. readlink -f does the same
# walk; when it fails the input prints unchanged. Only the Termux choice
# needs it — for the resolved file's basename (busybox) — because rootfs
# link2symlink texts are host paths a guest-side walk cannot follow; the
# stat-based checks cover those instead.
resolve_path() {
    _rp=$(readlink -f "$1" 2>/dev/null)
    if [ -n "$_rp" ]; then printf '%s' "$_rp"; else printf '%s' "$1"; fi
}

# shell_is_exec <path>: true when the path resolves to a regular file with at
# least one execute bit — the guest-side twin of the app's isExecutableFile.
# test -f and stat -L follow the whole link chain themselves; inside PRoot
# that includes link2symlink members, whose link texts are host paths no
# guest-side readlink -f could resolve. stat %A spells permissions like
# ls -l; the execute bits sit at positions 4, 7 and 10 of the ten-character
# string.
shell_is_exec() {
    [ -f "$1" ] || return 1
    _sie_mode=$(stat -L -c %A "$1" 2>/dev/null) || return 1
    case $_sie_mode in
        ???x*|??????x*|?????????x) return 0 ;;
    esac
    return 1
}

# file_id <path>: "device:inode" of the file the path resolves to — the
# guest-side equivalent of the app's Files.isSameFile used for the login
# check and of canonicalPath for the shells dedup. stat -L follows links,
# so every spelling of one file answers the same id.
file_id() {
    stat -L -c '%d:%i' "$1" 2>/dev/null
}

# Prints $1 normalized like the app's normalizeGuestPath: "." and empty
# segments drop out, ".." pops the previous segment and cannot climb above
# the root. Lexical only; nothing touches the filesystem.
normalize_path() {
    _np_in=$1
    _np_ifs=$IFS
    IFS=/
    set -f
    _np_out=
    for _np_seg in $_np_in; do
        case $_np_seg in
            ''|.) ;;
            ..) _np_out=${_np_out%/*} ;;
            *) _np_out="$_np_out/$_np_seg" ;;
        esac
    done
    set +f
    IFS=$_np_ifs
    printf '/%s' "${_np_out#/}"
}

# ---------- /etc/passwd ----------

# Prints the shell field of the first /etc/passwd line for $1 whose third
# field equals it numerically and which has at least three fields — the
# same first match getpwuid answers, so `chsh` edits exactly this line.
# The field must be a plain integer like Kotlin's toIntOrNull demands; awk's
# numeric compare would also take " 0" or "0 ".
passwd_shell() {
    awk -F: -v uid="$1" 'NF >= 3 && $3 ~ /^[+-]?[0-9]+$/ && $3 + 0 == uid { print $7; exit }' \
        "$PASSWD" 2>/dev/null
}

# Prints the line number of the first /etc/passwd line for $1 with at least
# seven fields — the line a shell write may rewrite. Empty when none.
passwd_lineno() {
    awk -F: -v uid="$1" 'NF >= 7 && $3 ~ /^[+-]?[0-9]+$/ && $3 + 0 == uid { print NR; exit }' \
        "$PASSWD" 2>/dev/null
}

# Prints line $1 of $PASSWD with its seventh colon field set to $2; every
# other byte of the line is kept because awk rebuilds fields with OFS=":"
# and $8 onward stays untouched.
passwd_rewrite_line() {
    awk -F: -v n="$1" -v sh="$2" 'BEGIN { OFS = ":" } NR == n { $7 = sh; print; exit }' \
        "$PASSWD" 2>/dev/null
}

# Replaces $PASSWD's line $1 ($2 = its rewritten content) assembled from
# head/tail slices beside the target so every other byte survives —
# including a missing final newline — then swaps it in with a rename after
# copying the live file's mode, the same shape the app's writeRootfsPasswd
# uses.
write_passwd() {
    _wp_lineno=$1 _wp_line=$2
    _wp_tmp="/etc/.passwd.ztmp.$$"
    rm -f "$_wp_tmp" 2>/dev/null
    (
        set -e
        _wp_lc=$(wc -l < "$PASSWD")
        if [ -n "$(tail -c 1 "$PASSWD")" ]; then
            _wp_nonl=1; _wp_last=$(expr "$_wp_lc" + 1)
        else
            _wp_nonl=0; _wp_last=$_wp_lc
        fi
        _wp_prev=$(expr "$_wp_lineno" - 1)
        _wp_next=$(expr "$_wp_lineno" + 1)
        head -n "$_wp_prev" "$PASSWD" > "$_wp_tmp"
        if [ "$_wp_nonl" = 1 ] && [ "$_wp_lineno" -eq "$_wp_last" ]; then
            printf '%s' "$_wp_line" >> "$_wp_tmp"
        else
            printf '%s\n' "$_wp_line" >> "$_wp_tmp"
        fi
        tail -n "+$_wp_next" "$PASSWD" >> "$_wp_tmp"
        chmod "$(stat -L -c %a "$PASSWD")" "$_wp_tmp"
        mv -f "$_wp_tmp" "$PASSWD"
    ) || { rm -f "$_wp_tmp" 2>/dev/null; return 1; }
}

# ---------- /etc/shells ----------

# Prints the candidate paths /etc/shells offers: comment text and
# surrounding whitespace stripped, absolute paths only, one per line.
shells_candidates() {
    awk '{ sub(/#.*/, ""); gsub(/^[[:space:]]+|[[:space:]]+$/, ""); if ($0 ~ /^\//) print }' \
        "$SHELLS_FILE" 2>/dev/null
}

# Prints the shells a rootfs session may be pointed at, deduplicated by the
# file they resolve to — /bin/zsh and /usr/bin/zsh are one file on usrmerge
# systems, and PRoot's link2symlink members all stat to their group's data
# file. When several spellings share a file, $1 (the shell /etc/passwd
# currently names) keeps its spelling, like the app's LinkedHashMap pass.
rootfs_available() {
    _ra_pref=$1
    # Scratch files live in the plugin data directory: the guest's /tmp is not
    # guaranteed to exist in every rootfs.
    _ra_rows=$(mktemp "$ZT_PLUGIN_DATA/ztsh.XXXXXX") || return 1
    shells_candidates | while IFS= read -r _ra_cand; do
        shell_is_exec "$_ra_cand" || continue
        _ra_id=$(file_id "$_ra_cand")
        [ -n "$_ra_id" ] || continue
        printf '%s\037%s\n' "$_ra_id" "$_ra_cand" >> "$_ra_rows"
    done
    _ra_fs=$(printf '\037')
    awk -v fs="$_ra_fs" -v pref="$_ra_pref" -F"$_ra_fs" '
        {
            if (!($1 in keep)) { keep[$1] = $2; order[++n] = $1 }
            else if (keep[$1] != pref && $2 == pref) keep[$1] = $2
        }
        END { for (i = 1; i <= n; i++) print keep[order[i]] }
    ' "$_ra_rows"
    rm -f "$_ra_rows"
}

# ---------- current shell ----------

# rootfs_default: the bash-then-sh probe the app falls back to.
rootfs_default() {
    if [ -f /bin/bash ]; then printf '/bin/bash'; else printf '/bin/sh'; fi
}

# Prints the shell new rootfs sessions start with — rootfsLoginShell's
# twin: the session uid's /etc/passwd shell when it names an executable
# inside the rootfs, the default probe on any rejection.
rootfs_current() {
    _rc_shell=$(passwd_shell "$(rootfs_uid)")
    case $_rc_shell in
        /*) shell_is_exec "$_rc_shell" && { printf '%s' "$_rc_shell"; return 0; } ;;
    esac
    rootfs_default
}

# termux_default: the prefix's bash when it exists, sh otherwise — the
# order termux-tools' login script resolves to when no choice was made.
termux_default() {
    if [ -f "$TERMUX_PREFIX/bin/bash" ]; then
        printf '%s' "$TERMUX_PREFIX/bin/bash"
    else
        printf '%s' "$TERMUX_PREFIX/bin/sh"
    fi
}

# Prints the guest path ~/.termux/shell selects, or the default when there
# is no usable choice — termuxShellChoice's twin. A symlink's target may
# be absolute or relative to ~/.termux/; a regular file at the path is the
# shell itself. The resolved file must be executable and must not be the
# prefix's login script, which would recurse; a busybox target runs as the
# prefix's ash.
termux_current() {
    if [ -L "$SHELL_LINK" ]; then
        _tc_raw=$(readlink "$SHELL_LINK" 2>/dev/null) || { termux_default; return; }
        case $_tc_raw in
            /*) _tc_guest=$_tc_raw ;;
            *) _tc_guest=$(normalize_path "$TERMUX_HOME_DIR/.termux/$_tc_raw") ;;
        esac
    elif [ -f "$SHELL_LINK" ]; then
        _tc_guest=$SHELL_LINK
    else
        termux_default; return
    fi
    _tc_res=$(resolve_path "$_tc_guest")
    shell_is_exec "$_tc_res" || { termux_default; return; }
    _tc_res_id=$(file_id "$_tc_res")
    [ -n "$_tc_res_id" ] || { termux_default; return; }
    _tc_login_id=$(file_id "$TERMUX_PREFIX/bin/login")
    if [ -n "$_tc_login_id" ] && [ "$_tc_res_id" = "$_tc_login_id" ]; then
        termux_default; return
    fi
    case ${_tc_res##*/} in busybox) printf '%s' "$TERMUX_PREFIX/bin/ash"; return ;; esac
    printf '%s' "$_tc_guest"
}

# Prints the executable Termux shell candidates, one per line, in the
# app's TERMUX_SHELL_CANDIDATES order. Candidates are never deduplicated:
# the app lists each name that resolves to an executable.
termux_available() {
    for _ta_name in bash zsh fish dash ksh mksh sh ash tcsh csh nu posh yash xonsh elvish; do
        _ta_path="$TERMUX_PREFIX/bin/$_ta_name"
        shell_is_exec "$_ta_path" && printf '%s\n' "$_ta_path"
    done
}

# Dispatchers used by the panel entry points.
current_shell() {
    case $MODE in
        rootfs) rootfs_current ;;
        termux) termux_current ;;
    esac
}

available_shells() {
    case $MODE in
        rootfs) rootfs_available "$1" ;;
        termux) termux_available ;;
    esac
}

# ---------- writes and undo ----------

# Copies the file a submit is about to change into $BACKUP_DIR, replacing
# the previous backup so a failed change restores the immediately prior
# state and a successful one leaves a one-step undo point. The Termux
# choice may not exist yet; an .absent marker records that.
backup_now() {
    mkdir -p "$BACKUP_DIR" || return 1
    case $MODE in
        rootfs)
            cp -a "$PASSWD" "$BACKUP_DIR/passwd" || return 1
            ;;
        termux)
            rm -rf "$BACKUP_DIR/termux"
            mkdir -p "$BACKUP_DIR/termux" || return 1
            if [ -e "$SHELL_LINK" ] || [ -L "$SHELL_LINK" ]; then
                cp -a "$SHELL_LINK" "$BACKUP_DIR/termux/shell" || return 1
            else
                : > "$BACKUP_DIR/termux/shell.absent" || return 1
            fi
            ;;
    esac
}

# Copies the backup back over the live path — the automatic undo after a
# failed write and the manual undo documented in the README.
restore_backup() {
    case $MODE in
        rootfs)
            [ -f "$BACKUP_DIR/passwd" ] && cp -a "$BACKUP_DIR/passwd" "$PASSWD"
            ;;
        termux)
            if [ -f "$BACKUP_DIR/termux/shell.absent" ]; then
                rm -rf "$SHELL_LINK"
            elif [ -e "$BACKUP_DIR/termux/shell" ] || [ -L "$BACKUP_DIR/termux/shell" ]; then
                rm -rf "$SHELL_LINK"
                cp -a "$BACKUP_DIR/termux/shell" "$SHELL_LINK" 2>/dev/null || true
            fi
            ;;
    esac
}

# Points ~/.termux/shell at $1 through a temporary symlink and an atomic
# rename — the same shape termux-tools' chsh produces, so a session never
# observes a half-made choice.
write_shell_link() {
    _wl_dir="$TERMUX_HOME_DIR/.termux"
    mkdir -p "$_wl_dir" || return 1
    _wl_tmp="$_wl_dir/.shell.tmp.$$"
    rm -f "$_wl_tmp" || return 1
    ln -s "$1" "$_wl_tmp" || return 1
    mv -f "$_wl_tmp" "$SHELL_LINK" || { rm -f "$_wl_tmp"; return 1; }
}
