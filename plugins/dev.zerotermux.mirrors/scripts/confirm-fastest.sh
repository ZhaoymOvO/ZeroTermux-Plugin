#!/bin/sh
# dev.zerotermux.mirrors — confirmation page for "Use fastest mirror".
. "$ZT_PLUGIN_LIB"
. "$ZT_PLUGIN_DIR/scripts/lib.sh"

case $ZT_KIND in
    ui.load)
        cat >/dev/null
        mkdir -p "$ZT_PLUGIN_DATA" 2>/dev/null || true
        _pending="$ZT_PLUGIN_DATA/pending_${ZT_ENV_ID}"
        if ! detect_family; then
            zt_fail "$(pick_unsupported)"
        elif [ ! -f "$_pending" ]; then
            zt_fail "$(zt_pick \
                en='No mirror selected.' \
                zh='未选择镜像。' \
                fr='Aucun miroir sélectionné.' \
                id='Tidak ada cermin yang dipilih.' \
                ja='ミラーが選択されていません。' \
                ko='선택된 미러가 없습니다.')"
        else
            IFS='	' read -r _best_id _best_ms _avail < "$_pending"
            _line=$(entry_line "$_best_id")
            if [ -z "$_line" ]; then
                zt_fail "$(zt_pick \
                    en='Unknown mirror.' \
                    zh='未知的镜像。' \
                    fr='Miroir inconnu.' \
                    id='Cermin tidak dikenal.' \
                    ja='不明なミラーです。' \
                    ko='알 수 없는 미러입니다.')"
            else
                _label=$(localized_label "$_line")
                if [ "${_avail:-0}" -eq 1 ]; then
                    _prompt=$(zt_pick \
                        en="Only reachable mirror: $_label ($_best_ms ms). Switch to it?" \
                        zh="唯一可用的镜像：$_label（$_best_ms ms）。切换到此镜像？" \
                        fr="Seul miroir accessible : $_label ($_best_ms ms). Basculer vers celui-ci ?" \
                        id="Satu-satunya cermin yang tersedia: $_label ($_best_ms ms). Beralih ke cermin ini?" \
                        ja="唯一利用可能なミラー: $_label ($_best_ms ms)。切り替えますか？" \
                        ko="유일하게 연결 가능한 미러: $_label ($_best_ms ms). 전환할까요?")
                else
                    _prompt=$(zt_pick \
                        en="Switch to $_label ($_best_ms ms)?" \
                        zh="切换到 $_label（$_best_ms ms）？" \
                        fr="Basculer vers $_label ($_best_ms ms) ?" \
                        id="Beralih ke $_label ($_best_ms ms)?" \
                        ja="$_label ($_best_ms ms) に切り替えますか？" \
                        ko="$_label ($_best_ms ms)(으)로 전환할까요?")
                fi
                printf '{"ok":true,"values":{"prompt":%s}}\n' "$(zt_json_string "$_prompt")"
            fi
        fi

        # ui.load is a persistent call: the process must outlive its answer.
        # Exiting here races the app's response reader and can surface as
        # "the plugin script ended before it was ready".
        while :; do sleep 60; done
        ;;

    ui.event)
        cat >/dev/null
        detect_family || { zt_fail "$(pick_unsupported)"; exit 0; }
        _pending="$ZT_PLUGIN_DATA/pending_${ZT_ENV_ID}"
        if [ ! -f "$_pending" ]; then
            zt_fail "$(zt_pick \
                en='No mirror selected.' \
                zh='未选择镜像。' \
                fr='Aucun miroir sélectionné.' \
                id='Tidak ada cermin yang dipilih.' \
                ja='ミラーが選択されていません。' \
                ko='선택된 미러가 없습니다.')"
            exit 0
        fi
        IFS='	' read -r _best_id _best_ms _avail < "$_pending"
        perform_switch "$_best_id" || exit 0
        rm -f "$_pending"
        printf '%s\n' "$SWITCH_MSG" > "$ZT_PLUGIN_DATA/just_switched_${ZT_ENV_ID}"
        printf '{"ok":true,"page":"mirrors"}\n'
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
