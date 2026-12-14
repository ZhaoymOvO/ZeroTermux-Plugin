#!/bin/sh
# dev.zerotermux.shell — answers panel.load and panel.submit for the
# default-shell panel. Request JSON arrives on stdin; protocol v2 section 3
# environment variables carry the rest.
. "$ZT_PLUGIN_LIB"
. "$ZT_PLUGIN_DIR/scripts/lib.sh"

_pick_no_support() {
    zt_pick \
        en='This environment does not support choosing a shell.' \
        zh='此环境不支持选择 shell。' \
        fr='Cet environnement ne permet pas de choisir le shell.' \
        id='Lingkungan ini tidak mendukung pemilihan shell.' \
        ja='この環境ではシェルを選択できません。' \
        ko='이 환경에서는 셸을 선택할 수 없습니다.'
}

_pick_no_shells() {
    zt_pick \
        en='No shell was found in this environment.' \
        zh='这个环境里没有找到可用的 shell。' \
        fr='Aucun shell n’a été trouvé dans cet environnement.' \
        id='Tidak ada shell yang ditemukan di lingkungan ini.' \
        ja='この環境に使えるシェルが見つかりません。' \
        ko='이 환경에서 사용할 수 있는 셸을 찾지 못했습니다.'
}

_pick_unknown() {
    zt_pick \
        en='Unknown shell.' \
        zh='未知的 shell。' \
        fr='Shell inconnu.' \
        id='Shell tidak dikenal.' \
        ja='不明なシェルです。' \
        ko='알 수 없는 셸입니다.'
}

_pick_not_listed() {
    zt_pick \
        en='That shell is not in the environment’s shell list.' \
        zh='该 shell 不在环境的 shell 列表中。' \
        fr='Ce shell ne figure pas dans la liste des shells de l’environnement.' \
        id='Shell itu tidak ada dalam daftar shell lingkungan.' \
        ja='そのシェルは環境のシェル一覧にありません。' \
        ko='해당 셸은 환경의 셸 목록에 없습니다.'
}

_pick_no_entry() {
    zt_pick \
        en='The session user has no usable entry in /etc/passwd.' \
        zh='会话用户在 /etc/passwd 中没有可用的条目。' \
        fr='L’utilisateur de session n’a pas d’entrée utilisable dans /etc/passwd.' \
        id='Pengguna sesi tidak memiliki entri yang dapat dipakai di /etc/passwd.' \
        ja='セッションユーザーの /etc/passwd エントリを利用できません。' \
        ko='세션 사용자의 /etc/passwd 항목을 사용할 수 없습니다.'
}

_pick_prepare() {
    zt_pick \
        en='Could not prepare the change.' \
        zh='无法准备更改。' \
        fr='Impossible de préparer la modification.' \
        id='Tidak dapat menyiapkan perubahan.' \
        ja='変更の準備ができませんでした。' \
        ko='변경을 준비할 수 없습니다.'
}

_pick_write_failed() {
    zt_pick \
        en="Could not save. The environment's setting was not changed." \
        zh='未能保存，环境里的设置没有改动。' \
        fr='Enregistrement impossible. Le réglage de l’environnement n’a pas changé.' \
        id='Tidak dapat menyimpan. Pengaturan lingkungan tidak berubah.' \
        ja='保存できませんでした。環境の設定は変わっていません。' \
        ko='저장하지 못했습니다. 환경 설정은 바뀌지 않았습니다.'
}

# panel.load: the choice field's options are the environment's shells, its
# value the current one; a current shell outside the list is prepended and
# marked so the panel never shows a different shell as active.
panel_load() {
    detect_mode || { zt_fail "$(_pick_no_support)"; return; }
    _pl_cur=$(current_shell)
    _pl_list=$(available_shells "$_pl_cur")
    [ -n "$_pl_list" ] || { zt_fail "$(_pick_no_shells)"; return; }
    _pl_opts_file=$(mktemp "$ZT_PLUGIN_DATA/ztsh.XXXXXX") || return 1
    # The label is the basename like the app's dialog, the full path when
    # two entries share one.
    _pl_dups=$(printf '%s\n' "$_pl_list" | awk -F/ '{print $NF}' | sort | uniq -d)
    printf '%s\n' "$_pl_list" | while IFS= read -r _pl_path; do
        _pl_base=${_pl_path##*/}
        if printf '%s\n' "$_pl_dups" | grep -Fxq -- "$_pl_base"; then
            _pl_label=$_pl_path
        else
            _pl_label=$_pl_base
        fi
        printf '{"value":%s,"label":%s}\n' \
            "$(zt_json_string "$_pl_path")" "$(zt_json_string "$_pl_label")" >> "$_pl_opts_file"
    done
    if ! printf '%s\n' "$_pl_list" | grep -Fxq -- "$_pl_cur"; then
        _pl_tag=$(zt_pick \
            en='(current)' zh='（当前）' \
            fr='(actuel)' id='(saat ini)' \
            ja='（現在）' ko='(현재)')
        {
            printf '{"value":%s,"label":%s}\n' \
                "$(zt_json_string "$_pl_cur")" "$(zt_json_string "$_pl_cur $_pl_tag")"
            cat "$_pl_opts_file"
        } > "$_pl_opts_file.new" && mv "$_pl_opts_file.new" "$_pl_opts_file"
    fi
    _pl_options=$(paste -sd, "$_pl_opts_file")
    rm -f "$_pl_opts_file"
    printf '{"ok":true,"options":{"shell":[%s]},"values":{"shell":%s}}\n' \
        "$_pl_options" "$(zt_json_string "$_pl_cur")"
}

# panel.submit: $ZT_VALUE_shell must be one of the environment's shells;
# rootfs environments rewrite the session uid's /etc/passwd line through a
# sibling temporary and an atomic rename, the Termux environment repoints
# ~/.termux/shell the way chsh does. A failed write restores the backup.
# Re-picking the shell already in effect answers ok without a write — the
# panel offers it as a "(current)" choice when it is not in the list.
panel_submit() {
    detect_mode || { zt_fail "$(_pick_no_support)"; return; }
    _ps_target=$ZT_VALUE_shell
    [ -n "$_ps_target" ] || { zt_fail "$(_pick_unknown)"; return; }
    _ps_cur=$(current_shell)
    _ps_list=$(available_shells "$_ps_cur")
    if [ "$_ps_target" = "$_ps_cur" ]; then
        zt_ok "$(zt_pick \
            en="The shell is already $_ps_target." \
            zh="shell 已经是 $_ps_target。" \
            fr="Le shell est déjà $_ps_target." \
            id="Shell sudah $_ps_target." \
            ja="シェルはすでに $_ps_target です。" \
            ko="셸이 이미 $_ps_target(으)로 설정되어 있습니다.")"
        return
    fi
    printf '%s\n' "$_ps_list" | grep -Fxq -- "$_ps_target" || {
        zt_fail "$(_pick_not_listed)"; return; }
    # For rootfs the passwd entry is checked before anything is backed up
    # or written, so a missing entry fails without touching the file.
    if [ "$MODE" = rootfs ]; then
        _ps_uid=$(rootfs_uid)
        _ps_lineno=$(passwd_lineno "$_ps_uid")
        _ps_newline=
        [ -n "$_ps_lineno" ] && _ps_newline=$(passwd_rewrite_line "$_ps_lineno" "$_ps_target")
        [ -n "$_ps_newline" ] || { zt_fail "$(_pick_no_entry)"; return; }
    fi
    backup_now || { zt_fail "$(_pick_prepare)"; return; }
    if [ "$MODE" = rootfs ]; then
        write_passwd "$_ps_lineno" "$_ps_newline" || {
            restore_backup; zt_fail "$(_pick_write_failed)"; return; }
        _ps_check=$(awk -F: -v n="$_ps_lineno" 'NR == n { print $7 }' "$PASSWD" 2>/dev/null)
        [ "$_ps_check" = "$_ps_target" ] || {
            restore_backup; zt_fail "$(_pick_write_failed)"; return; }
    else
        write_shell_link "$_ps_target" || {
            restore_backup; zt_fail "$(_pick_write_failed)"; return; }
        [ "$(readlink "$SHELL_LINK" 2>/dev/null)" = "$_ps_target" ] || {
            restore_backup; zt_fail "$(_pick_write_failed)"; return; }
    fi
    zt_ok "$(zt_pick \
        en="Shell set to $_ps_target. New sessions use it; open sessions keep theirs." \
        zh="shell 已设为 $_ps_target，新打开的会话使用，已打开的会话不变。" \
        fr="Shell défini sur $_ps_target. Les nouvelles sessions l’utilisent ; les sessions ouvertes gardent le leur." \
        id="Shell diatur ke $_ps_target. Sesi baru menggunakannya; sesi yang terbuka tetap." \
        ja="シェルを $_ps_target に設定しました。新しいセッションで有効になり、開いているセッションは変わりません。" \
        ko="셸이 $_ps_target(으)로 설정되었습니다. 새 세션부터 적용되며 열려 있는 세션은 그대로입니다.")"
}

case $ZT_KIND in
    panel.load) panel_load ;;
    panel.submit) panel_submit ;;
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
