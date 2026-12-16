#!/bin/sh
# dev.zerotermux.locale — answers kind=info with the current system language.
. "$ZT_PLUGIN_LIB"
. "$ZT_PLUGIN_DIR/scripts/lib.sh"

case $ZT_KIND in
    info)
        _cur=$(current_locale)
        if [ -n "$_cur" ]; then
            _label=$(locale_label "$_cur")
            zt_text "$(zt_pick \
                en="$_label ($_cur)" \
                zh="$_label（$_cur）" \
                fr="$_label ($_cur)" \
                id="$_label ($_cur)" \
                ja="$_label ($_cur)" \
                ko="$_label ($_cur)")"
        else
            zt_text "$(zt_pick \
                en='Not set' \
                zh='未设置' \
                fr='Non définie' \
                id='Belum diatur' \
                ja='未設定' \
                ko='설정되지 않음')"
        fi
        ;;
    *)
        zt_fail "$(zt_pick en='Unsupported call.' zh='不支持的调用。' fr='Appel non pris en charge.' id='Panggilan tidak didukung.' ja='サポートされていない呼び出しです。' ko='지원되지 않는 호출입니다.')"
        ;;
esac
exit 0
