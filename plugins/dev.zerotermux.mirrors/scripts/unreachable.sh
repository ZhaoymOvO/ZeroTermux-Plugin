#!/bin/sh
# dev.zerotermux.mirrors — answers ui.load for pages/unreachable.json: the
# mirrors whose latency probe failed, listed as plain rows under a one-line
# description. The page has no submit components, so ui.event never reaches
# this script.
. "$ZT_PLUGIN_LIB"
. "$ZT_PLUGIN_DIR/scripts/lib.sh"

# $1 = number of unreachable mirrors; the description sentence embeds it.
_pick_unreach_desc() {
    if [ "$1" -eq 1 ]; then
        zt_pick \
            en='The following mirror could not be reached while measuring and cannot be used for now.' \
            zh='以下 1 个镜像在测速时无法连接，暂时不能使用。' \
            fr="Le miroir suivant n'a pas pu être joint pendant la mesure et ne peut pas être utilisé pour l'instant." \
            id='1 cermin berikut tidak dapat dijangkau saat pengukuran dan belum dapat digunakan.' \
            ja='測定時に接続できなかったミラーが 1 件あります。現在は使用できません。' \
            ko='측정 중 연결할 수 없었던 미러가 1개 있습니다. 지금은 사용할 수 없습니다.'
    else
        zt_pick \
            en="The following $1 mirrors could not be reached while measuring and cannot be used for now." \
            zh="以下 $1 个镜像在测速时无法连接，暂时不能使用。" \
            fr="Les $1 miroirs suivants n'ont pas pu être joints pendant la mesure et ne peuvent pas être utilisés pour l'instant." \
            id="$1 cermin berikut tidak dapat dijangkau saat pengukuran dan belum dapat digunakan." \
            ja="測定時に接続できなかったミラーが $1 件あります。現在は使用できません。" \
            ko="측정 중 연결할 수 없었던 미러가 ${1}개 있습니다. 지금은 사용할 수 없습니다."
    fi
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

_pick_all_reachable() {
    zt_pick \
        en='All mirrors are reachable.' \
        zh='所有镜像均可连接。' \
        fr='Tous les miroirs sont accessibles.' \
        id='Semua cermin dapat dijangkau.' \
        ja='すべてのミラーに接続できます。' \
        ko='모든 미러에 연결할 수 있습니다.'
}

case $ZT_KIND in
    ui.load)
        cat >/dev/null
        mkdir -p "$ZT_PLUGIN_DATA" 2>/dev/null || true

        if detect_family; then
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

            if [ ! -s "$_snap" ]; then
                printf '{"ok":true,"items":[],"message":%s}\n' \
                    "$(zt_json_string "$(_pick_no_measure)")"
            elif [ "$_count" -eq 0 ]; then
                printf '{"ok":true,"items":[],"message":%s}\n' \
                    "$(zt_json_string "$(_pick_all_reachable)")"
            else
                printf '{"ok":true,"items":%s,"message":%s}\n' \
                    "$_items" "$(zt_json_string "$(_pick_unreach_desc "$_count")")"
            fi
        else
            zt_fail "$(pick_unsupported)"
        fi

        # ui.load is a persistent call: the process must outlive its answer.
        # Exiting here races the app's response reader and can surface as
        # "the plugin script ended before it was ready".
        while :; do sleep 60; done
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
