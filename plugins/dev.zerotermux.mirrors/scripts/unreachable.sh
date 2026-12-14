#!/bin/sh
# dev.zerotermux.mirrors — answers ui.load for pages/unreachable.json: the
# mirrors whose latency probe failed, listed as plain rows. The page has no
# submit components, so ui.event never reaches this script.
. "$ZT_PLUGIN_LIB"
. "$ZT_PLUGIN_DIR/scripts/lib.sh"

# $1 = number of unreachable mirrors; the unit follows the locale.
_pick_unreach_count() {
    zt_pick \
        en="$1" \
        zh="$1 个" \
        fr="$1" \
        id="$1" \
        ja="$1 件" \
        ko="$1개"
}

_pick_no_measure() {
    zt_pick \
        en='Measurement has not run yet. Open Mirror switcher and wait for it to finish.' \
        zh='尚未测速。请打开换源助手并等待测速完成。' \
        fr='La mesure n’a pas encore eu lieu. Ouvrez Outil de changement de miroir et attendez la fin.' \
        id='Pengukuran belum berjalan. Buka Alat pengalih cermin dan tunggu hingga selesai.' \
        ja='まだ測定されていません。ミラー切り替えツールを開いて測定の完了を待ってください。' \
        ko='아직 측정되지 않았습니다. 미러 전환 도구를 열고 측정이 끝날 때까지 기다리세요.'
}

case $ZT_KIND in
    ui.load)
        cat >/dev/null
        detect_family || { zt_fail "$(pick_unsupported)"; exit 0; }
        mkdir -p "$ZT_PLUGIN_DATA" 2>/dev/null || true

        _snap="$ZT_PLUGIN_DATA/measure_${ZT_ENV_ID}"
        _count=0
        _items='[]'
        if [ -s "$_snap" ]; then
            _count=$(awk -F'	' '$4 == "fail" { c++ } END { print c+0 }' "$_snap")
            if [ "$_count" -gt 0 ]; then
                _mm_tmp=$(mktemp -d "${TMPDIR:-/tmp}/ztunreach.XXXXXX") || exit 1
                _done_now=0
                [ "$(cat "$ZT_PLUGIN_DATA/measure_done_${ZT_ENV_ID}" 2>/dev/null)" = "1" ] && _done_now=1
                build_sorted_items "$_snap" "$_snap" "$_mm_tmp/items" "" \
                    "$(user_region)" "$(recommended_region)" "$_done_now" fails
                _items=$(cat "$_mm_tmp/items")
                rm -rf "$_mm_tmp"
            fi
        fi

        if [ "$_count" -eq 0 ] && [ ! -s "$_snap" ]; then
            printf '{"ok":true,"values":{"unreachable_count":%s},"items":[],"message":%s}\n' \
                "$(zt_json_string "$(_pick_unreach_count 0)")" \
                "$(zt_json_string "$(_pick_no_measure)")"
        else
            printf '{"ok":true,"values":{"unreachable_count":%s},"items":%s}\n' \
                "$(zt_json_string "$(_pick_unreach_count "$_count")")" "$_items"
        fi
        ;;

    *)
        zt_fail "$(zt_pick \
            en='Unsupported call.' \
            zh='不支持的调用。' \
            fr='Appel non pris en charge.' \
            id='Panggilan tidak didukung.' \
            ja='サポートされていない呼び出しです。' \
            ko='지원되지 않는 호출입니다.')"
        ;;
esac
exit 0
