#Requires AutoHotkey v2.0

; Clipboard HTML is untrusted. Read only the UTF-8 CF_HTML fragment, never
; instantiate a browser or execute markup. Plain text remains authoritative.
AnkiFieldsClipboardStyles(plain) {
    try {
        fmt := DllCall("RegisterClipboardFormatW", "WStr", "HTML Format", "UInt")
        if !fmt || !DllCall("IsClipboardFormatAvailable", "UInt", fmt)
            return ""
        if !DllCall("OpenClipboard", "Ptr", 0)
            return ""
        try {
            handle := DllCall("GetClipboardData", "UInt", fmt, "Ptr")
            if !handle
                return ""
            size := DllCall("GlobalSize", "Ptr", handle, "UPtr")
            if size < 1 || size > 2097152
                return ""
            ptr := DllCall("GlobalLock", "Ptr", handle, "Ptr")
            if !ptr
                return ""
            try {
                fragment := AnkiFieldsHtmlFragment(ptr, size)
            } finally DllCall("GlobalUnlock", "Ptr", handle)
        } finally DllCall("CloseClipboard")
        return AnkiFieldsStylesFromHtml(plain, fragment)
    } catch {
        return ""
    }
}

AnkiFieldsHtmlFragment(ptr, size) {
    ; CF_HTML offsets are BYTE offsets, not Unicode character indices.
    header := StrGet(ptr, Min(size, 4096), "UTF-8")
    if !RegExMatch(header, "im)^StartFragment:[ \t]*(\d+)\r?$", &start)
        || !RegExMatch(header, "im)^EndFragment:[ \t]*(\d+)\r?$", &finish)
        return ""
    first := Integer(start[1]), last := Integer(finish[1])
    if first < 0 || last <= first || last > size
        return ""
    return StrGet(ptr + first, last - first, "UTF-8")
}

AnkiFieldsStyleRepeat(style, count) {
    return count > 0 ? StrReplace(Format("{:" count "}", ""), " ", String(style)) : ""
}

AnkiFieldsDecodeEntities(text) {
    static named := Map("amp", "&", "lt", "<", "gt", ">", "quot", '"', "apos", "'", "nbsp", Chr(160),
        "ndash", Chr(0x2013), "mdash", Chr(0x2014), "lsquo", Chr(0x2018), "rsquo", Chr(0x2019),
        "ldquo", Chr(0x201C), "rdquo", Chr(0x201D), "hellip", Chr(0x2026), "auml", "ä", "ouml", "ö", "uuml", "ü",
        "Auml", "Ä", "Ouml", "Ö", "Uuml", "Ü", "szlig", "ß")
    out := "", cursor := 1
    while pos := RegExMatch(text, "&(#(?:[xX][0-9a-fA-F]+|[0-9]+)|[A-Za-z][A-Za-z0-9]+);", &m, cursor) {
        out .= SubStr(text, cursor, pos-cursor)
        if SubStr(m[1], 1, 1) = "#" {
            code := SubStr(m[1], 2)
            code := Integer(SubStr(code, 1, 1) = "x" ? "0x" SubStr(code, 2) : code)
            if code <= 0 || code > 0x10FFFF || (code >= 0xD800 && code <= 0xDFFF)
                throw Error("Invalid HTML entity")
            out .= Chr(code)
        } else if named.Has(m[1])
            out .= named[m[1]]
        else
            throw Error("Unsupported HTML entity")
        cursor := pos + m.Len(0)
    }
    return out SubStr(text, cursor)
}

; Style bits: 1=bold, 2=italic, 4=inline code (0=plain).
; Preserve only semantic styles and explicit inline font styles.
AnkiFieldsHtmlRuns(fragment) {
    out := "", styles := "", cursor := 1, stack := [], style := 0
    while pos := RegExMatch(fragment, "s)<!--.*?-->|<(?:[^>`"']|`"[^`"]*`"|'[^']*')*>|[^<]+|<", &token, cursor) {
        part := token[0], cursor := pos + token.Len(0)
        if SubStr(part, 1, 4) = "<!--"
            continue
        if RegExMatch(part, "i)^<\s*(/?)\s*([a-z][a-z0-9:-]*)\b", &tag) {
            name := StrLower(tag[2])
            if RegExMatch(name, "^(script|style|iframe|object|template|svg|math|noscript)$")
                throw Error("Unsupported active HTML")
            if RegExMatch(name, "^(br|p|div|li|h[1-6]|tr|hr|pre|section|article|blockquote)$") {
                out .= "`n", styles .= "0"
            }
            if tag[1] = "/" {
                index := stack.Length
                while index > 0 && stack[index].name != name
                    index--
                if index > 0 {
                    style := stack[index].prior
                    while stack.Length >= index
                        stack.Pop()
                }
                continue
            }
            if RegExMatch(name, "^(br|hr|img|input|meta|link|area|base|col|embed|param|source|track|wbr)$") || RegExMatch(part, "/\s*>$")
                continue
            prior := style
            if name = "b" || name = "strong"
                style |= 1
            if name = "i" || name = "em"
                style |= 2
            if name = "code"
                style |= 4
            if RegExMatch(part, "is)\sstyle\s*=\s*([`"'])(.*?)\1", &attr) {
                if RegExMatch(attr[2], "i)(?:^|;)\s*font-weight\s*:\s*(bold|bolder|[6-9]00)\s*(?:!important\s*)?(?:;|$)")
                    style |= 1
                else if RegExMatch(attr[2], "i)(?:^|;)\s*font-weight\s*:\s*(normal|lighter|[1-5]00)\s*(?:!important\s*)?(?:;|$)")
                    style &= 6
                if RegExMatch(attr[2], "i)(?:^|;)\s*font-style\s*:\s*(italic|oblique)\s*(?:!important\s*)?(?:;|$)")
                    style |= 2
                else if RegExMatch(attr[2], "i)(?:^|;)\s*font-style\s*:\s*normal\s*(?:!important\s*)?(?:;|$)")
                    style &= 5
                ; Some clipboard producers flatten <code> to a styled span.
                if RegExMatch(attr[2], "i)(?:^|;)\s*font-family\s*:\s*[`"']?(?:ui-monospace|monospace|consolas|cascadia (?:code|mono)|sfmono-regular|menlo|monaco|courier(?: new)?|liberation mono)[`"']?\s*(?:[,;]|$)")
                    style |= 4
            }
            stack.Push({name: name, prior: prior})
            continue
        }
        if SubStr(part, 1, 1) = "<" && part != "<"
            continue
        decoded := AnkiFieldsDecodeEntities(part)
        out .= decoded, styles .= AnkiFieldsStyleRepeat(style, StrLen(decoded))
    }
    return {text: out, styles: styles}
}

; Align HTML to the authoritative plain selection. Whitespace normalization
; may differ between browser clipboard formats, but every nonspace token
; must match in order. Never import text absent from the actual selection.
AnkiFieldsStylesFromHtml(plain, fragment) {
    if fragment = "" || plain = "" || StrLen(plain) > 65536 || StrLen(fragment) > 2097152
        return ""
    try rich := AnkiFieldsHtmlRuns(fragment)
    catch
        return ""
    p := 1, h := 1, styles := ""
    pattern := "[^\s\x{00A0}]+"
    while pp := RegExMatch(plain, pattern, &pm, p) {
        hp := RegExMatch(rich.text, pattern, &hm, h)
        if !hp || !(pm[0] == hm[0])
            return ""
        current := SubStr(rich.styles, hp, pm.Len(0))
        gap := pp-p
        if gap {
            sourceGap := SubStr(rich.styles, h, hp-h)
            spacer := sourceGap != "" && !RegExMatch(sourceGap, "[^" SubStr(sourceGap, 1, 1) "]") ? SubStr(sourceGap, 1, 1) : "0"
            styles .= AnkiFieldsStyleRepeat(spacer, gap)
        }
        styles .= current
        p := pp + pm.Len(0), h := hp + hm.Len(0)
    }
    if RegExMatch(rich.text, pattern, &extra, h)
        return ""
    styles .= AnkiFieldsStyleRepeat(0, StrLen(plain) - p + 1)
    return StrLen(styles) = StrLen(plain) && RegExMatch(styles, "[1-7]") ? styles : ""
}

AnkiFieldsRenderRich(text, styles) {
    if StrLen(text) != StrLen(styles)
        throw Error("Rich selection formatting could not be aligned.")
    out := "", cursor := 1
    while pos := RegExMatch(styles, "([0-7])\1*", &m, cursor) {
        value := AnkiFieldsEscape(SubStr(text, pos, m.Len(0)))
        flag := Integer(m[1])
        if flag & 4
            value := "<code>" value "</code>"
        if flag & 2
            value := "<i>" value "</i>"
        if flag & 1
            value := "<b>" value "</b>"
        out .= value
        cursor := pos + m.Len(0)
    }
    return out
}
