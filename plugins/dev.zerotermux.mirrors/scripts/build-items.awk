function jstr(s) {
    gsub(/\\/, "\\\\", s)
    gsub(/"/, "\\\"", s)
    gsub(/\t/, "\\t", s)
    gsub(/\r/, "\\r", s)
    gsub(/\n/, "\\n", s)
    return "\"" s "\""
}

function reg_label(r) {
    if (r == "global") return r_global
    if (r == "asia") return r_asia
    if (r == "europe") return r_europe
    if (r == "north-america" || r == "north_america") return r_na
    if (r == "south-america" || r == "south_america") return r_sa
    if (r == "oceania") return r_oc
    if (r == "africa") return r_af
    if (r == "china") return r_cn
    if (r == "russia") return r_ru
    if (r == "all") return r_all
    return r
}

BEGIN { items = ""; rec_marked = 0 }

{
    sms=$3; idx=$4; id=$5; reg=$6; st=$7; line=$8
    split(line, pf, "|")
    title = (is_zh == 1 && pf[4] != "") ? pf[4] : pf[3]
    rl = reg_label(reg)
    # The mirrors list keeps every row until measurement is done; failed rows
    # then live on the unreachable page only. mode "fails" lists just those.
    show = (mode == "fails") ? (st == "fail") : !(done == 1 && st == "fail")
    if (show) {
        if (st == "group") {
            if (!rec_marked && reg == kreg) {
                subtxt = sub_grp_rec
                rec_marked = 1
            } else {
                subtxt = sub_grp
            }
        }
        else if (st == "official") subtxt = rl " · " sub_off
        else if (st == "ok") subtxt = rl " · " sms " ms"
        else if (st == "fail") subtxt = sub_fail
        else subtxt = rl
        sel = (id == cur) ? ",\"selected\":true" : ""
        item = "{\"id\":" jstr(id) ",\"title\":" jstr(title) ",\"subtitle\":" jstr(subtxt) sel "}"
        items = (items == "" ? item : items "," item)
    }
    print idx, id, reg, st, sms, line > snap_file
}

END {
    printf "[%s]", items > items_file
    close(snap_file)
    close(items_file)
}
