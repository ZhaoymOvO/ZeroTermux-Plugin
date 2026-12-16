#!/bin/sh
# dev.zerotermux.mirrors — answers ui.load (resident: streams items as
# latency probes finish) and ui.event for pages/mirrors.json.
. "$ZT_PLUGIN_LIB"
. "$ZT_PLUGIN_DIR/scripts/lib.sh"

_pick_cant_switch() {
    zt_pick \
        en='This mirror is unreachable.' \
        zh='该镜像无法连接。' \
        fr='Ce miroir est inaccessible.' \
        id='Cermin ini tidak dapat dijangkau.' \
        ja='このミラーには接続できません。' \
        ko='이 미러에는 연결할 수 없습니다.'
}

_pick_progress_msg() {
    _ppm_done=$1 _ppm_total=$2
    zt_pick \
        en="Measured $_ppm_done / $_ppm_total" \
        zh="已测 $_ppm_done / $_ppm_total" \
        fr="Mesuré $_ppm_done / $_ppm_total" \
        id="Diukur $_ppm_done / $_ppm_total" \
        ja="測定済み $_ppm_done / $_ppm_total" \
        ko="측정됨 $_ppm_done / $_ppm_total"
}

_pick_done_msg() {
    _pdm_total=$1
    if [ "$_pdm_total" -eq 1 ]; then
        zt_pick \
            en='Measured 1 mirror' \
            zh='已测完 1 个镜像' \
            fr='1 miroir mesuré' \
            id='1 cermin selesai diukur' \
            ja='1 件のミラーを測定しました' \
            ko='미러 1개 측정 완료'
    else
        zt_pick \
            en="Measured $_pdm_total mirrors" \
            zh="已测完 $_pdm_total 个镜像" \
            fr="$_pdm_total miroirs mesurés" \
            id="$_pdm_total cermin selesai diukur" \
            ja="$_pdm_total 件のミラーを測定しました" \
            ko="미러 ${_pdm_total}개 측정 완료"
    fi
}

# $1 = number of unreachable mirrors; the entry row's trailing value.
_pick_unreach_count() {
    if [ "$1" -eq 1 ]; then
        zt_pick \
            en='1 mirror' \
            zh='1 个' \
            fr='1 miroir' \
            id='1 cermin' \
            ja='1 件' \
            ko='1개'
    else
        zt_pick \
            en="$1 mirrors" \
            zh="$1 个" \
            fr="$1 miroirs" \
            id="$1 cermin" \
            ja="$1 件" \
            ko="$1개"
    fi
}

_pick_custom_unset() {
    zt_pick \
        en='Custom or unset' \
        zh='自定义或未设置' \
        fr='Personnalisé ou non défini' \
        id='Khusus atau belum diatur' \
        ja='カスタムまたは未設定' \
        ko='사용자 지정 또는 설정되지 않음'
}

# Prints the localized label for a mirror entry id; an empty id means unset.
_current_label() {
    if [ -n "$1" ]; then
        _ctl=$(entry_line "$1")
        if [ -n "$_ctl" ]; then
            localized_label "$_ctl"
        else
            printf '%s' "$1"
        fi
    else
        _pick_custom_unset
    fi
}

# Waits for running probes, merges completed results into state, and pushes UI update.
# Usage: flush_probe_batch <state> <snap> <items_out> <tmp_dir> <cur> <ureg> <kreg> <total> [final]
flush_probe_batch() {
    _fpb_state=$1 _fpb_snap=$2 _fpb_out=$3 _fpb_tmp=$4
    _fpb_cur=$5 _fpb_ureg=$6 _fpb_kreg=$7 _fpb_total=$8 _fpb_final=${9:-0}
    wait 2>/dev/null
    _fpb_new="$_fpb_tmp/state.new"
    : > "$_fpb_new"
    _fpb_measured=0
    while IFS='	' read -r _s_idx _s_id _s_reg _s_st _s_ms _s_line; do
        if [ -f "$_fpb_tmp/p.$_s_idx" ]; then
            read -r _p_st _p_ms < "$_fpb_tmp/p.$_s_idx"
            _fpb_measured=$(expr "$_fpb_measured" + 1)
            printf '%s\t%s\t%s\t%s\t%s\t%s\n' \
                "$_s_idx" "$_s_id" "$_s_reg" "$_p_st" "$_p_ms" "$_s_line" >> "$_fpb_new"
        else
            printf '%s\t%s\t%s\t%s\t%s\t%s\n' \
                "$_s_idx" "$_s_id" "$_s_reg" "$_s_st" "$_s_ms" "$_s_line" >> "$_fpb_new"
        fi
    done < "$_fpb_state"
    mv "$_fpb_new" "$_fpb_state"
    [ -f "$ZT_PLUGIN_DATA/current_${ZT_ENV_ID}" ] && _fpb_cur=$(cat "$ZT_PLUGIN_DATA/current_${ZT_ENV_ID}")
    _fpb_done_now=0
    if [ "$_fpb_final" -eq 1 ] || [ "$_fpb_measured" -ge "$_fpb_total" ]; then
        _fpb_done_now=1
    fi
    build_sorted_items "$_fpb_state" "$_fpb_snap" "$_fpb_out" "$_fpb_cur" "$_fpb_ureg" "$_fpb_kreg" \
        "$_fpb_done_now"
    _fpb_items=$(cat "$_fpb_out")
    # The unreachable entry only appears once measuring is done and a row failed,
    # and the fastest button hides once measuring is done with no reachable mirror;
    # `false` is the app's way of hiding an action or buttons row.
    _fpb_ujson=false
    _fpb_fjson=true
    if [ "$_fpb_done_now" -eq 1 ]; then
        _fpb_fails=$(awk -F'	' '$4 == "fail" { c++ } END { print c+0 }' "$_fpb_snap")
        if [ "$_fpb_fails" -gt 0 ]; then
            _fpb_ujson=$(zt_json_string "$(_pick_unreach_count "$_fpb_fails")")
        fi
        _fpb_oks=$(awk -F'	' '$4 == "ok" { c++ } END { print c+0 }' "$_fpb_snap")
        if [ "$_fpb_oks" -eq 0 ]; then
            _fpb_fjson=false
        fi
    fi
    if [ "$_fpb_done_now" -eq 1 ]; then
        _fpb_msg=$(_pick_done_msg "$_fpb_total")
        _FPB_SENT_DONE=1
    else
        _fpb_msg=$(_pick_progress_msg "$_fpb_measured" "$_fpb_total")
    fi
    printf '{"ui":{"items":%s,"values":{"unreachable":%s,"fastest":%s},"message":%s}}\n' \
        "$_fpb_items" "$_fpb_ujson" "$_fpb_fjson" "$(zt_json_string "$_fpb_msg")"
}

case $ZT_KIND in
    ui.load)
        cat >/dev/null
        detect_family || { zt_fail "$(pick_unsupported)"; exit 0; }
        mkdir -p "$ZT_PLUGIN_DATA" 2>/dev/null || true
        [ "$MIR_FAMILY" = termux ] && { MM_PARALLEL=24; MM_TIMEOUT=4; }

        _cur=$(current_entry)
        printf '%s\n' "$_cur" > "$ZT_PLUGIN_DATA/current_${ZT_ENV_ID}" 2>/dev/null || true
        _cur_label=$(_current_label "$_cur")

        _ureg=$(user_region)
        _kreg=$(recommended_region)
        _mm_tmp=$(mktemp -d "${TMPDIR:-/tmp}/ztmir.XXXXXX") || exit 1
        trap 'rm -rf "$_mm_tmp"; exit 0' TERM INT EXIT

        _state="$_mm_tmp/state"
        _snap="$ZT_PLUGIN_DATA/measure_${ZT_ENV_ID}"
        _done_flag="$ZT_PLUGIN_DATA/measure_done_${ZT_ENV_ID}"
        printf '0\n' > "$_done_flag"
        : > "$_state"
        all_entries | awk -F'|' -v OFS='\t' '
            /^[ \t]*$/ || /^[ \t]*#/ { next }
            {
                idx++
                st = "official"
                rest = $5
                if (rest ~ /(^|[ \t])group=/) st = "group"
                else if (rest ~ /(^|[ \t])(repo|root)=http/ || rest ~ /(^|[ \t])(server|main|community)=/) st = "pending"
                print idx, $1, $2, st, 0, $0
            }
        ' > "$_state"

        if [ ! -s "$_state" ]; then
            zt_fail "$(pick_unsupported)"
            exit 0
        fi

        _items_out="$_mm_tmp/items"
        build_sorted_items "$_state" "$_snap" "$_items_out" "$_cur" "$_ureg" "$_kreg"
        _items=$(cat "$_items_out")

        _msg_part=''
        _just="$ZT_PLUGIN_DATA/just_switched_${ZT_ENV_ID}"
        if [ -f "$_just" ]; then
            _jmsg=$(cat "$_just")
            rm -f "$_just"
            [ -n "$_jmsg" ] && _msg_part=",\"message\":$(zt_json_string "$_jmsg")"
        fi

        printf '{"ok":true,"values":{"current":%s,"unreachable":false},"items":%s%s}\n' \
            "$(zt_json_string "$_cur_label")" "$_items" "$_msg_part"

        # Probe in sorted region order so the user's local mirrors appear first.
        _probes="$_mm_tmp/probes"
        awk -F'\t' '$4 == "pending" { print }' "$_snap" > "$_probes"
        _total=$(wc -l < "$_probes" | tr -d ' ')
        _FPB_SENT_DONE=0
        if [ "$_total" -gt 0 ]; then
            _batch=0
            _par=${MM_PARALLEL:-12}
            while IFS='	' read -r _idx _id _reg _st _ms _line; do
                _probe=$(probe_one "$_line") || continue
                (
                    _res=$(measure_url_ms "$_probe")
                    if [ -n "$_res" ]; then
                        printf 'ok\t%s\n' "$_res" > "$_mm_tmp/p.$_idx"
                    else
                        printf 'fail\t999999\n' > "$_mm_tmp/p.$_idx"
                    fi
                ) &
                _batch=$(expr "$_batch" + 1)
                if [ "$_batch" -ge "$_par" ]; then
                    _batch=0
                    flush_probe_batch "$_state" "$_snap" "$_items_out" "$_mm_tmp" "$_cur" "$_ureg" "$_kreg" "$_total" 0
                fi
            done < "$_probes"

            if [ "$_batch" -gt 0 ] || [ "$_FPB_SENT_DONE" -eq 0 ]; then
                flush_probe_batch "$_state" "$_snap" "$_items_out" "$_mm_tmp" "$_cur" "$_ureg" "$_kreg" "$_total" 1
            fi
        fi
        printf '1\n' > "$_done_flag"

        # Stay resident until the page closes and the app stops this process.
        while :; do sleep 60; done
        ;;

    ui.event)
        cat >/dev/null
        detect_family || { zt_fail "$(pick_unsupported)"; exit 0; }
        mkdir -p "$ZT_PLUGIN_DATA" 2>/dev/null || true

        case $ZT_VALUE_component in
            fastest)
                _snap="$ZT_PLUGIN_DATA/measure_${ZT_ENV_ID}"
                _done_flag="$ZT_PLUGIN_DATA/measure_done_${ZT_ENV_ID}"
                _waited=0
                while [ "$_waited" -lt 20 ]; do
                    _has_ok=$(awk -F'\t' '$4 == "ok" { c++ } END { print c+0 }' "$_snap" 2>/dev/null)
                    [ "$_has_ok" -gt 0 ] && break
                    [ "$(cat "$_done_flag" 2>/dev/null)" = "1" ] && break
                    sleep 1
                    _waited=$(expr "$_waited" + 1)
                done

                _best=$(awk -F'\t' '$4 == "ok" { print $5 "\t" $2 }' "$_snap" 2>/dev/null | sort -n | head -n 1)
                _avail=$(awk -F'\t' '$4 == "ok" { c++ } END { print c+0 }' "$_snap" 2>/dev/null)
                if [ -z "$_best" ] || [ "$_avail" -eq 0 ]; then
                    zt_fail "$(zt_pick \
                        en='No reachable mirrors. Check your network and try again.' \
                        zh='没有可用的镜像，请检查网络后重试。' \
                        fr='Aucun miroir accessible. Vérifiez votre réseau et réessayez.' \
                        id='Tidak ada cermin yang dapat dijangkau. Periksa jaringan lalu coba lagi.' \
                        ja='接続可能なミラーがありません。ネットワークを確認して再試行してください。' \
                        ko='연결할 수 있는 미러가 없습니다. 네트워크를 확인한 뒤 다시 시도하세요.')"
                    exit 0
                fi
                _best_ms=${_best%%	*}
                _best_id=${_best#*	}
                printf '%s\t%s\t%s\n' "$_best_id" "$_best_ms" "$_avail" > "$ZT_PLUGIN_DATA/pending_${ZT_ENV_ID}"
                printf '{"ok":true,"page":"confirm-fastest"}\n'
                ;;

            mirrors)
                _item=$ZT_VALUE_item
                _snap="$ZT_PLUGIN_DATA/measure_${ZT_ENV_ID}"

                # A row still listed while probes run can already be known
                # unreachable; it must not become the new source.
                if [ -f "$_snap" ]; then
                    _st=$(awk -F'\t' -v _id="$_item" '$2 == _id { print $4; exit }' "$_snap")
                    if [ "$_st" = "fail" ]; then
                        zt_fail "$(_pick_cant_switch)"
                        exit 0
                    fi
                fi

                perform_switch "$_item" || exit 0
                _cur_label=$(_current_label "$_item")
                _tmp_dir=$(mktemp -d "${TMPDIR:-/tmp}/ztitems.XXXXXX") || exit 1
                _done_now=0
                [ "$(cat "$ZT_PLUGIN_DATA/measure_done_${ZT_ENV_ID}" 2>/dev/null)" = "1" ] && _done_now=1
                if [ -f "$_snap" ]; then
                    build_sorted_items "$_snap" "$_snap" "$_tmp_dir/items" "$_item" \
                        "$(user_region)" "$(recommended_region)" "$_done_now"
                    _items=$(cat "$_tmp_dir/items")
                else
                    _items='[]'
                fi
                rm -rf "$_tmp_dir"
                printf '{"ok":true,"values":{"current":%s},"items":%s,"message":%s}\n' \
                    "$(zt_json_string "$_cur_label")" "$_items" "$(zt_json_string "$SWITCH_MSG")"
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
