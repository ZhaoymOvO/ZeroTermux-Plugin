#!/bin/sh
# Entry script for dev.zerotermux.termux-config.
# Supports kind=info (presence check) and kind=action (parse and return apply + report).

. "$ZT_PLUGIN_LIB"

TERMUX_DIR="${HOME}/.termux"
AWK_SCRIPT="${ZT_PLUGIN_DIR}/scripts/termux-config.awk"

if [ "$ZT_KIND" = "session" ]; then
    zt_fail "$(zt_pick \
        en='Unsupported call.' \
        zh='不支持的调用。' \
        fr='Appel non pris en charge.' \
        id='Panggilan tidak didukung.' \
        ja='未対応の呼び出しです。' \
        ko='지원하지 않는 호출입니다.')"
    exit 0
fi

# Drain stdin (or ZT_REQUEST when invoked in a session, though manifest uses background).
if [ -n "${ZT_REQUEST:-}" ] && [ -r "$ZT_REQUEST" ]; then
    REQ_JSON=$(cat "$ZT_REQUEST")
else
    REQ_JSON=$(cat)
fi

case "$ZT_KIND" in
    info)
        HAS_CONFIG=0
        OUT=$(awk -v MODE=info -v TERMUX_DIR="$TERMUX_DIR" -f "$AWK_SCRIPT" 2>/dev/null) || true
        case "$OUT" in
            *HAS_CONFIG=1*)
                zt_ok
                ;;
            *)
                zt_fail "$(zt_pick \
                    en='No terminal config found in ~/.termux.' \
                    zh='~/.termux 中没有可加载的终端配置。' \
                    fr='Aucune configuration du terminal trouvée dans ~/.termux.' \
                    id='Tidak ada konfigurasi terminal di ~/.termux.' \
                    ja='~/.termux に読み込める端末設定が見つかりません。' \
                    ko='~/.termux에서 터미널 설정을 찾을 수 없습니다.')"
                ;;
        esac
        ;;
    action)
        OUT=$(awk -v MODE=action -v TERMUX_DIR="$TERMUX_DIR" -v REQ_JSON="$REQ_JSON" -f "$AWK_SCRIPT") || {
            zt_fail "$(zt_pick \
                en='The config files could not be read.' \
                zh='无法读取配置文件。' \
                fr='Les fichiers de configuration n’ont pas pu être lus.' \
                id='Berkas konfigurasi tidak dapat dibaca.' \
                ja='設定ファイルを読み取れませんでした。' \
                ko='설정 파일을 읽을 수 없습니다.')"
            exit 0
        }

        NO_CONFIG=0
        KEYS_APPLIED=0
        COLORS_APPLIED=0
        UNREADABLE=0
        APPLY_JSON=""
        SKIPPED_TEXT=""
        ERRORS_TEXT=""

        NL="
"
        OLD_IFS=$IFS
        IFS=$NL
        for line in $OUT; do
            case "$line" in
                NO_CONFIG=*) NO_CONFIG=${line#NO_CONFIG=} ;;
                KEYS_APPLIED=*) KEYS_APPLIED=${line#KEYS_APPLIED=} ;;
                COLORS_APPLIED=*) COLORS_APPLIED=${line#COLORS_APPLIED=} ;;
                UNREADABLE=*) UNREADABLE=${line#UNREADABLE=} ;;
                APPLY_JSON=*) APPLY_JSON=${line#APPLY_JSON=} ;;
                SKIPPED_ITEM=*)
                    item=${line#SKIPPED_ITEM=}
                    s_file=${item%%	*}
                    s_name=${item#*	}
                    SKIPPED_TEXT="${SKIPPED_TEXT}${NL}${s_file} · ${s_name}"
                    ;;
                ERROR_ITEM=*)
                    item=${line#ERROR_ITEM=}
                    e_file=${item%%	*}
                    e_line=${item#*	}
                    fmt_err=$(zt_pick \
                        en="${e_file}, line ${e_line}" \
                        zh="${e_file} 第 ${e_line} 行" \
                        fr="${e_file}, ligne ${e_line}" \
                        id="${e_file}, baris ${e_line}" \
                        ja="${e_file} の ${e_line} 行目" \
                        ko="${e_file} ${e_line}번째 줄")
                    ERRORS_TEXT="${ERRORS_TEXT}${NL}${fmt_err}"
                    ;;
            esac
        done
        IFS=$OLD_IFS

        if [ "$NO_CONFIG" = "1" ]; then
            msg=$(zt_pick \
                en='The files hold no extra-keys layout or colors to load.' \
                zh='文件里没有可加载的扩展按键布局或配色。' \
                fr='Les fichiers ne contiennent ni disposition extra-keys ni couleurs à charger.' \
                id='Berkas tidak berisi tata letak extra-keys atau warna untuk dimuat.' \
                ja='ファイルに読み込める extra-keys の配置や配色がありません。' \
                ko='파일에 불러올 extra-keys 배열이나 색이 없습니다.')
            zt_ok "$msg"
            exit 0
        fi

        if [ "$KEYS_APPLIED" = "1" ] || [ "$COLORS_APPLIED" = "1" ]; then
            msg=$(zt_pick \
                en='Terminal config loaded' \
                zh='已加载终端配置' \
                fr='Configuration du terminal chargée' \
                id='Konfigurasi terminal dimuat' \
                ja='端末設定を読み込みました' \
                ko='터미널 설정을 불러왔습니다')
        else
            msg=$(zt_pick \
                en='Terminal config not loaded' \
                zh='未能加载终端配置' \
                fr='Configuration du terminal non chargée' \
                id='Konfigurasi terminal tidak dimuat' \
                ja='端末設定を読み込めませんでした' \
                ko='터미널 설정을 불러오지 못했습니다')
        fi

        if [ "$UNREADABLE" = "1" ]; then
            s=$(zt_pick \
                en='The config files could not be read.' \
                zh='无法读取配置文件。' \
                fr='Les fichiers de configuration n’ont pas pu être lus.' \
                id='Berkas konfigurasi tidak dapat dibaca.' \
                ja='設定ファイルを読み取れませんでした。' \
                ko='설정 파일을 읽을 수 없습니다.')
            msg="${msg}${NL}${s}"
        fi

        if [ "$KEYS_APPLIED" = "0" ] && [ "$COLORS_APPLIED" = "0" ] && [ "$UNREADABLE" = "0" ] && [ -z "$ERRORS_TEXT" ]; then
            s=$(zt_pick \
                en='The files hold no extra-keys layout or colors to load.' \
                zh='文件里没有可加载的扩展按键布局或配色。' \
                fr='Les fichiers ne contiennent ni disposition extra-keys ni couleurs à charger.' \
                id='Berkas tidak berisi tata letak extra-keys atau warna untuk dimuat.' \
                ja='ファイルに読み込める extra-keys の配置や配色がありません。' \
                ko='파일에 불러올 extra-keys 배열이나 색이 없습니다.')
            msg="${msg}${NL}${s}"
        fi

        if [ "$KEYS_APPLIED" = "1" ]; then
            s=$(zt_pick \
                en='Extra keys now use the layout in termux.properties.' \
                zh='扩展按键已改用 termux.properties 中的布局。' \
                fr='Les touches supplémentaires utilisent maintenant la disposition de termux.properties.' \
                id='Tombol tambahan kini memakai tata letak dari termux.properties.' \
                ja='追加キーを termux.properties の配置に切り替えました。' \
                ko='추가 키가 이제 termux.properties의 배열을 사용합니다.')
            msg="${msg}${NL}${s}"
        fi

        if [ "$COLORS_APPLIED" = "1" ]; then
            s=$(zt_pick \
                en='Terminal colors now use colors.properties.' \
                zh='终端配色已改用 colors.properties 中的颜色。' \
                fr='Les couleurs du terminal utilisent maintenant colors.properties.' \
                id='Warna terminal kini memakai colors.properties.' \
                ja='端末の配色を colors.properties の色に切り替えました。' \
                ko='터미널 색이 이제 colors.properties의 색을 사용합니다.')
            msg="${msg}${NL}${s}"
        fi

        if [ -n "$SKIPPED_TEXT" ]; then
            s=$(zt_pick \
                en='Skipped, no matching setting in this app' \
                zh='以下项在应用中没有对应的设置，已跳过' \
                fr='Ignorés, sans réglage correspondant dans l’application' \
                id='Dilewati, tidak ada pengaturan yang sesuai di aplikasi' \
                ja='アプリに対応する設定がないため、次の項目は読み飛ばしました' \
                ko='앱에 해당 설정이 없어 건너뛴 항목')
            msg="${msg}${NL}${NL}${s}${SKIPPED_TEXT}"
        fi

        if [ -n "$ERRORS_TEXT" ]; then
            s=$(zt_pick \
                en='Format errors, so the file was not loaded' \
                zh='以下位置格式有误，所在文件未加载' \
                fr='Erreurs de format, le fichier n’a pas été chargé' \
                id='Kesalahan format, berkas tidak dimuat' \
                ja='次の箇所の形式に誤りがあり、そのファイルは読み込んでいません' \
                ko='형식 오류로 해당 파일을 불러오지 않았습니다')
            msg="${msg}${NL}${NL}${s}${ERRORS_TEXT}"
        fi

        if [ -n "$APPLY_JSON" ]; then
            zt_ok_ex "\"apply\":${APPLY_JSON},\"message\":$(zt_json_string "$msg")"
        else
            zt_ok "$msg"
        fi
        ;;
    *)
        zt_fail "$(zt_pick \
            en='Unsupported call.' \
            zh='不支持的调用。' \
            fr='Appel non pris en charge.' \
            id='Panggilan tidak didukung.' \
            ja='未対応の呼び出しです。' \
            ko='지원하지 않는 호출입니다.')"
        ;;
esac
