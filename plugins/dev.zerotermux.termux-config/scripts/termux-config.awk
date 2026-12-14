# POSIX awk parser for ~/.termux/termux.properties and colors.properties.
# Mirrors dev.zerotermux.terminal.data.TermuxConfig so identical inputs yield
# identical extra-keys rows, colors, unsupported items, and error lines.
#
# Invocation (via termux-config.sh):
#   awk -v MODE=info|action -v TERMUX_DIR=... -v REQ_JSON=... -f termux-config.awk
#
# Output in MODE=info:
#   HAS_CONFIG=1|0
#
# Output in MODE=action (tab/newline structured lines for shell consumption):
#   KEYS_APPLIED=1|0
#   COLORS_APPLIED=1|0
#   UNREADABLE=1|0
#   APPLY_JSON=<json object or empty>
#   SKIPPED=<count> followed by SKIPPED_ITEM=<file>\t<name>
#   ERRORS=<count> followed by ERROR_ITEM=<file>\t<line>

BEGIN {
    init_tables()
    if (MODE == "info") {
        run_info()
    } else {
        run_action()
    }
    exit 0
}

function init_tables(    i) {
    HEX_CHARS = "0123456789abcdef"

    # Termux CONTROL_CHARS_ALIASES
    KEY_ALIAS["ESCAPE"] = "ESC"
    KEY_ALIAS["CONTROL"] = "CTRL"
    KEY_ALIAS["SHFT"] = "SHIFT"
    KEY_ALIAS["RETURN"] = "ENTER"
    KEY_ALIAS["FUNCTION"] = "FN"
    KEY_ALIAS["LT"] = "LEFT"
    KEY_ALIAS["RT"] = "RIGHT"
    KEY_ALIAS["DN"] = "DOWN"
    KEY_ALIAS["PAGEUP"] = "PGUP"
    KEY_ALIAS["PAGE_UP"] = "PGUP"
    KEY_ALIAS["PAGE UP"] = "PGUP"
    KEY_ALIAS["PAGE-UP"] = "PGUP"
    KEY_ALIAS["PAGEDOWN"] = "PGDN"
    KEY_ALIAS["PAGE_DOWN"] = "PGDN"
    KEY_ALIAS["PAGE-DOWN"] = "PGDN"
    KEY_ALIAS["DELETE"] = "DEL"
    KEY_ALIAS["BACKSPACE"] = "BKSP"
    KEY_ALIAS["BACKSLASH"] = "\\"
    KEY_ALIAS["QUOTE"] = "\""
    KEY_ALIAS["APOSTROPHE"] = "'"

    UNSUPPORTED_KEYS["KEYBOARD"] = 1
    UNSUPPORTED_KEYS["DRAWER"] = 1
    UNSUPPORTED_KEYS["PASTE"] = 1
    UNSUPPORTED_KEYS["SCROLL"] = 1
    UNSUPPORTED_KEYS["SHIFT"] = 1
    UNSUPPORTED_KEYS["FN"] = 1

    # Default fallback palette (app dark surface/text) used only when the
    # request has terminal=null.
    CUR_FG = "#E4E4EA"
    CUR_BG = "#1B1B22"
    CUR_CURSOR = ""
    CUR_ANSI[0] = "#1B1B22"
    CUR_ANSI[1] = "#E06C75"
    CUR_ANSI[2] = "#98C379"
    CUR_ANSI[3] = "#E5C07B"
    CUR_ANSI[4] = "#61AFEF"
    CUR_ANSI[5] = "#C678DD"
    CUR_ANSI[6] = "#56B6C2"
    CUR_ANSI[7] = "#ABB2BF"
    CUR_ANSI[8] = "#5C6370"
    CUR_ANSI[9] = "#E06C75"
    CUR_ANSI[10] = "#98C379"
    CUR_ANSI[11] = "#E5C07B"
    CUR_ANSI[12] = "#61AFEF"
    CUR_ANSI[13] = "#C678DD"
    CUR_ANSI[14] = "#56B6C2"
    CUR_ANSI[15] = "#FFFFFF"

    for (i = 0; i < 32; i++) {
        CTRL_HEX[sprintf("%c", i)] = sprintf("\\u%04x", i)
    }
}

function ltrim(s) {
    sub(/^[ \t\r\n\f]+/, "", s)
    return s
}

function trim(s) {
    sub(/^[ \t\r\n\f]+/, "", s)
    sub(/[ \t\r\n\f]+$/, "", s)
    return s
}

function json_escape(s,    i, n, c, out) {
    out = ""
    n = length(s)
    for (i = 1; i <= n; i++) {
        c = substr(s, i, 1)
        if (c == "\\") out = out "\\\\"
        else if (c == "\"") out = out "\\\""
        else if (c == "\b") out = out "\\b"
        else if (c == "\f") out = out "\\f"
        else if (c == "\n") out = out "\\n"
        else if (c == "\r") out = out "\\r"
        else if (c == "\t") out = out "\\t"
        else if (c in CTRL_HEX) out = out CTRL_HEX[c]
        else out = out c
    }
    return out
}

function json_str(s) {
    return "\"" json_escape(s) "\""
}

function hex_to_int(s,    i, n, ch, idx, val) {
    s = tolower(s)
    n = length(s)
    if (n == 0) return -1
    val = 0
    for (i = 1; i <= n; i++) {
        ch = substr(s, i, 1)
        idx = index(HEX_CHARS, ch)
        if (idx == 0) return -1
        val = val * 16 + (idx - 1)
    }
    return val
}

function utf8_char(cp,    b1, b2, b3, b4) {
    if (cp <= 0) return ""
    if (cp < 128) return sprintf("%c", cp)
    if (cp < 2048) {
        b1 = 192 + int(cp / 64)
        b2 = 128 + (cp % 64)
        return sprintf("%c%c", b1, b2)
    }
    if (cp < 65536) {
        b1 = 224 + int(cp / 4096)
        b2 = 128 + (int(cp / 64) % 64)
        b3 = 128 + (cp % 64)
        return sprintf("%c%c%c", b1, b2, b3)
    }
    b1 = 240 + int(cp / 262144)
    b2 = 128 + (int(cp / 4096) % 64)
    b3 = 128 + (int(cp / 64) % 64)
    b4 = 128 + (cp % 64)
    return sprintf("%c%c%c%c", b1, b2, b3, b4)
}

function ends_with_continuation(line,    i, bs) {
    bs = 0
    i = length(line)
    while (i >= 1 && substr(line, i, 1) == "\\") {
        bs++
        i--
    }
    return (bs % 2) == 1
}

function unescape_prop(s,    i, n, c, nx, h, cp, out) {
    out = ""
    n = length(s)
    for (i = 1; i <= n; i++) {
        c = substr(s, i, 1)
        if (c != "\\") {
            out = out c
            continue
        }
        i++
        if (i > n) break
        nx = substr(s, i, 1)
        if (nx == "n") out = out "\n"
        else if (nx == "r") out = out "\r"
        else if (nx == "t") out = out "\t"
        else if (nx == "f") out = out "\f"
        else if (nx == "u" && i + 4 <= n) {
            h = substr(s, i + 1, 4)
            cp = hex_to_int(h)
            if (cp >= 0) {
                out = out utf8_char(cp)
                i += 4
            } else {
                out = out "u"
            }
        } else {
            out = out nx
        }
    }
    return out
}

# Reads a .properties file into PROP_VAL[key], PROP_LINE[key], PROP_ORDER[1..N].
# Returns -1 if the file cannot be read, or entry count >= 0.
function read_properties(filepath,    rc, raw, lineno, continued, logical_line, start_line, i, n, c, key_raw, val_raw, key, count, seen, k, j, tmp_k, min_idx) {
    delete PROP_VAL
    delete PROP_LINE
    delete PROP_ORDER
    delete seen

    lineno = 0
    continued = 0
    logical_line = ""
    start_line = 0
    count = 0

    while ((rc = (getline raw < filepath)) > 0) {
        lineno++
        sub(/\r$/, "", raw)
        if (!continued) {
            # Skip leading whitespace on physical first line
            i = 1
            n = length(raw)
            while (i <= n && substr(raw, i, 1) ~ /[ \t\f]/) i++
            if (i > n) {
                # Blank line cannot continue
                continued = 0
                continue
            }
            c = substr(raw, i, 1)
            if (c == "#" || c == "!") {
                # Comment line cannot continue in java.util.Properties
                continued = 0
                continue
            }
            start_line = lineno
            logical_line = substr(raw, i)
        } else {
            # Continuation line: strip leading whitespace
            sub(/^[ \t\f]+/, "", raw)
            logical_line = logical_line raw
        }

        if (ends_with_continuation(raw)) {
            # Strip the trailing continuation backslash
            logical_line = substr(logical_line, 1, length(logical_line) - 1)
            continued = 1
            continue
        }
        continued = 0

        # Parse key and value from logical_line
        n = length(logical_line)
        i = 1
        key_raw = ""
        while (i <= n) {
            c = substr(logical_line, i, 1)
            if (c == "\\") {
                if (i + 1 <= n) {
                    key_raw = key_raw substr(logical_line, i, 2)
                    i += 2
                    continue
                }
            }
            if (c == "=" || c == ":" || c ~ /[ \t\f]/) break
            key_raw = key_raw c
            i++
        }
        while (i <= n && substr(logical_line, i, 1) ~ /[ \t\f]/) i++
        if (i <= n && (substr(logical_line, i, 1) == "=" || substr(logical_line, i, 1) == ":")) {
            i++
            while (i <= n && substr(logical_line, i, 1) ~ /[ \t\f]/) i++
        }
        val_raw = (i <= n) ? substr(logical_line, i) : ""
        key = unescape_prop(key_raw)
        PROP_VAL[key] = unescape_prop(val_raw)
        PROP_LINE[key] = start_line
        seen[key] = 1
    }
    close(filepath)

    if (rc < 0) return -1

    # Flush any trailing continued line without newline
    if (continued && logical_line != "") {
        n = length(logical_line)
        i = 1
        key_raw = ""
        while (i <= n) {
            c = substr(logical_line, i, 1)
            if (c == "\\" && i + 1 <= n) {
                key_raw = key_raw substr(logical_line, i, 2)
                i += 2
                continue
            }
            if (c == "=" || c == ":" || c ~ /[ \t\f]/) break
            key_raw = key_raw c
            i++
        }
        while (i <= n && substr(logical_line, i, 1) ~ /[ \t\f]/) i++
        if (i <= n && (substr(logical_line, i, 1) == "=" || substr(logical_line, i, 1) == ":")) {
            i++
            while (i <= n && substr(logical_line, i, 1) ~ /[ \t\f]/) i++
        }
        val_raw = (i <= n) ? substr(logical_line, i) : ""
        key = unescape_prop(key_raw)
        PROP_VAL[key] = unescape_prop(val_raw)
        PROP_LINE[key] = start_line
        seen[key] = 1
    }

    for (k in seen) {
        count++
        PROP_ORDER[count] = k
    }
    # Sort PROP_ORDER by PROP_LINE ascending (small N, selection sort)
    for (i = 1; i < count; i++) {
        min_idx = i
        for (j = i + 1; j <= count; j++) {
            if (PROP_LINE[PROP_ORDER[j]] < PROP_LINE[PROP_ORDER[min_idx]]) {
                min_idx = j
            }
        }
        if (min_idx != i) {
            tmp_k = PROP_ORDER[i]
            PROP_ORDER[i] = PROP_ORDER[min_idx]
            PROP_ORDER[min_idx] = tmp_k
        }
    }
    return count
}

function file_exists(path,    rc, dummy) {
    rc = (getline dummy < path)
    if (rc >= 0) {
        close(path)
        return 1
    }
    return 0
}

function run_info(    cpath, ppath, count, i, found) {
    cpath = TERMUX_DIR "/colors.properties"
    ppath = TERMUX_DIR "/termux.properties"
    if (file_exists(cpath)) {
        print "HAS_CONFIG=1"
        return
    }
    if (file_exists(ppath)) {
        count = read_properties(ppath)
        if (count > 0 && ("extra-keys" in PROP_VAL)) {
            print "HAS_CONFIG=1"
            return
        }
    }
    print "HAS_CONFIG=0"
}

# --- Color parsing (Termux TerminalColors.parse) ---

function parse_termux_color(text,    skip_init, skip_btw, chars_for_colors, comp_len, mult, pos, r_str, g_str, b_str, r_int, g_int, b_int, r_out, g_out, b_out) {
    if (substr(text, 1, 1) == "#") {
        skip_init = 1
        skip_btw = 0
    } else if (substr(text, 1, 4) == "rgb:") {
        skip_init = 4
        skip_btw = 1
    } else {
        return ""
    }
    chars_for_colors = length(text) - skip_init - 2 * skip_btw
    if (chars_for_colors <= 0 || (chars_for_colors % 3) != 0) return ""
    comp_len = int(chars_for_colors / 3)
    if (comp_len < 1 || comp_len > 4) return ""
    mult = 255.0 / ((2 ^ (comp_len * 4)) - 1)
    pos = skip_init + 1
    r_str = substr(text, pos, comp_len)
    pos += comp_len + skip_btw
    if (skip_btw == 1 && substr(text, pos - 1, 1) != "/") return ""
    g_str = substr(text, pos, comp_len)
    pos += comp_len + skip_btw
    if (skip_btw == 1 && substr(text, pos - 1, 1) != "/") return ""
    b_str = substr(text, pos, comp_len)

    r_int = hex_to_int(r_str)
    g_int = hex_to_int(g_str)
    b_int = hex_to_int(b_str)
    if (r_int < 0 || g_int < 0 || b_int < 0) return ""

    r_out = int(r_int * mult)
    g_out = int(g_int * mult)
    b_out = int(b_int * mult)
    return sprintf("#%02X%02X%02X", r_out, g_out, b_out)
}

# --- JSON parser for extra-keys and request terminal.colorScheme ---
# Uses globals JP_STR, JP_POS, JP_LEN, JP_ERR.

function jp_skip_ws() {
    while (JP_POS <= JP_LEN && substr(JP_STR, JP_POS, 1) ~ /[ \t\r\n]/) {
        JP_POS++
    }
}

function jp_parse_string(    quote, out, c, nx, h, cp) {
    jp_skip_ws()
    quote = substr(JP_STR, JP_POS, 1)
    if (quote != "\"" && quote != "'") {
        JP_ERR = 1
        return ""
    }
    JP_POS++
    out = ""
    while (JP_POS <= JP_LEN) {
        c = substr(JP_STR, JP_POS, 1)
        if (c == quote) {
            JP_POS++
            return out
        }
        if (c == "\\") {
            JP_POS++
            if (JP_POS > JP_LEN) {
                JP_ERR = 1
                return ""
            }
            nx = substr(JP_STR, JP_POS, 1)
            if (nx == "n") out = out "\n"
            else if (nx == "r") out = out "\r"
            else if (nx == "t") out = out "\t"
            else if (nx == "b") out = out "\b"
            else if (nx == "f") out = out "\f"
            else if (nx == "\\" || nx == "/" || nx == "\"" || nx == "'") out = out nx
            else if (nx == "u") {
                if (JP_POS + 4 > JP_LEN) {
                    JP_ERR = 1
                    return ""
                }
                h = substr(JP_STR, JP_POS + 1, 4)
                cp = hex_to_int(h)
                if (cp < 0) {
                    JP_ERR = 1
                    return ""
                }
                out = out utf8_char(cp)
                JP_POS += 4
            } else {
                JP_ERR = 1
                return ""
            }
            JP_POS++
            continue
        }
        out = out c
        JP_POS++
    }
    JP_ERR = 1
    return ""
}

# Skips any valid JSON value (used for popup/display/macro/unneeded request fields).
# Returns type: "null", "string", "number", "bool", "array", "object", or "" on error.
function jp_skip_value(    c, first, k, vtype) {
    jp_skip_ws()
    if (JP_POS > JP_LEN) { JP_ERR = 1; return "" }
    c = substr(JP_STR, JP_POS, 1)
    if (c == "\"" || c == "'") {
        jp_parse_string()
        return JP_ERR ? "" : "string"
    }
    if (c == "{") {
        JP_POS++
        jp_skip_ws()
        if (substr(JP_STR, JP_POS, 1) == "}") { JP_POS++; return "object" }
        while (1) {
            jp_parse_string()
            if (JP_ERR) return ""
            jp_skip_ws()
            if (substr(JP_STR, JP_POS, 1) != ":") { JP_ERR = 1; return "" }
            JP_POS++
            vtype = jp_skip_value()
            if (JP_ERR) return ""
            jp_skip_ws()
            c = substr(JP_STR, JP_POS, 1)
            if (c == "}") { JP_POS++; return "object" }
            if (c != ",") { JP_ERR = 1; return "" }
            JP_POS++
        }
    }
    if (c == "[") {
        JP_POS++
        jp_skip_ws()
        if (substr(JP_STR, JP_POS, 1) == "]") { JP_POS++; return "array" }
        while (1) {
            vtype = jp_skip_value()
            if (JP_ERR) return ""
            jp_skip_ws()
            c = substr(JP_STR, JP_POS, 1)
            if (c == "]") { JP_POS++; return "array" }
            if (c != ",") { JP_ERR = 1; return "" }
            JP_POS++
        }
    }
    if (substr(JP_STR, JP_POS, 4) == "null") { JP_POS += 4; return "null" }
    if (substr(JP_STR, JP_POS, 4) == "true") { JP_POS += 4; return "bool" }
    if (substr(JP_STR, JP_POS, 5) == "false") { JP_POS += 5; return "bool" }
    # Number
    if (substr(JP_STR, JP_POS) ~ /^-?[0-9]+(\.[0-9]+)?([eE][+-]?[0-9]+)?/) {
        match(substr(JP_STR, JP_POS), /^-?[0-9]+(\.[0-9]+)?([eE][+-]?[0-9]+)?/)
        JP_POS += RLENGTH
        return "number"
    }
    JP_ERR = 1
    return ""
}

function jp_parse_scalar_as_string(    c, start) {
    jp_skip_ws()
    c = substr(JP_STR, JP_POS, 1)
    if (c == "\"" || c == "'") return jp_parse_string()
    if (substr(JP_STR, JP_POS, 4) == "true") { JP_POS += 4; return "true" }
    if (substr(JP_STR, JP_POS, 5) == "false") { JP_POS += 5; return "false" }
    if (substr(JP_STR, JP_POS) ~ /^-?[0-9]+(\.[0-9]+)?([eE][+-]?[0-9]+)?/) {
        match(substr(JP_STR, JP_POS), /^-?[0-9]+(\.[0-9]+)?([eE][+-]?[0-9]+)?/)
        start = JP_POS
        JP_POS += RLENGTH
        return substr(JP_STR, start, RLENGTH)
    }
    JP_ERR = 1
    return ""
}

function add_skipped(file, name,    key) {
    key = file "\t" name
    if (!(key in SKIP_SEEN)) {
        SKIP_SEEN[key] = 1
        SKIP_COUNT++
        SKIP_LIST[SKIP_COUNT] = key
    }
}

function add_error(file, line) {
    ERR_COUNT++
    ERR_LIST[ERR_COUNT] = file "\t" line
}

function map_key_name(name) {
    if (name in KEY_ALIAS) name = KEY_ALIAS[name]
    if (name == "UP") return "↑"
    if (name == "DOWN") return "↓"
    if (name == "LEFT") return "←"
    if (name == "RIGHT") return "→"
    if (name == " ") return "SPACE"
    if (name in UNSUPPORTED_KEYS) {
        add_skipped("termux.properties", name)
        return ""
    }
    return name
}

function parse_key_button(    c, has_key, has_macro, has_popup, has_display, key_val, k, vtype, mapped, b_err) {
    jp_skip_ws()
    if (JP_POS > JP_LEN) { JP_ERR = 1; return "" }
    c = substr(JP_STR, JP_POS, 1)
    if (c == "\"" || c == "'") {
        key_val = jp_parse_string()
        if (JP_ERR) return ""
        if (key_val == "") { JP_ERR = 1; return "" }
        return map_key_name(key_val)
    }
    if (c != "{") {
        JP_ERR = 1
        return ""
    }
    JP_POS++
    has_key = 0
    has_macro = 0
    has_popup = 0
    has_display = 0
    key_val = ""
    jp_skip_ws()
    if (substr(JP_STR, JP_POS, 1) != "}") {
        while (1) {
            k = jp_parse_string()
            if (JP_ERR) return ""
            jp_skip_ws()
            if (substr(JP_STR, JP_POS, 1) != ":") { JP_ERR = 1; return "" }
            JP_POS++
            jp_skip_ws()
            if (k == "key") {
                if (substr(JP_STR, JP_POS, 4) == "null") {
                    JP_POS += 4
                } else {
                    has_key = 1
                    c = substr(JP_STR, JP_POS, 1)
                    if (c == "{" || c == "[") {
                        JP_ERR = 1
                        return ""
                    }
                    key_val = jp_parse_scalar_as_string()
                    if (JP_ERR) return ""
                }
            } else {
                vtype = jp_skip_value()
                if (JP_ERR) return ""
                if (vtype != "null") {
                    if (k == "macro") has_macro = 1
                    else if (k == "popup") has_popup = 1
                    else if (k == "display") has_display = 1
                }
            }
            jp_skip_ws()
            c = substr(JP_STR, JP_POS, 1)
            if (c == "}") { JP_POS++; break }
            if (c != ",") { JP_ERR = 1; return "" }
            JP_POS++
        }
    } else {
        JP_POS++
    }

    if (has_key == has_macro) {
        JP_ERR = 1
        return ""
    }
    if (has_macro) add_skipped("termux.properties", "macro")
    if (has_popup) add_skipped("termux.properties", "popup")
    if (has_display) add_skipped("termux.properties", "display")
    if (has_macro) return ""
    if (key_val == "") {
        JP_ERR = 1
        return ""
    }
    return map_key_name(key_val)
}

function parse_extra_keys_file(filepath,    count, val, line, c, row_json, row_count, first_row, first_key, mapped) {
    count = read_properties(filepath)
    if (count < 0) return -1
    if (!("extra-keys" in PROP_VAL)) return 0
    val = PROP_VAL["extra-keys"]
    line = PROP_LINE["extra-keys"]
    if (trim(val) == "") return 0

    JP_STR = val
    JP_POS = 1
    JP_LEN = length(val)
    JP_ERR = 0

    jp_skip_ws()
    if (substr(JP_STR, JP_POS, 1) != "[") {
        add_error("termux.properties", line)
        return 0
    }
    JP_POS++
    jp_skip_ws()

    ROWS_JSON = "["
    row_count = 0
    first_row = 1
    if (substr(JP_STR, JP_POS, 1) == "]") {
        JP_POS++
    } else {
        while (1) {
            jp_skip_ws()
            if (substr(JP_STR, JP_POS, 1) != "[") { JP_ERR = 1; break }
            JP_POS++
            jp_skip_ws()
            row_json = "["
            first_key = 1
            if (substr(JP_STR, JP_POS, 1) == "]") {
                JP_POS++
            } else {
                while (1) {
                    mapped = parse_key_button()
                    if (JP_ERR) break
                    if (mapped != "") {
                        if (!first_key) row_json = row_json ","
                        row_json = row_json json_str(mapped)
                        first_key = 0
                    }
                    jp_skip_ws()
                    c = substr(JP_STR, JP_POS, 1)
                    if (c == "]") { JP_POS++; break }
                    if (c != ",") { JP_ERR = 1; break }
                    JP_POS++
                }
            }
            if (JP_ERR) break
            row_json = row_json "]"
            if (!first_key) {
                if (!first_row) ROWS_JSON = ROWS_JSON ","
                ROWS_JSON = ROWS_JSON row_json
                first_row = 0
                row_count++
            }
            jp_skip_ws()
            c = substr(JP_STR, JP_POS, 1)
            if (c == "]") { JP_POS++; break }
            if (c != ",") { JP_ERR = 1; break }
            JP_POS++
        }
    }

    if (!JP_ERR) {
        jp_skip_ws()
        if (JP_POS <= JP_LEN) JP_ERR = 1
    }

    if (JP_ERR) {
        add_error("termux.properties", line)
        return 0
    }
    ROWS_JSON = ROWS_JSON "]"
    # Empty extra-keys (e.g. extra-keys = []) produces no rows to apply.
    return (row_count > 0) ? 1 : 0
}

function parse_colors_file(filepath,    count, i, key, val, line, color, idx, applied, malformed, fg, bg, ansi, j) {
    count = read_properties(filepath)
    if (count < 0) return -1
    if (count == 0) return 0

    fg = ""
    bg = ""
    applied = 0
    malformed = 0
    for (j = 0; j < 16; j++) ansi[j] = ""

    for (i = 1; i <= count; i++) {
        key = PROP_ORDER[i]
        val = PROP_VAL[key]
        line = PROP_LINE[key]
        if (key == "foreground" || key == "background") {
            color = parse_termux_color(val)
            if (color == "") {
                add_error("colors.properties", line)
                malformed = 1
            } else {
                if (key == "foreground") fg = color
                else bg = color
                applied = 1
            }
        } else if (key == "cursor") {
            color = parse_termux_color(val)
            if (color == "") {
                add_error("colors.properties", line)
                malformed = 1
            } else {
                add_skipped("colors.properties", key)
            }
        } else if (substr(key, 1, 5) == "color") {
            idx_str = substr(key, 6)
            color = parse_termux_color(val)
            if (idx_str !~ /^[0-9]+$/ || color == "") {
                add_error("colors.properties", line)
                malformed = 1
            } else {
                idx = idx_str + 0
                if (idx < 0 || idx > 255) {
                    add_error("colors.properties", line)
                    malformed = 1
                } else if (idx < 16) {
                    ansi[idx] = color
                    applied = 1
                } else {
                    add_skipped("colors.properties", key)
                }
            }
        } else {
            add_error("colors.properties", line)
            malformed = 1
        }
    }

    if (malformed || !applied) return 0

    if (fg == "") fg = CUR_FG
    if (bg == "") bg = CUR_BG
    SCHEME_JSON = "{\"foreground\":" json_str(fg) ",\"background\":" json_str(bg)
    if (CUR_CURSOR != "") SCHEME_JSON = SCHEME_JSON ",\"cursor\":" json_str(CUR_CURSOR)
    SCHEME_JSON = SCHEME_JSON ",\"ansi\":["
    for (j = 0; j < 16; j++) {
        if (j > 0) SCHEME_JSON = SCHEME_JSON ","
        SCHEME_JSON = SCHEME_JSON json_str((ansi[j] != "") ? ansi[j] : CUR_ANSI[j])
    }
    SCHEME_JSON = SCHEME_JSON "]}"
    return 1
}

# Extracts terminal.colorScheme from REQ_JSON into CUR_FG, CUR_BG, CUR_CURSOR, CUR_ANSI[0..15]
function load_current_colors_from_req(    k, c, ck, idx, v) {
    if (REQ_JSON == "") return
    JP_STR = REQ_JSON
    JP_POS = 1
    JP_LEN = length(REQ_JSON)
    JP_ERR = 0

    jp_skip_ws()
    if (substr(JP_STR, JP_POS, 1) != "{") return
    JP_POS++
    jp_skip_ws()
    if (substr(JP_STR, JP_POS, 1) == "}") return

    while (!JP_ERR) {
        k = jp_parse_string()
        if (JP_ERR) return
        jp_skip_ws()
        if (substr(JP_STR, JP_POS, 1) != ":") return
        JP_POS++
        if (k == "terminal") {
            jp_skip_ws()
            if (substr(JP_STR, JP_POS, 4) == "null") {
                JP_POS += 4
            } else if (substr(JP_STR, JP_POS, 1) == "{") {
                JP_POS++
                jp_skip_ws()
                if (substr(JP_STR, JP_POS, 1) != "}") {
                    while (!JP_ERR) {
                        ck = jp_parse_string()
                        if (JP_ERR) return
                        jp_skip_ws()
                        if (substr(JP_STR, JP_POS, 1) != ":") return
                        JP_POS++
                        if (ck == "colorScheme") {
                            jp_skip_ws()
                            if (substr(JP_STR, JP_POS, 4) == "null") {
                                JP_POS += 4
                            } else if (substr(JP_STR, JP_POS, 1) == "{") {
                                parse_req_color_scheme()
                            } else {
                                jp_skip_value()
                            }
                        } else {
                            jp_skip_value()
                        }
                        jp_skip_ws()
                        c = substr(JP_STR, JP_POS, 1)
                        if (c == "}") { JP_POS++; break }
                        if (c != ",") return
                        JP_POS++
                    }
                } else {
                    JP_POS++
                }
            } else {
                jp_skip_value()
            }
        } else {
            jp_skip_value()
        }
        jp_skip_ws()
        c = substr(JP_STR, JP_POS, 1)
        if (c == "}") break
        if (c != ",") return
        JP_POS++
    }
}

function parse_req_color_scheme(    sk, c, idx, v) {
    JP_POS++
    jp_skip_ws()
    if (substr(JP_STR, JP_POS, 1) == "}") { JP_POS++; return }
    while (!JP_ERR) {
        sk = jp_parse_string()
        if (JP_ERR) return
        jp_skip_ws()
        if (substr(JP_STR, JP_POS, 1) != ":") return
        JP_POS++
        jp_skip_ws()
        if (sk == "foreground") {
            if (substr(JP_STR, JP_POS, 4) == "null") JP_POS += 4
            else CUR_FG = jp_parse_string()
        } else if (sk == "background") {
            if (substr(JP_STR, JP_POS, 4) == "null") JP_POS += 4
            else CUR_BG = jp_parse_string()
        } else if (sk == "cursor") {
            if (substr(JP_STR, JP_POS, 4) == "null") { JP_POS += 4; CUR_CURSOR = "" }
            else CUR_CURSOR = jp_parse_string()
        } else if (sk == "ansi") {
            if (substr(JP_STR, JP_POS, 1) == "[") {
                JP_POS++
                jp_skip_ws()
                idx = 0
                if (substr(JP_STR, JP_POS, 1) != "]") {
                    while (!JP_ERR) {
                        v = jp_parse_string()
                        if (JP_ERR) return
                        if (idx < 16) CUR_ANSI[idx] = v
                        idx++
                        jp_skip_ws()
                        c = substr(JP_STR, JP_POS, 1)
                        if (c == "]") { JP_POS++; break }
                        if (c != ",") return
                        JP_POS++
                    }
                } else {
                    JP_POS++
                }
            } else {
                jp_skip_value()
            }
        } else {
            jp_skip_value()
        }
        jp_skip_ws()
        c = substr(JP_STR, JP_POS, 1)
        if (c == "}") { JP_POS++; break }
        if (c != ",") return
        JP_POS++
    }
}

function run_action(    ppath, cpath, has_p, has_c, keys_ok, colors_ok, unreadable, apply_json, sep, i) {
    load_current_colors_from_req()
    ppath = TERMUX_DIR "/termux.properties"
    cpath = TERMUX_DIR "/colors.properties"
    has_p = file_exists(ppath)
    has_c = file_exists(cpath)

    SKIP_COUNT = 0
    ERR_COUNT = 0
    keys_ok = 0
    colors_ok = 0
    unreadable = 0

    if (!has_p && !has_c) {
        print "NO_CONFIG=1"
        return
    }

    if (has_p) {
        keys_ok = parse_extra_keys_file(ppath)
        if (keys_ok < 0) {
            unreadable = 1
            keys_ok = 0
        }
    }
    if (has_c) {
        colors_ok = parse_colors_file(cpath)
        if (colors_ok < 0) {
            unreadable = 1
            colors_ok = 0
        }
    }

    apply_json = ""
    if (keys_ok || colors_ok) {
        apply_json = "{"
        sep = ""
        if (colors_ok) {
            apply_json = apply_json "\"colorScheme\":" SCHEME_JSON
            sep = ","
        }
        if (keys_ok) {
            apply_json = apply_json sep "\"extraKeys\":" ROWS_JSON
        }
        apply_json = apply_json "}"
    }

    print "NO_CONFIG=0"
    print "KEYS_APPLIED=" keys_ok
    print "COLORS_APPLIED=" colors_ok
    print "UNREADABLE=" unreadable
    print "APPLY_JSON=" apply_json
    print "SKIPPED=" SKIP_COUNT
    for (i = 1; i <= SKIP_COUNT; i++) {
        print "SKIPPED_ITEM=" SKIP_LIST[i]
    }
    print "ERRORS=" ERR_COUNT
    for (i = 1; i <= ERR_COUNT; i++) {
        print "ERROR_ITEM=" ERR_LIST[i]
    }
}
