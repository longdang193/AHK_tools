#Requires AutoHotkey v2.0
#Include _jxon.ahk
#Include anki_fields_rich.ahk

; Keep the destination names in one place. Both parsing and preview use this
; map, independent of the selected source meaning number.
AnkiFieldsDestinations() {
    return Map("meaning", "meaning", "example", "de_1", "translation", "en_1",
        "note", "think", "related", "see_also")
}

; Accept a single numbered meaning block, including incomplete selections.
; Unselected or empty sections produce no destination keys and cannot clear
; existing note fields. A malformed supplied section is still rejected.
AnkiFieldsNormalizeSelection(text) {
    text := Trim(StrReplace(StrReplace(text, "`r`n", "`n"), "`r", "`n"), " `t`n")
    return RegExReplace(text, "^\x60{3}[^\n]*\n|\n\x60{3}$")
}

AnkiFieldsParse(text, styles := "") {
    text := AnkiFieldsNormalizeSelection(text)
    rich := styles != "" && StrLen(styles) = StrLen(text)
    sections := Map(), sectionStyles := Map(), offset := 1
    current := ""
    number := ""
    for rawLine in StrSplit(text, "`n") {
        line := Trim(rawLine, " `t")
        lineStyle := rich ? SubStr(styles, offset + StrLen(rawLine) - StrLen(LTrim(rawLine, " `t")), StrLen(line)) : ""
        offset += StrLen(rawLine) + 1
        if RegExMatch(line, "i)^\*{0,2}\[(Meaning|Example for Meaning|Note for Meaning)\s+(\d+)\]\*{0,2}\s*(.*)$", &m) {
            key := StrLower(m[1])
            if number != "" && m[2] != number
                throw Error("Select just one meaning block (all numbered headings must agree).")
            number := m[2]
            current := key
            if sections.Has(key)
                throw Error("Duplicate section: " key)
            sections[key] := m[3]
            sectionStyles[key] := rich ? SubStr(lineStyle, m.Pos(3), m.Len(3)) : ""
        } else if RegExMatch(line, "i)^(?:#{1,6}\s+)?\*{0,2}Meaning\s+(\d+)\*{0,2}\s*$", &m) {
            ; Some selection tools include the rendered section title too.
            if current != "" || (number != "" && m[1] != number)
                throw Error("Select just one meaning block (all numbered headings must agree).")
            number := m[1]
        } else if RegExMatch(line, "i)^\*{0,2}Related words?\*{0,2}:\*{0,2}\s*(.*)$", &m) {
            current := "related"
            if sections.Has(current)
                throw Error("Duplicate related-word section.")
            sections[current] := m[1]
            sectionStyles[current] := rich ? SubStr(lineStyle, m.Pos(1), m.Len(1)) : ""
        } else if RegExMatch(line, "^\s*\[") {
            throw Error("Unexpected section heading: " line)
        } else if current != "" {
            sections[current] .= "`n" line
            if rich
                sectionStyles[current] .= "0" lineStyle
        } else if line != "" {
            throw Error("Select only the structured meaning block.")
        }
    }
    result := Map()
    destinations := AnkiFieldsDestinations()
    target := "", expression := "", english := ""
    meaning := AnkiFieldsSection(sections, "meaning")
    if meaning != "" {
        if !RegExMatch(meaning, "s)^(.+?)\s*=\s*(.+)$", &m)
            throw Error("Meaning must contain the expression and its meaning separated by =.")
        expression := AnkiFieldsPlain(m[1])
        target := RegExReplace(expression, "i)^(der|die|das|ein|eine)\s+")
        english := Trim(StrSplit(AnkiFieldsPlain(m[2]), "/")[1])
        result[destinations["meaning"]] := rich ? AnkiFieldsRenderRich(meaning, AnkiFieldsSectionStyle(sections, sectionStyles, "meaning")) : AnkiFieldsFormat(meaning)
    }
    example := AnkiFieldsSection(sections, "example for meaning")
    if example != "" {
        pair := AnkiFieldsSplitExample(example)
        exampleStyle := rich ? AnkiFieldsSectionStyle(sections, sectionStyles, "example for meaning") : ""
        ; Never infer new example text. Explicit Markdown wins; otherwise bold
        ; an exact lexical occurrence, not a substring of a different word.
        if pair[1] != ""
            result[destinations["example"]] := rich ? AnkiFieldsRenderRich(pair[1], SubStr(exampleStyle, 1, StrLen(pair[1]))) : AnkiFieldsFormat(pair[1], "b", [target])
        if pair[2] != ""
            result[destinations["translation"]] := rich ? AnkiFieldsRenderRich(pair[2], SubStr(exampleStyle, pair[3], StrLen(pair[2]))) : AnkiFieldsFormat(pair[2])
    }
    note := AnkiFieldsSection(sections, "note for meaning")
    if note != ""
        result[destinations["note"]] := rich ? AnkiFieldsRenderRich(note, AnkiFieldsSectionStyle(sections, sectionStyles, "note for meaning")) : AnkiFieldsFormat(note, "i", [english], true, target)
    related := AnkiFieldsSection(sections, "related")
    if related != "" && rich
        result[destinations["related"]] := AnkiFieldsRenderRich(related, AnkiFieldsSectionStyle(sections, sectionStyles, "related"))
    else if related != "" {
        relatedTerms := []
        if RegExMatch(related, "s)^([^=\n]+?)\s*=", &match)
            relatedTerms.Push(AnkiFieldsPlain(match[1]))
        if expression != ""
            relatedTerms.Push(expression)
        ; Keep the definition before the first full stop plain; highlight
        ; mentions in the subsequent explanatory prose.
        firstStop := InStr(related, ".")
        if firstStop
            seeAlso := AnkiFieldsFormat(SubStr(related, 1, firstStop)) AnkiFieldsFormat(SubStr(related, firstStop+1), "i", relatedTerms)
        else
            seeAlso := AnkiFieldsFormat(related)
        result[destinations["related"]] := seeAlso
    }
    if result.Count = 0
        throw Error("No nonempty structured fields were found in the selection.")
    return result
}

AnkiFieldsSection(sections, key) {
    return sections.Has(key) ? Trim(sections[key], " `t`n") : ""
}

AnkiFieldsSectionStyle(sections, styles, key) {
    value := sections[key]
    return SubStr(styles[key], StrLen(value) - StrLen(LTrim(value, " `t`n")) + 1, StrLen(Trim(value, " `t`n")))
}

AnkiFieldsSplitExample(example) {
    example := Trim(example)
    depth := 0, groupStart := 0, trailingStart := 0
    Loop StrLen(example) {
        char := SubStr(example, A_Index, 1)
        if char = "(" {
            if depth = 0
                groupStart := A_Index
            depth++
        } else if char = ")" {
            depth--
            if depth < 0
                throw Error("Example has unmatched parentheses; capture the complete text again.")
            if depth = 0 && A_Index = StrLen(example)
                trailingStart := groupStart
        }
    }
    if depth != 0
        throw Error("Example has unmatched parentheses; capture the complete text again.")
    ; A final balanced parenthesis contains the translation by convention.
    ; With no translation, keep the example and leave en_1 untouched.
    if trailingStart {
        inner := SubStr(example, trailingStart + 1, StrLen(example) - trailingStart - 1)
        return [Trim(SubStr(example, 1, trailingStart - 1)), Trim(inner), trailingStart + 1 + StrLen(inner) - StrLen(LTrim(inner))]
    }
    return [example, "", 0]
}

AnkiFieldsPlain(text) {
    ; Remove paired inline code delimiters from the lexical target.
    text := RegExReplace(text, "(?<!\x60)(\x60+)(?!\x60)([^\n]+?)(?<!\x60)\1(?!\x60)", "$2")
    return Trim(StrReplace(text, "*"))
}

AnkiFieldsEscape(text) {
    text := StrReplace(text, "&", "&amp;")
    text := StrReplace(text, "<", "&lt;")
    text := StrReplace(text, ">", "&gt;")
    text := StrReplace(text, '"', "&quot;")
    return StrReplace(text, "`n", "<br>")
}

; Build formatting from raw text segments, escaping all source HTML. No
; imported markup executes in Anki. Markdown inline code and emphasis
; are accepted; otherwise format exact word-boundary matches.
AnkiFieldsFormat(text, tag := "", terms := [], parenthetical := false, target := "") {
    static explicit := "(?<!\x60)(\x60+)(?!\x60)([^\n]+?)(?<!\x60)\1(?!\x60)|\*\*([^*\n]+)\*\*|\*([^*\n]+)\*"
    if RegExMatch(text, explicit) {
        out := "", cursor := 1
        while pos := RegExMatch(text, explicit, &m, cursor) {
            out .= AnkiFieldsEscape(SubStr(text, cursor, pos-cursor))
            mark := m[1] != "" ? "code" : m[3] != "" ? "b" : "i"
            value := m[1] != "" ? m[2] : m[3] != "" ? m[3] : m[4]
            out .= "<" mark ">" AnkiFieldsEscape(value) "</" mark ">"
            cursor := pos + StrLen(m[0])
        }
        return out AnkiFieldsEscape(SubStr(text, cursor))
    }
    if tag = ""
        return AnkiFieldsEscape(text)
    pattern := ""
    for term in terms {
        if term = ""
            continue
        pattern .= (pattern = "" ? "" : "|") (parenthetical && InStr(text, "English " term, false) ? "(?<=English )" : "") "(?<![\p{L}\p{N}])\Q" StrReplace(term, "\E", "\E\\E\Q") "\E(?![\p{L}\p{N}])"
    }
    if parenthetical && target != ""
        pattern .= (pattern = "" ? "" : "|") "(?<=\()\Q" StrReplace(target, "\E", "\E\\E\Q") "\E(?:\s+[\p{L}]+)*(?=\))"
    if pattern = ""
        return AnkiFieldsEscape(text)
    out := "", cursor := 1
    while pos := RegExMatch(text, "i)" pattern, &m, cursor) {
        out .= AnkiFieldsEscape(SubStr(text, cursor, pos-cursor))
        out .= "<" tag ">" AnkiFieldsEscape(m[0]) "</" tag ">"
        cursor := pos + StrLen(m[0])
    }
    return out AnkiFieldsEscape(SubStr(text, cursor))
}

; Strict, loopback-only AnkiConnect transport. Use a UTF-8 byte SAFEARRAY
; instead of a BSTR to avoid Windows code-page conversion of German text.
AnkiFieldsRequest(action, params := unset, port := 8765) {
    request := Map("action", action, "version", 6)
    if IsSet(params)
        request["params"] := params
    payload := AnkiFieldsJson(request)
    size := StrPut(payload, "UTF-8") - 1
    bytes := Buffer(size+1)
    StrPut(payload, bytes, "UTF-8")
    safe := ComObjArray(0x11, size)
    DllCall("oleaut32\SafeArrayAccessData", "Ptr", ComObjValue(safe), "Ptr*", &ptr := 0)
    try DllCall("RtlMoveMemory", "Ptr", ptr, "Ptr", bytes.Ptr, "UPtr", size)
    finally DllCall("oleaut32\SafeArrayUnaccessData", "Ptr", ComObjValue(safe))
    http := ComObject("WinHttp.WinHttpRequest.5.1")
    http.SetTimeouts(2000, 2000, 2000, 8000)
    http.Open("POST", "http://127.0.0.1:" port, false)
    http.SetRequestHeader("Content-Type", "application/json; charset=utf-8")
    http.Send(safe)
    if http.Status != 200
        throw Error("AnkiConnect HTTP error: " http.Status)
    responseBytes := http.ResponseBody
    size := responseBytes.MaxIndex() + 1
    DllCall("oleaut32\SafeArrayAccessData", "Ptr", ComObjValue(responseBytes), "Ptr*", &responsePtr := 0)
    try response := StrGet(responsePtr, size, "UTF-8")
    finally DllCall("oleaut32\SafeArrayUnaccessData", "Ptr", ComObjValue(responseBytes))
    data := Jxon_Load(&response)
    if !(data is Map) || !data.Has("error") || !data.Has("result")
        throw Error("Invalid AnkiConnect response.")
    if data["error"] != ""
        throw Error("AnkiConnect: " data["error"])
    return data["result"]
}

AnkiFieldsJson(value) {
    if value is Integer
        return String(value)
    if value is Map || value is Array {
        out := ""
        for key, item in value
            out .= (out = "" ? "" : ",") (value is Map ? AnkiFieldsJson(String(key)) ":" : "") AnkiFieldsJson(item)
        return value is Map ? "{" out "}" : "[" out "]"
    }
    value := StrReplace(value, "\", "\\")
    value := StrReplace(value, '"', '\"')
    value := StrReplace(value, "`n", "\n")
    value := StrReplace(value, "`r", "\r")
    value := StrReplace(value, "`t", "\t")
    value := RegExReplace(value, "[\x00-\x08\x0B\x0C\x0E-\x1F]", "")
    return '"' value '"'
}

; Review and Browse selections can coexist. Only proceed when they agree
; or exactly one of them supplies one note. No search by word/guessing.
AnkiFieldsCurrentNote(call) {
    selected := call.Call("guiSelectedNotes")
    if !(selected is Array)
        throw Error("Could not identify the selected Browser note.")
    if selected.Length > 1
        throw Error("Multiple Browser notes selected. Select exactly one.")
    browseId := selected.Length ? selected[1] : 0
    reviewId := 0
    if call.Call("guiReviewActive") {
        review := call.Call("guiCurrentCard")
        if !(review is Map) || !review.Has("cardId")
            throw Error("The current reviewer card could not be identified.")
        ; Some AnkiConnect versions omit note from guiCurrentCard. Resolve the
        ; selected card ID using cardsInfo instead of guessing its note.
        cards := call.Call("cardsInfo", Map("cards", [review["cardId"]]))
        if !(cards is Array) || cards.Length != 1 || !cards[1].Has("note")
            throw Error("Could not resolve the review card's note.")
        reviewId := cards[1]["note"]
    }
    if browseId && reviewId && browseId != reviewId
        throw Error("Browser and reviewer point to different notes. Close the other window.")
    id := browseId || reviewId ? (browseId ? browseId : reviewId) : 0
    if !IsInteger(id) || id <= 0
        throw Error("No saved current Anki note. Select one in Browse or review it.")
    return id
}

AnkiFieldsSnapshot(call, id, fields) {
    notes := call.Call("notesInfo", Map("notes", [id]))
    if !(notes is Array) || notes.Length != 1 || notes[1]["noteId"] != id
        throw Error("Current note no longer exists.")
    note := notes[1]
    result := Map()
    for name in fields {
        if !note["fields"].Has(name)
            throw Error("Note type is missing required field: " name)
        result[name] := note["fields"][name]["value"]
    }
    summary := ""
    for name, info in note["fields"] {
        if info.Has("order") && info["order"] = 0 {
            summary := SubStr(info["value"], 1, 150)
            break
        }
    }
    return {id: id, model: note["modelName"], values: result, summary: summary}
}

AnkiFieldsApply(call, before, chosen) {
    if AnkiFieldsCurrentNote(call) != before.id
        throw Error("Current note changed. Capture again.")
    latest := AnkiFieldsSnapshot(call, before.id, before.values)
    if latest.model != before.model
        throw Error("Note type changed. Capture again.")
    for name, oldValue in before.values {
        if !(latest.values[name] == oldValue)
            throw Error("A destination field changed. Capture again.")
    }
    if chosen.Count = 0
        throw Error("No fields selected.")
    for name, value in chosen {
        if !before.values.Has(name)
            throw Error("Invalid destination field.")
        ; Do not silently drop unsupported controls in the JSON serializer.
        if RegExMatch(value, "[\x00-\x08\x0B\x0C\x0E-\x1F]")
            throw Error("Unsupported control character in " name ". No fields were written.")
    }
    call.Call("updateNoteFields", Map("note", Map("id", before.id, "fields", chosen)))
    saved := AnkiFieldsSnapshot(call, before.id, chosen)
    for name, newValue in chosen {
        if !AnkiFieldsSavedEqual(saved.values[name], newValue)
            throw Error("Anki read-back differs in field " name ". The note may have been updated.")
    }
}

; Anki's native storage canonicalizes Unicode to NFC. Compare complete
; strings, including all markup, accepting only canonical composition.
; The pre-write old-value check remains exact to avoid overwriting edits.
AnkiFieldsSavedEqual(actual, expected) {
    if actual == expected
        return true
    return AnkiFieldsNfc(actual) == AnkiFieldsNfc(expected)
}

AnkiFieldsNfc(value) {
    if value = ""
        return value
    length := StrLen(value)
    needed := DllCall("Normaliz\NormalizeString", "Int", 1, "WStr", value, "Int", length, "Ptr", 0, "Int", 0, "Int")
    if needed <= 0
        return value
    normalizedBuffer := Buffer(needed*2)
    count := DllCall("Normaliz\NormalizeString", "Int", 1, "WStr", value, "Int", length, "Ptr", normalizedBuffer.Ptr, "Int", needed, "Int")
    return count > 0 ? StrGet(normalizedBuffer, count, "UTF-16") : value
}
