BEGIN {
    zh["mirrors.tuna.tsinghua.edu.cn"] = "清华大学 TUNA"
    zh["mirrors.ustc.edu.cn"] = "中国科学技术大学"
    zh["mirrors.aliyun.com"] = "阿里云"
    zh["mirrors.nju.edu.cn"] = "南京大学"
    zh["mirrors.bfsu.edu.cn"] = "北京外国语大学"
    zh["mirrors.pku.edu.cn"] = "北京大学"
    zh["mirrors.sjtu.edu.cn"] = "上海交通大学"
    zh["mirrors.zju.edu.cn"] = "浙江大学"
    zh["mirrors.hit.edu.cn"] = "哈尔滨工业大学"
    zh["mirrors.cqu.edu.cn"] = "重庆大学"
    zh["mirrors.iscas.ac.cn"] = "中科院软件所"
    zh["mirrors.sustech.edu.cn"] = "南方科技大学"
    zh["mirrors.njupt.edu.cn"] = "南京邮电大学"
    zh["mirrors.qlu.edu.cn"] = "齐鲁工业大学"
    zh["mirrors.huaweicloud.com"] = "华为云"
    zh["mirrors.cloud.tencent.com"] = "腾讯云"
}

function map_region(g) {
    if (g == "north_america" || g == "north-america") return "north-america"
    if (g == "south_america" || g == "south-america" || g == "latin_america" || g == "latin-america") return "south-america"
    if (g == "china" || g == "chinese_mainland" || g == "russia" || g == "east_asia" || g == "east-asia" || g == "southeast_asia" || g == "southeast-asia" || g == "south_asia" || g == "south-asia" || g == "west_asia" || g == "west-asia" || g == "middle_east" || g == "middle-east" || g == "central_asia" || g == "central-asia") return "asia"
    if (g == "all") return "global"
    return g
}

/^MAIN=/ {
    if (seen[FILENAME]++) next
    val = substr($0, 6)
    gsub(/"/, "", val)
    sub(/\/$/, "", val)
    n = split(FILENAME, p, "/")
    if (n < 2) next
    host = p[n]
    grp = p[n - 1]
    if (host == "default") {
        printf "default|global|Termux default|Termux 默认|main=%s\n", val
    } else {
        reg = map_region(grp)
        z = (host in zh) ? zh[host] : ""
        printf "%s/%s|%s|%s|%s|main=%s\n", grp, host, reg, host, z, val
    }
}
