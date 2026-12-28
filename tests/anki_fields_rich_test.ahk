#Requires AutoHotkey v2.0
#Include ..\lib\anki_fields.ahk
count := 0
try {
html := "
(
<p><strong>[Meaning 1]</strong> <strong>erlangen = to obtain, gain, attain, or achieve (something abstract, official, or hard-won)</strong></p>
<p><strong>[Example for Meaning 1]</strong> Nach drei Jahren Ausbildung hat sie endlich die volle Zulassung <strong>erlangt</strong>. (After three years of training, she has finally obtained full licensing.)</p>
<p><strong>[Note for Meaning 1]</strong> Formal and elevated register. Unlike everyday <em>bekommen</em>, <strong>erlangen</strong> is reserved for abstract states, knowledge, certainty (<em>Gewissheit</em>), freedom, fame, control, or legal status—usually after effort, waiting, or a formal process. Using it for concrete objects like groceries (<em>ein Brot erlangen</em>) sounds humorous or unnatural. (Also do not confuse it with the Franconian city <em>Erlangen</em>.)</p>
<p><strong>Related word:</strong> erreichen = to reach / achieve. <em>Erreichen</em> works for both physical destinations (<em>den Zug erreichen</em>) and goals (<em>ein Ziel erreichen</em>), whereas <strong>erlangen</strong> cannot be used for places or deadlines and sounds more bookish and official.</p>
)"
plain := RegExReplace(html, "<[^>]+>")
style := AnkiFieldsStylesFromHtml(plain, html)
Check(StrLen(style) = StrLen(plain), "HTML spans align with exact user selection")
fields := AnkiFieldsParse(plain, style)
Check(fields.Count = 5, "all five destinations")
Check(fields["meaning"] = "<b>erlangen = to obtain, gain, attain, or achieve (something abstract, official, or hard-won)</b>", "whole meaning bold, label removed")
Check(fields["de_1"] = "Nach drei Jahren Ausbildung hat sie endlich die volle Zulassung <b>erlangt</b>.", "inflected verb exactly bold")
Check(fields["en_1"] = "After three years of training, she has finally obtained full licensing.", "translation unchanged")
Check(InStr(fields["think"], "<i>bekommen</i>, <b>erlangen</b>"), "correct distinct styles")
Check(InStr(fields["think"], "(<i>Gewissheit</i>)"), "italic parenthetical")
Check(InStr(fields["think"], "<i>ein Brot erlangen</i>"), "preserve entire italic phrase")
Check(InStr(fields["see_also"], "(<i>den Zug erreichen</i>)"), "related phrase preserved")
Check(InStr(fields["see_also"], "(<i>ein Ziel erreichen</i>), whereas <b>erlangen</b>"), "related mixed formatting preserved")
Check(!InStr(AnkiFieldsParse(plain)["de_1"], "<b>"), "original failure reproduced with plain text")
Check(InStr(AnkiFieldsParse(plain)["see_also"], "den Zug <i>erreichen</i>"), "original inferred style reproduced")
partialPlain := "[Meaning 2] Test = test`n`n[Example for Meaning 2] Ein Test. ( A test. )"
partialHtml := '<p><b>[Meaning 2] Test = test</b></p><p>[Example for Meaning 2] <strong>Ein <em>Test</em>.</strong> ( <i>A test.</i> )</p>'
partial := AnkiFieldsParse(partialPlain, AnkiFieldsStylesFromHtml(partialPlain, partialHtml))
Check(partial.Count = 3 && partial["meaning"] = "<b>Test = test</b>", "source heading shares bold span with content")
Check(partial["de_1"] = "<b>Ein </b><b><i>Test</i></b><b>.</b>", "nested bold and italic")
Check(partial["en_1"] = "<i>A test.</i>", "translation styles aligned after parentheses and spaces")
cssPlain := "[Note for Meaning 1] Ä & <Wort> 😀 normal"
cssHtml := '<div>[Note for Meaning 1] <span style="font-weight:700; font-style:italic">&Auml; &amp; &lt;Wort&gt; &#x1F600;</span> normal</div>'
css := AnkiFieldsParse(cssPlain, AnkiFieldsStylesFromHtml(cssPlain, cssHtml))
Check(css["think"] = "<b><i>Ä &amp; &lt;Wort&gt; 😀</i></b> normal", "inline styles, Unicode, safe entities")
Check(AnkiFieldsStylesFromHtml("[Meaning 1] Test = test", "<b>[Meaning 1] Different = test</b>") = "", "mismatching clipboard HTML ignored")
Check(AnkiFieldsStylesFromHtml("[Meaning 1] Test = test", "<script>[Meaning 1] Test = test</script>") = "", "active HTML rejected")
Check(AnkiFieldsStylesFromHtml("[Meaning 1] Test = test", "<p>[Meaning 1] Test = test</p>") = "", "no emphasis preserves plain fallback")
Check(AnkiFieldsStylesFromHtml("[Note for Meaning 1] <img src=x>", "<b>[Note for Meaning 1] &lt;img src=x&gt;</b>") != "", "literal HTML safely retained as text")
Check(AnkiFieldsParse("[Note for Meaning 1] <img src=x>", AnkiFieldsStylesFromHtml("[Note for Meaning 1] <img src=x>", "<b>[Note for Meaning 1] &lt;img src=x&gt;</b>"))["think"] = "<b>&lt;img src=x&gt;</b>", "no executable source markup")
; CF_HTML offsets include UTF-8 bytes before and inside the fragment.
bytes := BuildHtmlClipboard(html)
Check(AnkiFieldsHtmlFragment(bytes.Ptr, bytes.Size) = html, "read exact byte-bounded fragment")
Check(AnkiFieldsHtmlFragment(bytes.Ptr, 20) = "", "truncated header ignored")
if A_Args.Length && A_Args[1] = "--clipboard" {
    ; Optional true Windows clipboard fixture. No foreground window or Anki
    ; calls, and all prior clipboard formats are restored in finally.
    saved := ClipboardAll()
    try {
        fmt := DllCall("RegisterClipboardFormatW", "WStr", "HTML Format", "UInt")
        if !DllCall("OpenClipboard", "Ptr", A_ScriptHwnd)
            throw Error("Clipboard busy")
        try {
            if !DllCall("EmptyClipboard")
                throw Error("Could not clear fixture clipboard")
            plainBuffer := Buffer(StrPut(plain, "UTF-16") * 2)
            StrPut(plain, plainBuffer, "UTF-16")
            PutClipboard(13, plainBuffer)
            PutClipboard(fmt, bytes)
        } finally DllCall("CloseClipboard")
        captured := AnkiFieldsNormalizeSelection(A_Clipboard)
        Check(captured = plain, "real clipboard plain text")
        capturedFields := AnkiFieldsParse(captured, AnkiFieldsClipboardStyles(captured))
        for name, value in fields
            Check(capturedFields[name] == value, "real clipboard result: " name)
    } finally A_Clipboard := saved
}
FileAppend count " rich capture checks passed.`n", "*"
} catch Error as err {
    FileAppend err.Message " line " err.Line "`n", "**"
    ExitApp 1
}
ExitApp 0

Check(condition, message) {
    global count
    if !condition
        throw Error("Failed: " message)
    count++
}

BuildHtmlClipboard(fragment) {
    prefix := "<html><body>ä<!--StartFragment-->"
    suffix := "<!--EndFragment--></body></html>"
    header := "Version:1.0`r`nStartHTML:{1:010d}`r`nEndHTML:{2:010d}`r`nStartFragment:{3:010d}`r`nEndFragment:{4:010d}`r`n"
    htmlStart := StrPut(Format(header, 0, 0, 0, 0), "UTF-8")-1
    start := htmlStart + StrPut(prefix, "UTF-8")-1
    finish := start + StrPut(fragment, "UTF-8")-1
    end := finish + StrPut(suffix, "UTF-8")-1
    payload := Format(header, htmlStart, end, start, finish) prefix fragment suffix
    dataBuffer := Buffer(StrPut(payload, "UTF-8"))
    StrPut(payload, dataBuffer, "UTF-8")
    return dataBuffer
}

PutClipboard(formatId, buffer) {
    handle := DllCall("GlobalAlloc", "UInt", 0x2, "UPtr", buffer.Size, "Ptr")
    if !handle
        throw Error("Could not allocate clipboard fixture")
    ptr := DllCall("GlobalLock", "Ptr", handle, "Ptr")
    if !ptr {
        DllCall("GlobalFree", "Ptr", handle)
        throw Error("Could not lock clipboard fixture")
    }
    DllCall("RtlMoveMemory", "Ptr", ptr, "Ptr", buffer.Ptr, "UPtr", buffer.Size)
    DllCall("GlobalUnlock", "Ptr", handle)
    if !DllCall("SetClipboardData", "UInt", formatId, "Ptr", handle, "Ptr") {
        DllCall("GlobalFree", "Ptr", handle)
        throw Error("Could not publish clipboard fixture")
    }
}
