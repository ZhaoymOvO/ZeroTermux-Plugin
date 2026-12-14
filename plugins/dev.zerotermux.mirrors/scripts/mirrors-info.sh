#!/bin/sh
# dev.zerotermux.mirrors — answers kind=info with the localized current mirror name.
. "$ZT_PLUGIN_LIB"
. "$ZT_PLUGIN_DIR/scripts/lib.sh"

case $ZT_KIND in
    info)
        detect_family || {
            zt_text "$(zt_pick \
                en='Not supported' \
                zh='不支持' \
                fr='Non pris en charge' \
                id='Tidak didukung' \
                ja='非対応' \
                ko='지원되지 않음')"
            exit 0
        }
        _cur=$(current_entry)
        if [ -n "$_cur" ]; then
            _line=$(entry_line "$_cur")
            if [ -n "$_line" ]; then
                zt_text "$(localized_label "$_line")"
            else
                zt_text "$_cur"
            fi
        else
            zt_text "$(zt_pick \
                en='Custom or unset' \
                zh='自定义或未设置' \
                fr='Personnalisé ou non défini' \
                id='Khusus atau belum diatur' \
                ja='カスタムまたは未設定' \
                ko='사용자 지정 또는 설정되지 않음')"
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
