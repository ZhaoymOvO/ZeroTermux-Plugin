#!/bin/sh
# dev.zerotermux.mirrors — answers ui.load (resident: streams items as
# latency probes finish) and ui.event for pages/mirrors.json.
. "$ZT_PLUGIN_LIB"
. "$ZT_PLUGIN_DIR/scripts/lib.sh"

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

_pick_latency_sub() {
    _pls_reg=$1 _pls_ms=$2
    zt_pick \
        en="$_pls_reg · ${_pls_ms} ms" \
        zh="$_pls_reg · 延迟 ${_pls_ms} ms" \
        fr="$_pls_reg · ${_pls_ms} ms" \
        id="$_pls_reg · ${_pls_ms} ms" \
        ja="$_pls_reg · ${_pls_ms} ms" \
        ko="$_pls_reg · ${_pls_ms} ms"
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

_pick_custom_unset() {
    zt_pick \
        en='Custom or unset' \
        zh='自定义或未设置' \
        fr='Personnalisé ou non défini' \
        id='Khusus atau belum diatur' \
        ja='カスタムまたは未設定' \
        ko='사용자 지정 또는 설정되지 않음'
}

# Writes sorted state to $2 and JSON items array (without outer []) to $3.
# Reads raw state lines from $1: idx\tid\tregion\tstatus\tms\tline.
# $4 = current entry id, $5 = user region (sort order), $6 = recommended region.
build_sorted_items() {
    _bsi_state=$1 _bsi_snap=$2 _bsi_out=$3 _bsi_cur=$4 _bsi_ureg=$5 _bsi_kreg=$6
    _bsi_is_zh=0
    case $ZT_LOCALE in zh|zh-*) _bsi_is_zh=1 ;; esac
    _bsi_lat_pre=''
    [ "$_bsi_is_zh" -eq 1 ] && _bsi_lat_pre='延迟 '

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
        -v lat_pre="$_bsi_lat_pre" \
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
        -v snap_file="$_bsi_snap.tmp" \
        -v items_file="$_bsi_out" \
        -f "$ZT_PLUGIN_DIR/scripts/build-items.awk"
    mv "$_bsi_snap.tmp" "$_bsi_snap"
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
    build_sorted_items "$_fpb_state" "$_fpb_snap" "$_fpb_out" "$_fpb_cur" "$_fpb_ureg" "$_fpb_kreg"
    _fpb_items=$(cat "$_fpb_out")
    if [ "$_fpb_final" -eq 1 ] || [ "$_fpb_measured" -ge "$_fpb_total" ]; then
        _fpb_msg=$(_pick_done_msg "$_fpb_total")
        _FPB_SENT_DONE=1
    else
        _fpb_msg=$(_pick_progress_msg "$_fpb_measured" "$_fpb_total")
    fi
    printf '{"ui":{"items":[%s],"message":%s}}\n' \
        "$_fpb_items" "$(zt_json_string "$_fpb_msg")"
}

case $ZT_KIND in
    ui.load)
        cat >/dev/null
        detect_family || { zt_fail "$(pick_unsupported)"; exit 0; }
        mkdir -p "$ZT_PLUGIN_DATA" 2>/dev/null || true
        [ "$MIR_FAMILY" = termux ] && { MM_PARALLEL=24; MM_TIMEOUT=4; }

        _cur=$(current_entry)
        printf '%s\n' "$_cur" > "$ZT_PLUGIN_DATA/current_${ZT_ENV_ID}" 2>/dev/null || true
        if [ -n "$_cur" ]; then
            _cur_line=$(entry_line "$_cur")
            if [ -n "$_cur_line" ]; then
                _cur_label=$(localized_label "$_cur_line")
            else
                _cur_label=$_cur
            fi
        else
            _cur_label=$(_pick_custom_unset)
        fi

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

        printf '{"ok":true,"values":{"current":%s},"items":[%s]%s}\n' \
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
                perform_switch "$_item" || exit 0
                _cur_label=$(localized_label "$(entry_line "$_item")")
                _snap="$ZT_PLUGIN_DATA/measure_${ZT_ENV_ID}"
                _tmp_dir=$(mktemp -d "${TMPDIR:-/tmp}/ztitems.XXXXXX") || exit 1
                if [ -f "$_snap" ]; then
                    build_sorted_items "$_snap" "$_snap" "$_tmp_dir/items" "$_item" "$(user_region)" "$(recommended_region)"
                    _items=$(cat "$_tmp_dir/items")
                else
                    _items=''
                fi
                rm -rf "$_tmp_dir"
                if [ -n "$_items" ]; then
                    printf '{"ok":true,"values":{"current":%s},"items":[%s],"message":%s}\n' \
                        "$(zt_json_string "$_cur_label")" "$_items" "$(zt_json_string "$SWITCH_MSG")"
                else
                    printf '{"ok":true,"values":{"current":%s},"message":%s}\n' \
                        "$(zt_json_string "$_cur_label")" "$(zt_json_string "$SWITCH_MSG")"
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
