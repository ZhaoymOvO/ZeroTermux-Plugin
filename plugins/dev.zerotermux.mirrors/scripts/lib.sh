# dev.zerotermux.mirrors shared helpers. Entry scripts source zt.sh first:
#   . "$ZT_PLUGIN_LIB"
#   . "$ZT_PLUGIN_DIR/scripts/lib.sh"
# POSIX sh only; user-visible strings go through zt_pick (ZT_LOCALE).
#
# Data files live in $ZT_PLUGIN_DIR/data/mirrors/<os>.txt, resolved by
# $ZT_OS_ID then each word of $ZT_OS_ID_LIKE (archarm -> arch, opensuse-* ->
# opensuse). Every line is: id|region|label|zh_label|key=value ...
#   repo=    apt: scheme://authority swapped into deb URIs keeping their path
#   server=  pacman mirrorlist Server template ($repo/$arch stay literal)
#   main= community=  apk repository URLs, @V@ = release dir (v3.25)
#   root=    URL prefix swapped for repo=/repository= config values
#   metalink / mirrorlist: pseudo-entry restoring stock configuration
#   group=1  Termux official mirror group directory (auto-rotate)

MIRRORS_DIR="$ZT_PLUGIN_DIR/data/mirrors"
TERMUX_PREFIX="${PREFIX:-/data/data/com.termux/files/usr}"
TERMUX_ETC="$TERMUX_PREFIX/etc/termux"
CURL_TIMEOUT=8
BACKUP_DIR="$ZT_PLUGIN_DATA/backup"

# Runs a command with its chatter on standard error so protocol stdout
# carries only JSON lines and events.
pm() { "$@" 1>&2; }

# ---------- data files ----------

# Prints the data file for this environment, or nothing.
mirror_data_file() {
    case $ZT_OS_ID in termux) return 1 ;; esac
    _mdf="$MIRRORS_DIR/$ZT_OS_ID.txt"
    [ -f "$_mdf" ] && { printf '%s' "$_mdf"; return 0; }
    for _mdw in $ZT_OS_ID_LIKE; do
        _mdf="$MIRRORS_DIR/$_mdw.txt"
        [ -f "$_mdf" ] && { printf '%s' "$_mdf"; return 0; }
    done
    return 1
}

# Prints every data line for this environment (comments and blanks included).
mirror_entries() {
    _me_file=$(mirror_data_file) || return 1
    cat "$_me_file"
}

# Prints field $2 of data line $1: 1=id 2=region 3=label 4=zh_label, or k=v.
mirror_field() {
    case $2 in
        id) printf '%s' "$1" | cut -d'|' -f1 ;;
        region) printf '%s' "$1" | cut -d'|' -f2 ;;
        label) printf '%s' "$1" | cut -d'|' -f3 ;;
        zh_label) printf '%s' "$1" | cut -d'|' -f4 ;;
        *)
            _mf_rest=$(printf '%s' "$1" | cut -d'|' -f5-)
            for _mf_pair in $_mf_rest; do
                case $_mf_pair in
                    "$2"=*) printf '%s' "${_mf_pair#*=}"; return 0 ;;
                esac
            done
            return 1 ;;
    esac
}

# Prints the localized display name for a mirror data line.
localized_label() {
    _ll_en=$(mirror_field "$1" label)
    case $ZT_LOCALE in
        zh|zh-*)
            _ll_zh=$(mirror_field "$1" zh_label)
            [ -n "$_ll_zh" ] && { printf '%s' "$_ll_zh"; return 0; }
            ;;
    esac
    printf '%s' "$_ll_en"
}

# Prints the localized name for a region code.
region_name() {
    case $1 in
        global)
            zt_pick en='Global' zh='全球' fr='Mondial' id='Global' ja='グローバル' ko='글로벌' ;;
        asia)
            zt_pick en='Asia' zh='亚洲' fr='Asie' id='Asia' ja='アジア' ko='아시아' ;;
        europe)
            zt_pick en='Europe' zh='欧洲' fr='Europe' id='Eropa' ja='ヨーロッパ' ko='유럽' ;;
        north-america|north_america)
            zt_pick en='North America' zh='北美洲' fr='Amérique du Nord' id='Amerika Utara' ja='北米' ko='북미' ;;
        south-america|south_america)
            zt_pick en='South America' zh='南美洲' fr='Amérique du Sud' id='Amerika Selatan' ja='南米' ko='남미' ;;
        oceania)
            zt_pick en='Oceania' zh='大洋洲' fr='Océanie' id='Oseania' ja='オセアニア' ko='오세아니아' ;;
        africa)
            zt_pick en='Africa' zh='非洲' fr='Afrique' id='Afrika' ja='アフリカ' ko='아프리카' ;;
        china)
            zt_pick en='China' zh='中国大陆' fr='Chine' id='Tiongkok' ja='中国' ko='중국' ;;
        russia)
            zt_pick en='Russia' zh='俄罗斯' fr='Russie' id='Rusia' ja='ロシア' ko='러시아' ;;
        all)
            zt_pick en='All mirrors' zh='全部镜像' fr='Tous les miroirs' id='Semua cermin' ja='すべてのミラー' ko='모든 미러' ;;
        *)
            printf '%s' "$1" ;;
    esac
}

# Infers the user's region from ZT_LOCALE and timezone offset.
user_region() {
    case $ZT_LOCALE in
        *-CN|*-TW|*-HK|*-MO|*-JP|*-KR|*-SG|*-ID|*-IN|*-VN|*-TH|*-MY|*-PH|*-RU|*-TR)
            printf 'asia'; return 0 ;;
        *-US|*-CA|*-MX)
            printf 'north-america'; return 0 ;;
        *-BR|*-AR|*-CL|*-CO|*-PE)
            printf 'south-america'; return 0 ;;
        *-GB|*-FR|*-DE|*-IT|*-ES|*-NL|*-PL|*-SE|*-NO|*-FI|*-DK|*-CH|*-AT|*-BE|*-PT|*-UA|*-CZ|*-RO|*-GR)
            printf 'europe'; return 0 ;;
        *-AU|*-NZ)
            printf 'oceania'; return 0 ;;
        *-ZA|*-EG|*-NG|*-KE|*-MA)
            printf 'africa'; return 0 ;;
    esac
    case $ZT_LOCALE in
        zh|zh-*|ja|ja-*|ko|ko-*|id|id-*|vi|vi-*|th|th-*)
            printf 'asia'; return 0 ;;
    esac
    _ur_off=$(date +%z 2>/dev/null)
    case $_ur_off in
        +04*|+05*|+06*|+07*|+08*|+09*) printf 'asia' ;;
        +10*|+11*|+12*|+13*) printf 'oceania' ;;
        +00*|+01*|+02*|+03*|-00*|-01*) printf 'europe' ;;
        -02*|-03*|-04*) printf 'south-america' ;;
        -05*|-06*|-07*|-08*|-09*|-10*) printf 'north-america' ;;
        *) printf 'global' ;;
    esac
}

# recommended_region: the region whose mirror group carries the "recommended"
# mark. Simplified-Chinese locales get the mainland China group; everyone else
# gets their inferred region.
recommended_region() {
    case $(printf '%s' "$ZT_LOCALE" | tr '[:upper:]' '[:lower:]') in
        zh|zh-cn*|zh-hans*) printf 'china'; return 0 ;;
    esac
    user_region
}

# Prints the id of the data entry whose $2 key matches $1 per url_matches_root.
entry_for_root() {
    _efr_url=$1 _efr_key=$2
    mirror_entries | while IFS= read -r _efr_line; do
        case $_efr_line in ''|\#*) continue ;; esac
        _efr_root=$(mirror_field "$_efr_line" "$_efr_key") || continue
        url_matches_root "$_efr_url" "$_efr_root" && {
            mirror_field "$_efr_line" id
            break
        }
    done
}

# ---------- backup / restore ----------

# Copies each path (file, symlink or directory tree) into $BACKUP_DIR under
# its absolute path, once per plugin data dir. Later calls are no-ops so the
# pristine state survives repeated switches.
plugin_backup() {
    [ -f "$BACKUP_DIR/.done" ] && return 0
    mkdir -p "$BACKUP_DIR" || return 1
    for _pb_p in "$@"; do
        _pb_dst="$BACKUP_DIR$_pb_p"
        if [ -d "$_pb_p" ]; then
            mkdir -p "$_pb_dst"
            (cd "$_pb_p" && find . \( -type f -o -type l \) | while IFS= read -r _pb_f; do
                mkdir -p "$_pb_dst/$(dirname "$_pb_f")"
                cp -a "$_pb_f" "$_pb_dst/$_pb_f" 2>/dev/null || true
            done)
        elif [ -f "$_pb_p" ] || [ -L "$_pb_p" ]; then
            mkdir -p "$(dirname "$_pb_dst")"
            cp -a "$_pb_p" "$_pb_dst" 2>/dev/null || true
        fi
    done
    : > "$BACKUP_DIR/.done"
    return 0
}

# Copies every backed-up file back to its absolute path.
plugin_restore() {
    [ -d "$BACKUP_DIR" ] || return 0
    (cd "$BACKUP_DIR" && find . \( -type f -o -type l \) ! -name .done | while IFS= read -r _pr_f; do
        _pr_t=${_pr_f#./}
        mkdir -p "$(dirname "/$_pr_t")" 2>/dev/null
        cp -a "$_pr_f" "/$_pr_t" 2>/dev/null || true
    done)
    return 0
}

# ---------- URI helpers ----------

# Prints scheme://authority of a URI.
uri_authority() {
    printf '%s' "$1" | sed -E 's|^([a-zA-Z][a-zA-Z0-9+.-]*://[^/?#]+).*|\1|'
}

# Prints authority without the scheme (host[:port]).
uri_host() {
    printf '%s' "$1" | sed -E 's|^[a-zA-Z][a-zA-Z0-9+.-]*://||; s|[/?#].*$||'
}

# Prints the first repository URI in apt sources files: deb/deb-src lines
# and deb822 URIs: lines, in file order.
apt_first_uri() {
    for _afu_f in "$@"; do
        [ -f "$_afu_f" ] || continue
        _afu_uri=$(awk '
            /^[[:space:]]*deb(-src)?[[:space:]]/ {
                for (i = 2; i <= NF; i++)
                    if ($i ~ /^[a-zA-Z][a-zA-Z0-9+.-]*:\/\//) { print $i; exit }
            }
            /^[[:space:]]*URIs:[[:space:]]*/ {
                line = $0; sub(/^[^:]*:[[:space:]]*/, "", line);
                gsub(/[[:space:]]+/, " ", line);
                n = split(line, parts, ",");
                for (i = 1; i <= n; i++) {
                    gsub(/^[[:space:]]+|[[:space:]]+$/, "", parts[i]);
                    if (parts[i] ~ /^[a-zA-Z][a-zA-Z0-9+.-]*:\/\//) { print parts[i]; exit }
                }
            }
        ' "$_afu_f" | head -n 1)
        [ -n "$_afu_uri" ] && { printf '%s' "$_afu_uri"; return 0; }
    done
    return 1
}

# All apt source files, one per line.
apt_source_files() {
    for _asf_f in /etc/apt/sources.list /etc/apt/sources.list.d/*.list \
        /etc/apt/sources.list.d/*.sources; do
        [ -f "$_asf_f" ] && printf '%s\n' "$_asf_f"
    done
}

# ---------- latency measurement ----------

# probe_one <entry line>: prints the URL to measure for latency.
probe_one() {
    _po_rest=$(printf '%s' "$1" | cut -d'|' -f5-)
    _po_kv=
    for _po_pair in $_po_rest; do
        case $_po_pair in
            group=*) return 1 ;;
            repo=*|server=*|main=*|community=*|root=*) _po_kv=$_po_pair; break ;;
            http://*|https://*) [ -z "$_po_kv" ] && _po_kv=url:$_po_pair ;;
        esac
    done
    case $_po_kv in
        repo=http*) printf '%s' "${_po_kv#repo=}" ;;
        server=*)
            _po_t=${_po_kv#server=}
            printf '%s' "$(printf '%s' "$_po_t" | sed -e 's/\$repo/core/g' -e 's/\$arch/aarch64/g')" ;;
        main=*|community=*)
            _po_t=${_po_kv#*=}
            case $_po_t in
                *@V@*) printf '%s' "$(printf '%s' "$_po_t" | sed "s/@V@/$(apk_version_dir)/g")" ;;
                *) printf '%s' "$_po_t" ;;
            esac ;;
        root=http*) printf '%s' "${_po_kv#root=}" ;;
        url:*) printf '%s' "${_po_kv#url:}" ;;
        *) return 1 ;;
    esac
}

# measure_url <url>: prints "<seconds> <http_code>" or fails.
# MM_TIMEOUT (default CURL_TIMEOUT) bounds each probe.
measure_url() {
    _mu_out=$(curl -sS -o /dev/null -m "${MM_TIMEOUT:-$CURL_TIMEOUT}" \
        -w '%{time_total} %{http_code}' "$1" 2>/dev/null) || return 1
    case $_mu_out in
        *" 000"|"") return 1 ;;
    esac
    printf '%s' "$_mu_out"
}

# measure_url_ms <url>: prints integer milliseconds or fails.
measure_url_ms() {
    _mu_out=$(measure_url "$1") || return 1
    _mu_sec=${_mu_out%% *}
    awk -v s="$_mu_sec" 'BEGIN {
        ms = int(s * 1000 + 0.5)
        if (ms < 1) ms = 1
        printf "%d", ms
    }'
}

# ---------- current mirror ----------

# url_matches_root <url> <root>: true when url sits under root. A root with
# no path matches on host[:port] ignoring scheme; a root with a path must be
# a literal prefix of the url.
url_matches_root() {
    _umr_url=$1 _umr_root=$2
    _umr_rpath=$(printf '%s' "$_umr_root" | sed -E 's|^[a-zA-Z][a-zA-Z0-9+.-]*://[^/?#]+||')
    if [ -z "$_umr_rpath" ]; then
        [ "$(uri_host "$_umr_url")" = "$(uri_host "$_umr_root")" ]
    else
        case $_umr_url in
            "$_umr_root"|"$_umr_root"/*) return 0 ;;
        esac
        return 1
    fi
}

# current_apt_authority: host[:port] of the first apt repo URI.
current_apt_authority() {
    _caa_uri=$(apt_first_uri $(apt_source_files)) || return 1
    uri_host "$_caa_uri"
}

# current_pacman_server: first uncommented Server = in mirrorlist.
current_pacman_server() {
    sed -n 's/^[[:space:]]*Server[[:space:]]*=[[:space:]]*//p' /etc/pacman.d/mirrorlist 2>/dev/null | head -n 1
}

# current_alpine_authority: host[:port] of the first repositories line.
current_alpine_authority() {
    _car_uri=$(grep -m1 '://' /etc/apk/repositories 2>/dev/null) || return 1
    uri_host "$_car_uri"
}

# current_xbps_url: first repository= URL, /etc/xbps.d before /usr/share.
current_xbps_url() {
    for _cxu_f in /etc/xbps.d/*.conf /usr/share/xbps.d/*-repository-*.conf; do
        [ -f "$_cxu_f" ] || continue
        _cxu_url=$(sed -n 's/^[[:space:]]*repository[[:space:]]*=[[:space:]]*//p' "$_cxu_f" | head -n 1)
        [ -n "$_cxu_url" ] && { printf '%s' "$_cxu_url"; return 0; }
    done
    return 1
}

# repo_files_yum / repo_files_zypp: .repo definition files, one per line.
repo_files_yum() {
    for _rfy_f in /etc/yum.repos.d/*.repo /etc/dnf/repos.d/*.repo \
        /usr/share/dnf5/repos.d/*.repo /usr/share/dnf/repos.d/*.repo \
        /usr/lib/dnf*/repos.d/*.repo /usr/lib64/dnf*/repos.d/*.repo; do
        [ -f "$_rfy_f" ] && printf '%s\n' "$_rfy_f"
    done
}

repo_files_zypp() {
    for _rfz_f in /etc/zypp/repos.d/*.repo; do
        [ -f "$_rfz_f" ] && printf '%s\n' "$_rfz_f"
    done
}

# current_baseurl <files...>: first uncommented baseurl= value.
current_baseurl() {
    for _cb_f in "$@"; do
        [ -f "$_cb_f" ] || continue
        _cb_url=$(sed -n 's/^[[:space:]]*baseurl[[:space:]]*=[[:space:]]*//p' "$_cb_f" | head -n 1)
        [ -n "$_cb_url" ] && { printf '%s' "$_cb_url"; return 0; }
    done
    return 1
}

# fedora_has_metalink: true while any fedora .repo file uses uncommented
# metalink= (the stock official configuration).
fedora_has_metalink() {
    yum_official_directive metalink
}

# rocky_has_mirrorlist: true while any rocky .repo file uses uncommented
# mirrorlist= (the stock official configuration).
rocky_has_mirrorlist() {
    yum_official_directive mirrorlist
}

# yum_official_directive <key>: true while any yum .repo file uses an
# uncommented <key>= line.
yum_official_directive() {
    for _yod_f in $(repo_files_yum); do
        [ -f "$_yod_f" ] || continue
        if sed -n "s/^[[:space:]]*${1}[[:space:]]*=[[:space:]]*//p" "$_yod_f" | grep -q .; then
            return 0
        fi
    done
    return 1
}

# termux_current_main: first deb URI of the termux apt sources
# ($PREFIX/etc/apt, not /etc/apt — the termux prefix is not the rootfs root).
termux_current_main() {
    apt_first_uri "$TERMUX_PREFIX/etc/apt/sources.list" \
        "$TERMUX_PREFIX/etc/apt/sources.list.d/"*.list 2>/dev/null
}

# ---------- apply: apt (authority swap) ----------

# Rewrites the authority of every apt repo URI whose path starts with one of
# the prefixes in $2 (space-separated path fragments like "debian ubuntu").
# $1 = scheme://authority. Other URIs (PPAs, third-party repos) stay as-is.
apt_apply_authority() {
    _aaa_new=$1
    _aaa_prefixes=$2
    _aaa_list=$(mktemp "${TMPDIR:-/tmp}/ztapt.XXXXXX") || return 1
    apt_source_files > "$_aaa_list"
    while IFS= read -r _aaa_f; do
        [ -f "$_aaa_f" ] || continue
        case $_aaa_f in
            *.sources) awk -v new="$_aaa_new" -v prefixes="$_aaa_prefixes" '
                BEGIN { n = split(prefixes, p, " ") }
                /^[[:space:]]*URIs:[[:space:]]*/ {
                    line = $0
                    indent = line; sub(/[^ \t].*$/, "", indent)
                    rest = line; sub(/^[^:]*:[[:space:]]*/, "", rest)
                    out = ""
                    m = split(rest, parts, ",")
                    for (i = 1; i <= m; i++) {
                        gsub(/^[[:space:]]+|[[:space:]]+$/, "", parts[i])
                        if (parts[i] ~ /^[a-zA-Z][a-zA-Z0-9+.-]*:\/\//) {
                            uri = parts[i]
                            path = uri; sub(/^[a-zA-Z][a-zA-Z0-9+.-]*:\/\/[^/?#]+/, "", path)
                            mp = 0; pp = path; sub(/^\//, "", pp)
                            for (j = 1; j <= n; j++) {
                                pj = p[j]; sub(/^\//, "", pj)
                                if (index(pp, pj) == 1) { mp = 1; break }
                            }
                            if (mp) {
                                split(new, na, "://")
                                parts[i] = na[1] "://" na[2] path
                            }
                        }
                        out = out (i > 1 ? ", " : "") parts[i]
                    }
                    print indent "URIs: " out
                    next
                }
                { print }
            ' "$_aaa_f" > "$_aaa_f.new" && mv "$_aaa_f.new" "$_aaa_f" ;;
            *) awk -v new="$_aaa_new" -v prefixes="$_aaa_prefixes" '
                BEGIN { n = split(prefixes, p, " ") }
                /^[[:space:]]*deb(-src)?[[:space:]]/ {
                    uri = ""; uidx = 0
                    for (i = 2; i <= NF; i++)
                        if ($i ~ /^[a-zA-Z][a-zA-Z0-9+.-]*:\/\//) { uri = $i; uidx = i; break }
                    if (uidx) {
                        path = uri; sub(/^[a-zA-Z][a-zA-Z0-9+.-]*:\/\/[^/?#]+/, "", path)
                        mp = 0; pp = path; sub(/^\//, "", pp)
                        for (j = 1; j <= n; j++) {
                            pj = p[j]; sub(/^\//, "", pj)
                            if (index(pp, pj) == 1) { mp = 1; break }
                        }
                        if (mp) {
                            split(new, na, "://")
                            $uidx = na[1] "://" na[2] path
                            out = $1
                            for (j = 2; j <= NF; j++) out = out " " $j
                            print out
                            next
                        }
                    }
                }
                { print }
            ' "$_aaa_f" > "$_aaa_f.new" && mv "$_aaa_f.new" "$_aaa_f" ;;
        esac
    done < "$_aaa_list"
    rm -f "$_aaa_list"
    return 0
}

# ---------- apply: pacman ----------

# Writes a fresh mirrorlist: header, the chosen server uncommented, every
# other known server commented so the user can switch by hand.
pacman_write_mirrorlist() {
    _pwm_chosen=$1
    _pwm_out=/etc/pacman.d/mirrorlist
    {
        printf '# Managed by the dev.zerotermux.mirrors plugin.\n'
        printf '# https://archlinux.org/mirrors/\n\n'
        mirror_entries | while IFS= read -r _pwm_line; do
            case $_pwm_line in ''|\#*) continue ;; esac
            _pwm_id=$(printf '%s' "$_pwm_line" | cut -d'|' -f1)
            _pwm_srv=$(mirror_field "$_pwm_line" server) || continue
            if [ "$_pwm_id" = "$_pwm_chosen" ]; then
                printf 'Server = %s\n' "$_pwm_srv"
            else
                printf '#Server = %s\n' "$_pwm_srv"
            fi
        done
    } > "$_pwm_out.new" && mv "$_pwm_out.new" "$_pwm_out"
}

# ---------- apply: apk ----------

# apk_version_dir: "v3.25" style directory for this Alpine release.
apk_version_dir() {
    _avd=$(printf '%s' "$ZT_OS_VERSION_ID" | sed 's/\.[0-9]*$//')
    printf 'v%s' "$_avd"
}

# Writes /etc/apk/repositories from the chosen mirror's main=/community=
# URLs, substituting @V@ with the release directory.
apk_write_repositories() {
    _awr_id=$1
    _awr_ver=$(apk_version_dir)
    _awr_out=/etc/apk/repositories
    : > "$_awr_out.new"
    mirror_entries | while IFS= read -r _awr_line; do
        case $_awr_line in ''|\#*) continue ;; esac
        [ "$(printf '%s' "$_awr_line" | cut -d'|' -f1)" = "$_awr_id" ] || continue
        for _awr_key in main community; do
            _awr_url=$(mirror_field "$_awr_line" "$_awr_key") || continue
            _awr_url=$(printf '%s' "$_awr_url" | sed "s/@V@/$_awr_ver/g")
            printf '%s\n' "$_awr_url" >> "$_awr_out.new"
        done
    done
    [ -s "$_awr_out.new" ] || { rm -f "$_awr_out.new"; return 1; }
    mv "$_awr_out.new" "$_awr_out"
}

# ---------- apply: xbps (void) ----------

# Ensures /etc/xbps.d holds the repository confs (copied from /usr/share when
# absent), then swaps every known URL prefix for the chosen root on
# repository= lines. Args like repo_swap_apply.
xbps_apply_root() {
    mkdir -p /etc/xbps.d 2>/dev/null || true
    for _xar_f in /usr/share/xbps.d/*-repository-*.conf; do
        [ -f "$_xar_f" ] || continue
        _xar_dst="/etc/xbps.d/$(basename "$_xar_f")"
        [ -f "$_xar_dst" ] || cp -p "$_xar_f" "$_xar_dst" 2>/dev/null || true
    done
    repo_swap_apply "$@" /etc/xbps.d/*.conf
}

# ---------- apply: prefix swap (.repo files and xbps confs) ----------

# Replaces any known URL prefix with the new root on uncommented key= lines.
# $1 = |-separated official prefixes, $2 = |-separated every known prefix
# (officials plus all data-file roots), $3 = new root, $4 = key regex
# (e.g. "baseurl|gpgkey" or "repository"), remaining args = files.
repo_swap_apply() {
    _rsa_officials=$1 _rsa_known=$2 _rsa_new=$3 _rsa_keys=$4
    shift 4
    _rsa_alt=
    _rsa_oldIFS=$IFS; IFS='|'
    for _rsa_p in $_rsa_known; do
        _rsa_esc=$(printf '%s' "$_rsa_p" | sed 's/\./\\./g')
        _rsa_alt="${_rsa_alt:+$_rsa_alt|}$_rsa_esc"
    done
    IFS=$_rsa_oldIFS
    _rsa_new_esc=$(printf '%s' "$_rsa_new" | sed 's/[&|\\]/\\&/g')
    for _rsa_f in "$@"; do
        [ -f "$_rsa_f" ] || continue
        # '#' is the delimiter: the alternation itself uses '|'.
        sed -E "s#^([[:space:]]*(${_rsa_keys})[[:space:]]*=[[:space:]]*)(${_rsa_alt})(/.*)?\$#\1${_rsa_new_esc}\4#" \
            "$_rsa_f" > "$_rsa_f.new" && mv "$_rsa_f.new" "$_rsa_f"
    done
    return 0
}

# All entries for this environment: live termux mirrors or the data file.
all_entries() {
    if [ "$ZT_OS_ID" = termux ]; then termux_entries; else mirror_entries; fi
}

# All root= values of this environment's data file plus $1 (official
# prefixes, |-separated), deduplicated, as a |-separated list.
known_roots() {
    {
        printf '%s\n' "$1" | tr '|' '\n'
        mirror_entries | while IFS= read -r _kr_line; do
            case $_kr_line in ''|\#*) continue ;; esac
            # mirror_field prints without a newline; without one here every
            # root concatenates into a single awk record and the |-list breaks.
            mirror_field "$_kr_line" root && printf '\n'
        done
    } | awk 'NF && !seen[$0]++' | paste -sd'|' -
}

# ---------- apply: fedora (metalink -> mirror baseurl) ----------

# fedora marker inside the commented #baseurl= templates; the mirror root
# replaces "download.example/pub/fedora/linux" and the path after it is kept.
FEDORA_TEMPLATE_MARK='pub/fedora/linux'

# fedora_apply_root <mirror root> [template mark]: for every .repo file,
# sections with a #baseurl= template get an uncommented baseurl=<root><suffix>;
# uncommented metalink=/mirrorlist= lines are commented out. Sections without
# a template keep their stock directive. The mark defaults to the Fedora
# template; Rocky passes '$contentdir'.
fedora_apply_root() {
    _far_root=$1
    _far_mark=${2:-$FEDORA_TEMPLATE_MARK}
    repo_files_yum | while IFS= read -r _far_f; do
        [ -f "$_far_f" ] || continue
        _far_map=$(mktemp "${TMPDIR:-/tmp}/ztfed.XXXXXX") || continue
        awk -v mark="$_far_mark" '
            /^\[/ {
                sec = $0; sub(/^\[|\].*$/, "", sec); gsub(/[ \t]/, "", sec)
            }
            /^[ \t]*#[ \t]*baseurl[ \t]*=/ {
                line = $0; sub(/^[^=]*=[ \t]*/, "", line); sub(/[ \t]+$/, "", line)
                p = index(line, mark)
                if (sec != "" && p > 0) print sec "\t" substr(line, p + length(mark))
            }
        ' "$_far_f" > "$_far_map"
        [ -s "$_far_map" ] || { rm -f "$_far_map"; continue; }
        awk -v root="$_far_root" '
            NR==FNR { split($0, a, "\t"); sfx[a[1]] = a[2]; next }
            /^\[/ {
                sec = $0; sub(/^\[|\].*$/, "", sec); gsub(/[ \t]/, "", sec)
                done = 0
                print
                next
            }
            /^[ \t]*#/ { print; next }
            /^[ \t]*(baseurl|metalink|mirrorlist)[ \t]*=/ {
                if (sec in sfx) {
                    key = $0; sub(/[ \t]*=.*/, "", key); gsub(/[ \t]/, "", key)
                    if (key == "baseurl") {
                        if (!done) { print "baseurl=" root sfx[sec]; done = 1 }
                        next
                    }
                    # metalink or mirrorlist: keep it commented, emit baseurl once
                    print "#" $0
                    if (!done) { print "baseurl=" root sfx[sec]; done = 1 }
                    next
                }
                print
                next
            }
            { print }
        ' "$_far_map" "$_far_f" > "$_far_f.new" && mv "$_far_f.new" "$_far_f"
        rm -f "$_far_map"
    done
    return 0
}

# ---------- apply: termux ----------

# termux_current_target: what chosen_mirrors points at, relative to mirrors/.
termux_current_target() {
    _tct="$TERMUX_ETC/chosen_mirrors"
    [ -L "$_tct" ] || [ -f "$_tct" ] || return 1
    _tct_t=$(readlink "$_tct" 2>/dev/null) || _tct_t=$(cat "$_tct" 2>/dev/null) || return 1
    case $_tct_t in
        */mirrors/*) printf '%s' "${_tct_t##*/mirrors/}" ;;
        mirrors/*) printf '%s' "${_tct_t#mirrors/}" ;;
        *) printf '%s' "$_tct_t" ;;
    esac
}

# termux_apply <target>: point chosen_mirrors at mirrors/<target> (a group
# directory or a single host file, both accepted by pkg) and rewrite the
# deb URIs in $PREFIX/etc/apt/sources.list to the mirror's MAIN — plain
# apt-get reads sources.list, it does not consult chosen_mirrors.
termux_apply() {
    _ta_target="$TERMUX_ETC/mirrors/$1"
    [ -e "$_ta_target" ] || return 1
    ln -sfn "$_ta_target" "$TERMUX_ETC/chosen_mirrors" || return 1
    _ta_file=$_ta_target
    if [ -d "$_ta_target" ]; then
        _ta_file=
        for _ta_h in "$_ta_target"/*; do
            [ -f "$_ta_h" ] && { _ta_file=$_ta_h; break; }
        done
        [ -n "$_ta_file" ] || return 1
    fi
    _ta_main=$(sed -n 's/^MAIN=//p' "$_ta_file" | head -n 1 | tr -d '"')
    [ -n "$_ta_main" ] || return 1
    _ta_main_esc=$(printf '%s' "$_ta_main" | sed 's/[&|\\]/\\&/g')
    for _ta_f in "$TERMUX_PREFIX/etc/apt/sources.list" \
        "$TERMUX_PREFIX/etc/apt/sources.list.d/"*.list; do
        [ -f "$_ta_f" ] || continue
        sed -E "s#^([[:space:]]*deb(-src)?[[:space:]]+)[a-zA-Z][a-zA-Z0-9+.-]*://[^[:space:]]+#\1${_ta_main_esc}/#" \
            "$_ta_f" > "$_ta_f.new" && mv "$_ta_f.new" "$_ta_f"
    done
    return 0
}

# termux_zh_label <host>: Chinese name for well-known Termux mirror hosts.
termux_zh_label() {
    case $1 in
        mirrors.tuna.tsinghua.edu.cn) printf '清华大学 TUNA' ;;
        mirrors.ustc.edu.cn) printf '中国科学技术大学' ;;
        mirrors.aliyun.com) printf '阿里云' ;;
        mirrors.nju.edu.cn) printf '南京大学' ;;
        mirrors.bfsu.edu.cn) printf '北京外国语大学' ;;
        mirrors.pku.edu.cn) printf '北京大学' ;;
        mirrors.sjtu.edu.cn) printf '上海交通大学' ;;
        mirrors.zju.edu.cn) printf '浙江大学' ;;
        mirrors.hit.edu.cn) printf '哈尔滨工业大学' ;;
        mirrors.cqu.edu.cn) printf '重庆大学' ;;
        mirrors.iscas.ac.cn) printf '中科院软件所' ;;
        mirrors.sustech.edu.cn) printf '南方科技大学' ;;
        mirrors.njupt.edu.cn) printf '南京邮电大学' ;;
        mirrors.qlu.edu.cn) printf '齐鲁工业大学' ;;
        mirrors.huaweicloud.com) printf '华为云' ;;
        mirrors.cloud.tencent.com) printf '腾讯云' ;;
        *) printf '' ;;
    esac
}

# termux_group_name <group>: localized display name for a Termux mirror group.
termux_group_name() {
    case $1 in
        all)
            zt_pick \
                en='All mirrors group' \
                zh='全部镜像组' \
                fr='Groupe tous les miroirs' \
                id='Grup semua cermin' \
                ja='すべてのミラーグループ' \
                ko='전체 미러 그룹' ;;
        asia)
            zt_pick \
                en='Asia mirror group' \
                zh='亚洲镜像组' \
                fr='Groupe de miroirs Asie' \
                id='Grup cermin Asia' \
                ja='アジアミラーグループ' \
                ko='아시아 미러 그룹' ;;
        china|chinese_mainland)
            zt_pick \
                en='China mirror group' \
                zh='中国大陆镜像组' \
                fr='Groupe de miroirs Chine' \
                id='Grup cermin Tiongkok' \
                ja='中国ミラーグループ' \
                ko='중국 미러 그룹' ;;
        east_asia|east-asia)
            zt_pick \
                en='East Asia mirror group' \
                zh='东亚镜像组' \
                fr='Groupe de miroirs Asie de l’Est' \
                id='Grup cermin Asia Timur' \
                ja='東アジアミラーグループ' \
                ko='동아시아 미러 그룹' ;;
        southeast_asia|southeast-asia)
            zt_pick \
                en='Southeast Asia mirror group' \
                zh='东南亚镜像组' \
                fr='Groupe de miroirs Asie du Sud-Est' \
                id='Grup cermin Asia Tenggara' \
                ja='東南アジアミラーグループ' \
                ko='동남아시아 미러 그룹' ;;
        south_asia|south-asia)
            zt_pick \
                en='South Asia mirror group' \
                zh='南亚镜像组' \
                fr='Groupe de miroirs Asie du Sud' \
                id='Grup cermin Asia Selatan' \
                ja='南アジアミラーグループ' \
                ko='남아시아 미러 그룹' ;;
        west_asia|west-asia|middle_east|middle-east)
            zt_pick \
                en='West Asia mirror group' \
                zh='西亚镜像组' \
                fr='Groupe de miroirs Asie de l’Ouest' \
                id='Grup cermin Asia Barat' \
                ja='西アジアミラーグループ' \
                ko='서아시아 미러 그룹' ;;
        central_asia|central-asia)
            zt_pick \
                en='Central Asia mirror group' \
                zh='中亚镜像组' \
                fr='Groupe de miroirs Asie centrale' \
                id='Grup cermin Asia Tengah' \
                ja='中央アジアミラーグループ' \
                ko='중앙아시아 미러 그룹' ;;
        europe)
            zt_pick \
                en='Europe mirror group' \
                zh='欧洲镜像组' \
                fr='Groupe de miroirs Europe' \
                id='Grup cermin Eropa' \
                ja='ヨーロッパミラーグループ' \
                ko='유럽 미러 그룹' ;;
        north_america|north-america)
            zt_pick \
                en='North America mirror group' \
                zh='北美洲镜像组' \
                fr='Groupe de miroirs Amérique du Nord' \
                id='Grup cermin Amerika Utara' \
                ja='北米ミラーグループ' \
                ko='북미 미러 그룹' ;;
        south_america|south-america|latin_america|latin-america)
            zt_pick \
                en='South America mirror group' \
                zh='南美洲镜像组' \
                fr='Groupe de miroirs Amérique du Sud' \
                id='Grup cermin Amerika Selatan' \
                ja='南米ミラーグループ' \
                ko='남미 미러 그룹' ;;
        oceania)
            zt_pick \
                en='Oceania mirror group' \
                zh='大洋洲镜像组' \
                fr='Groupe de miroirs Océanie' \
                id='Grup cermin Oseania' \
                ja='オセアニアミラーグループ' \
                ko='오세아니아 미러 그룹' ;;
        africa)
            zt_pick \
                en='Africa mirror group' \
                zh='非洲镜像组' \
                fr='Groupe de miroirs Afrique' \
                id='Grup cermin Afrika' \
                ja='アフリカミラーグループ' \
                ko='아프리카 미러 그룹' ;;
        russia)
            zt_pick \
                en='Russia mirror group' \
                zh='俄罗斯镜像组' \
                fr='Groupe de miroirs Russie' \
                id='Grup cermin Rusia' \
                ja='ロシアミラーグループ' \
                ko='러시아 미러 그룹' ;;
        *)
            _tgn_clean=$(printf '%s' "$1" | tr '_-' '  ')
            zt_pick \
                en="$_tgn_clean mirror group" \
                zh="${_tgn_clean}镜像组" \
                fr="Groupe de miroirs $_tgn_clean" \
                id="Grup cermin $_tgn_clean" \
                ja="${_tgn_clean}ミラーグループ" \
                ko="${_tgn_clean} 미러 그룹" ;;
    esac
}

# termux_entries: "id|region|label|zh_label|..." for mirror groups, default, and host files.
termux_entries() {
    _te_root="$TERMUX_ETC/mirrors"
    [ -d "$_te_root" ] || return 1
    for _te_g in "$_te_root"/*; do
        [ -d "$_te_g" ] || continue
        _te_gname=${_te_g##*/}
        _te_glabel=$(termux_group_name "$_te_gname")
        _te_greg=$_te_gname
        case $_te_gname in
            north_america) _te_greg='north-america' ;;
            south_america|latin_america|latin-america) _te_greg='south-america' ;;
            china|chinese_mainland) _te_greg='china' ;;
            russia|east_asia|east-asia|southeast_asia|southeast-asia|south_asia|south-asia|west_asia|west-asia|middle_east|middle-east|central_asia|central-asia) _te_greg='asia' ;;
            all) _te_greg='global' ;;
        esac
        printf '%s|%s|%s|%s|group=1\n' "$_te_gname" "$_te_greg" "$_te_glabel" "$_te_glabel"
    done
    awk -f "$ZT_PLUGIN_DIR/scripts/termux-entries.awk" \
        "$_te_root/default" "$_te_root"/*/* 2>/dev/null
}

# ---------- refresh ----------

# refresh_index: the distribution's index refresh; emits progress events.
refresh_index() {
    case " $ZT_OS_ID_LIKE $ZT_OS_ID " in
        *" termux "*) pm apt-get -o Acquire::http::Timeout=15 -o Acquire::https::Timeout=15 update ;;
        *" debian "*|*" ubuntu "*) pm apt-get -o Acquire::http::Timeout=15 -o Acquire::https::Timeout=15 update ;;
        *" alpine "*) pm apk update ;;
        *" arch "*) pm pacman -Syy ;;
        *" fedora "*|*" rocky "*|*" openeuler "*) pm dnf makecache ;;
        *" opensuse "*|*" suse "*) pm zypper refresh ;;
        *" void "*) pm xbps-install -S ;;
        *) return 1 ;;
    esac
}

# ---------- family, current mirror, switch ----------

MIR_FAMILY=

# Maps this environment to a mirror family.
detect_family() {
    case " $ZT_OS_ID_LIKE $ZT_OS_ID " in
        *" termux "*) MIR_FAMILY=termux ;;
        *" debian "*|*" ubuntu "*) MIR_FAMILY=apt ;;
        *" alpine "*) MIR_FAMILY=apk ;;
        *" arch "*) MIR_FAMILY=pacman ;;
        # rocky before fedora: Rocky's ID_LIKE contains "fedora".
        *" rocky "*) MIR_FAMILY=rocky ;;
        *" fedora "*) MIR_FAMILY=fedora ;;
        *" openeuler "*) MIR_FAMILY=openeuler ;;
        *" opensuse "*) MIR_FAMILY=opensuse ;;
        *" void "*) MIR_FAMILY=void ;;
        *) return 1 ;;
    esac
    return 0
}

# Every debian/ubuntu/kali word in ID_LIKE + ID.
apt_prefixes() {
    _ap_out=
    for _ap_w in $ZT_OS_ID_LIKE $ZT_OS_ID; do
        case $_ap_w in
            debian|ubuntu|kali)
                case " $_ap_out " in *" $_ap_w "*) ;; *) _ap_out="$_ap_out $_ap_w" ;; esac ;;
        esac
    done
    printf '%s' "${_ap_out# }"
}

# entry_line <id>: the all_entries line whose id field equals $1.
entry_line() {
    all_entries | awk -F'|' -v id="$1" '$1 == id { print; exit }'
}

# current_entry: prints the id of the currently configured mirror.
current_entry() {
    case $MIR_FAMILY in
        apt)
            _ce_h=$(current_apt_authority) || return 0
            all_entries | while IFS= read -r _ce_line; do
                case $_ce_line in ''|\#*) continue ;; esac
                _ce_r=$(mirror_field "$_ce_line" repo) || continue
                [ "$(uri_host "$_ce_r")" = "$_ce_h" ] && { printf '%s' "$(printf '%s' "$_ce_line" | cut -d'|' -f1)"; break; }
            done ;;
        pacman)
            _ce_s=$(current_pacman_server) || return 0
            all_entries | while IFS= read -r _ce_line; do
                case $_ce_line in ''|\#*) continue ;; esac
                [ "$(mirror_field "$_ce_line" server)" = "$_ce_s" ] && { printf '%s' "$(printf '%s' "$_ce_line" | cut -d'|' -f1)"; break; }
            done ;;
        apk)
            _ce_h=$(current_alpine_authority) || return 0
            _ce_v=$(apk_version_dir)
            all_entries | while IFS= read -r _ce_line; do
                case $_ce_line in ''|\#*) continue ;; esac
                _ce_m=$(mirror_field "$_ce_line" main) || continue
                _ce_m=$(printf '%s' "$_ce_m" | sed "s/@V@/$_ce_v/g")
                [ "$(uri_host "$_ce_m")" = "$_ce_h" ] && { printf '%s' "$(printf '%s' "$_ce_line" | cut -d'|' -f1)"; break; }
            done ;;
        fedora)
            _ce_b=$(current_baseurl $(repo_files_yum)) || {
                fedora_has_metalink && printf 'official'
                return 0
            }
            entry_for_root "$_ce_b" root ;;
        rocky)
            _ce_b=$(current_baseurl $(repo_files_yum)) || {
                rocky_has_mirrorlist && printf 'official'
                return 0
            }
            entry_for_root "$_ce_b" root ;;
        opensuse)
            _ce_b=$(current_baseurl $(repo_files_zypp)) || return 0
            entry_for_root "$_ce_b" root ;;
        openeuler)
            _ce_b=$(current_baseurl $(repo_files_yum)) || return 0
            entry_for_root "$_ce_b" root ;;
        void)
            _ce_u=$(current_xbps_url) || return 0
            entry_for_root "$_ce_u" root ;;
        termux)
            _ce_t=$(termux_current_target) || _ce_t=''
            if [ -n "$_ce_t" ] && [ -e "$TERMUX_ETC/mirrors/$_ce_t" ]; then
                printf '%s' "$_ce_t"
                return 0
            fi
            _ce_m=$(termux_current_main) || return 0
            all_entries | while IFS= read -r _ce_line; do
                case $_ce_line in ''|\#*) continue ;; esac
                _ce_e=$(mirror_field "$_ce_line" main) || continue
                # sources.list keeps a trailing slash the mirror file lacks.
                [ "${_ce_e%/}" = "${_ce_m%/}" ] && { printf '%s' "$(printf '%s' "$_ce_line" | cut -d'|' -f1)"; break; }
            done ;;
    esac
}

# verify_current <id> <entry line>: true when config matches the choice.
verify_current() {
    _vc_id=$1 _vc_line=$2 _vc_root=$(mirror_field "$2" root)
    case $MIR_FAMILY in
        fedora|rocky)
            case $_vc_line in
                *metalink*|*mirrorlist*)
                    case $MIR_FAMILY in
                        fedora) fedora_has_metalink ;;
                        *) rocky_has_mirrorlist ;;
                    esac ;;
                *) _vc_b=$(current_baseurl $(repo_files_yum))
                   case $_vc_b in "$_vc_root"/*|"$_vc_root") return 0 ;; *) return 1 ;; esac ;;
            esac ;;
        *) [ "$(current_entry)" = "$_vc_id" ] ;;
    esac
}

# apply_entry <id> <entry line>: switch the environment to this mirror.
apply_entry() {
    _ae_id=$1 _ae_line=$2
    case $MIR_FAMILY in
        apt)
            apt_apply_authority "$(mirror_field "$_ae_line" repo)" "$(apt_prefixes)" ;;
        pacman)
            pacman_write_mirrorlist "$_ae_id" ;;
        apk)
            apk_write_repositories "$_ae_id" ;;
        fedora)
            case $_ae_line in
                *metalink*) plugin_restore ;;
                *) fedora_apply_root "$(mirror_field "$_ae_line" root)" ;;
            esac ;;
        rocky)
            case $_ae_line in
                *mirrorlist*) plugin_restore ;;
                *) fedora_apply_root "$(mirror_field "$_ae_line" root)" '$contentdir' ;;
            esac ;;
        opensuse)
            repo_swap_apply \
                'http://download.opensuse.org|https://download.opensuse.org|http://cdn.opensuse.org|https://cdn.opensuse.org' \
                "$(known_roots 'http://download.opensuse.org|https://download.opensuse.org|http://cdn.opensuse.org|https://cdn.opensuse.org')" \
                "$(mirror_field "$_ae_line" root)" \
                'baseurl|gpgkey' $(repo_files_zypp) ;;
        openeuler)
            repo_swap_apply \
                'https://repo.openeuler.org' \
                "$(known_roots 'https://repo.openeuler.org')" \
                "$(mirror_field "$_ae_line" root)" \
                'baseurl|gpgkey' $(repo_files_yum) ;;
        void)
            _ae_off='https://repo-default.voidlinux.org|http://repo-default.voidlinux.org'
            xbps_apply_root "$_ae_off" "$(known_roots "$_ae_off")" \
                "$(mirror_field "$_ae_line" root)" 'repository' ;;
        termux)
            termux_apply "$_ae_id" ;;
        *) return 1 ;;
    esac
}

backup_paths() {
    case $MIR_FAMILY in
        apt) plugin_backup /etc/apt/sources.list /etc/apt/sources.list.d ;;
        pacman) plugin_backup /etc/pacman.d/mirrorlist ;;
        apk) plugin_backup /etc/apk/repositories ;;
        fedora|rocky|openeuler) plugin_backup /etc/yum.repos.d /etc/dnf/repos.d \
            /usr/share/dnf5/repos.d /usr/share/dnf/repos.d \
            /usr/lib/dnf*/repos.d /usr/lib64/dnf*/repos.d ;;
        opensuse) plugin_backup /etc/zypp/repos.d ;;
        void) plugin_backup /etc/xbps.d /usr/share/xbps.d ;;
        termux) plugin_backup "$TERMUX_PREFIX/etc/apt/sources.list" \
            "$TERMUX_ETC/chosen_mirrors" ;;
    esac
}

restore_state() {
    case $MIR_FAMILY in
        void) rm -f /etc/xbps.d/*-repository-*.conf 2>/dev/null ;;
        termux) rm -f "$TERMUX_ETC/chosen_mirrors" 2>/dev/null ;;
    esac
    plugin_restore
}

pick_unsupported() {
    zt_pick \
        en='This distribution is not supported.' \
        zh='不支持此发行版。' \
        fr='Cette distribution n’est pas prise en charge.' \
        id='Distribusi ini tidak didukung.' \
        ja='このディストリビューションには対応していません。' \
        ko='이 배포판은 지원되지 않습니다.'
}

# perform_switch <id>: switches mirror, prints status/progress, sets SWITCH_MSG on
# success (or calls zt_fail and returns 1 on failure).
SWITCH_MSG=
perform_switch() {
    _ps_item=$1
    _ps_line=$(entry_line "$_ps_item")
    if [ -z "$_ps_line" ]; then
        zt_fail "$(zt_pick \
            en='Unknown mirror.' \
            zh='未知的镜像。' \
            fr='Miroir inconnu.' \
            id='Cermin tidak dikenal.' \
            ja='不明なミラーです。' \
            ko='알 수 없는 미러입니다.')"
        return 1
    fi
    _ps_label=$(localized_label "$_ps_line")
    zt_status "$(zt_pick \
        en="Switching to $_ps_label…" \
        zh="正在切换到 $_ps_label……" \
        fr="Bascule vers $_ps_label…" \
        id="Beralih ke $_ps_label…" \
        ja="$_ps_label に切り替え中…" \
        ko="$_ps_label(으)로 전환하는 중…")"
    zt_progress 0.2
    if ! backup_paths; then
        zt_fail "$(zt_pick \
            en='Could not prepare the change.' \
            zh='无法准备更改。' \
            fr='Impossible de préparer la modification.' \
            id='Tidak dapat menyiapkan perubahan.' \
            ja='変更の準備ができませんでした。' \
            ko='변경을 준비할 수 없습니다.')"
        return 1
    fi
    if ! apply_entry "$_ps_item" "$_ps_line" || ! verify_current "$_ps_item" "$_ps_line"; then
        restore_state
        zt_fail "$(zt_pick \
            en="Could not switch to $_ps_label. The previous configuration was restored." \
            zh="无法切换到 $_ps_label，已恢复原配置。" \
            fr="Impossible de basculer vers $_ps_label. La configuration précédente a été restaurée." \
            id="Tidak dapat beralih ke $_ps_label. Konfigurasi sebelumnya dipulihkan." \
            ja="$_ps_label に切り替えられませんでした。以前の設定に戻しました。" \
            ko="$_ps_label(으)로 전환할 수 없습니다. 이전 설정을 복원했습니다.")"
        return 1
    fi
    zt_progress 0.75
    printf '%s\n' "$_ps_item" > "$ZT_PLUGIN_DATA/current_${ZT_ENV_ID}" 2>/dev/null || true
    zt_status "$(zt_pick \
        en='Refreshing the package index…' \
        zh='正在刷新软件包索引……' \
        fr='Actualisation de l’index des paquets…' \
        id='Memperbarui indeks paket…' \
        ja='パッケージインデックスを更新中…' \
        ko='패키지 인덱스를 새로 고치는 중…')"
    if ! refresh_index; then
        SWITCH_MSG=$(zt_pick \
            en="Mirror set to $_ps_label, but refreshing the package index failed. Check the network and run the update again." \
            zh="镜像已设为 $_ps_label，但刷新软件包索引失败。请检查网络后重试。" \
            fr="Miroir défini sur $_ps_label, mais l’actualisation de l’index a échoué. Vérifiez le réseau et réessayez." \
            id="Cermin diatur ke $_ps_label, tetapi pembaruan indeks paket gagal. Periksa jaringan lalu coba lagi." \
            ja="ミラーを $_ps_label に設定しましたが、パッケージインデックスの更新に失敗しました。ネットワークを確認して再試行してください。" \
            ko="미러가 $_ps_label(으)로 설정되었지만 패키지 인덱스 새로 고침에 실패했습니다. 네트워크를 확인하고 다시 시도하세요.")
        return 0
    fi
    zt_progress 1
    SWITCH_MSG=$(zt_pick \
        en="Mirror set to $_ps_label." \
        zh="镜像已设为 $_ps_label。" \
        fr="Miroir défini sur $_ps_label." \
        id="Cermin diatur ke $_ps_label." \
        ja="ミラーを $_ps_label に設定しました。" \
        ko="미러가 $_ps_label(으)로 설정되었습니다.")
    return 0
}

# item_json <id> <title> <subtitle> [selected]
item_json() {
    _ij_sel=''
    [ "$4" = selected ] && _ij_sel=',"selected":true'
    printf '{"id":%s,"title":%s,"subtitle":%s%s}' \
        "$(zt_json_string "$1")" \
        "$(zt_json_string "$2")" \
        "$(zt_json_string "$3")" \
        "$_ij_sel"
}

_pick_official_default() {
    zt_pick \
        en='Official default' \
        zh='官方默认' \
        fr='Par défaut officiel' \
        id='Default resmi' \
        ja='公式デフォルト' \
        ko='공식 기본값'
}

_pick_group_sub() {
    zt_pick \
        en='Auto-rotate' \
        zh='自动轮换' \
        fr='Rotation auto' \
        id='Rotasi otomatis' \
        ja='自動ローテーション' \
        ko='자동 순환'
}

_pick_group_rec_sub() {
    zt_pick \
        en='Auto-rotate · Recommended' \
        zh='自动轮换 · 推荐' \
        fr='Rotation auto · Recommandé' \
        id='Rotasi otomatis · Disarankan' \
        ja='自動ローテーション · 推奨' \
        ko='자동 순환 · 권장'
}

_pick_unreachable() {
    zt_pick \
        en='Unreachable' \
        zh='无法连接' \
        fr='Inaccessible' \
        id='Tidak dapat dijangkau' \
        ja='接続不可' \
        ko='연결할 수 없음'
}

# Writes sorted state to $2 and the page's flat items array to $3. Reads raw
# state lines from $1: idx\tid\tregion\tstatus\tms\tline.
# $4 = current entry id, $5 = user region (sort order), $6 = recommended region,
# $7 = measurement done (collapse unreachable rows), $8 = mode ("fails" lists only
# the unreachable rows, for the unreachable page).
build_sorted_items() {
    _bsi_state=$1 _bsi_snap=$2 _bsi_out=$3 _bsi_cur=$4 _bsi_ureg=$5 _bsi_kreg=$6 \
        _bsi_done=${7:-0} _bsi_mode=${8:-}
    _bsi_is_zh=0
    case $ZT_LOCALE in zh|zh-*) _bsi_is_zh=1 ;; esac

    _bsi_r_global=$(region_name global)
    _bsi_r_asia=$(region_name asia)
    _bsi_r_europe=$(region_name europe)
    _bsi_r_na=$(region_name north-america)
    _bsi_r_sa=$(region_name south-america)
    _bsi_r_oc=$(region_name oceania)
    _bsi_r_af=$(region_name africa)
    _bsi_r_cn=$(region_name china)
    _bsi_r_ru=$(region_name russia)
    _bsi_r_all=$(region_name all)
    _bsi_sub_grp=$(_pick_group_sub)
    _bsi_sub_grp_rec=$(_pick_group_rec_sub)
    _bsi_sub_off=$(_pick_official_default)
    _bsi_sub_fail=$(_pick_unreachable)

    awk -F'\t' -v OFS='\t' -v ureg="$_bsi_ureg" -v kreg="$_bsi_kreg" '
        {
            idx=$1; id=$2; reg=$3; st=$4; ms=$5; line=$6
            tier=3; sub_t=0; sms=ms
            if (st == "group") {
                tier=0
                sub_t = (reg == kreg) ? 0 : (reg == ureg ? 1 : (reg == "global" ? 2 : 3))
            } else if (st == "official") {
                tier=2; sub_t=1
            } else if (st == "fail") {
                tier=4; sub_t=0
            } else {
                tier = (reg == ureg) ? 1 : (reg == "global" ? 2 : 3)
            }
            if (st == "pending") sms = 900000 + idx
            print tier, sub_t, sms, idx, id, reg, st, line
        }
    ' "$_bsi_state" | sort -t'	' -k1,1n -k2,2n -k3,3n -k4,4n | \
    awk -F'\t' -v OFS='\t' \
        -v cur="$_bsi_cur" \
        -v is_zh="$_bsi_is_zh" \
        -v r_global="$_bsi_r_global" \
        -v r_asia="$_bsi_r_asia" \
        -v r_europe="$_bsi_r_europe" \
        -v r_na="$_bsi_r_na" \
        -v r_sa="$_bsi_r_sa" \
        -v r_oc="$_bsi_r_oc" \
        -v r_af="$_bsi_r_af" \
        -v r_cn="$_bsi_r_cn" \
        -v r_ru="$_bsi_r_ru" \
        -v r_all="$_bsi_r_all" \
        -v sub_grp="$_bsi_sub_grp" \
        -v sub_grp_rec="$_bsi_sub_grp_rec" \
        -v sub_off="$_bsi_sub_off" \
        -v sub_fail="$_bsi_sub_fail" \
        -v kreg="$_bsi_kreg" \
        -v done="$_bsi_done" \
        -v mode="$_bsi_mode" \
        -v snap_file="$_bsi_snap.tmp.$$" \
        -v items_file="$_bsi_out" \
        -f "$ZT_PLUGIN_DIR/scripts/build-items.awk"
    # The temp name carries the pid: the resident mirrors script and a one-shot
    # page script can rebuild the same measure file at the same time.
    mv "$_bsi_snap.tmp.$$" "$_bsi_snap"
}
