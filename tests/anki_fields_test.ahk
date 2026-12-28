#Requires AutoHotkey v2.0
#Include ..\lib\anki_fields.ahk

sample := "
(
[Meaning 1] die Persönlichkeit = personality / character
[Example for Meaning 1] Sie hat eine sehr offene und herzliche Persönlichkeit. (She has a very open and warm personality.)
[Note for Meaning 1] Neutral register. Refers to the sum of traits, attitudes, and behaviors that make an individual distinct. Unlike English personality, it is often used with a positive evaluative tone—saying someone "has personality" (Persönlichkeit haben) usually implies strength of character or charisma.
Related word: die Person = person. Die Person simply names an individual human being (or a character in a story), while die Persönlichkeit focuses on their inner traits and psychological makeup.
)"
count := 0
try {
    result := AnkiFieldsParse(sample)
    Check(result.Count = 5, "exact five fields")
    Check(result["meaning"] == "die Persönlichkeit = personality / character", "meaning retained")
    Check(result["de_1"] == "Sie hat eine sehr offene und herzliche <b>Persönlichkeit</b>.", "bold lexical target")
    Check(result["en_1"] == "She has a very open and warm personality.", "translation without parentheses")
    Check(InStr(result["think"], "Unlike English <i>personality</i>,") > 0, "italic English term")
    Check(InStr(result["think"], 'someone &quot;has personality&quot; (<i>Persönlichkeit haben</i>)') > 0, "context emphasis")
    Check(InStr(result["see_also"], "die Person = person. <i>Die Person</i>") = 1, "related definition preserved")
    Check(InStr(result["see_also"], "while <i>die Persönlichkeit</i> focuses") > 0, "related commentary emphasized")
    Check(AnkiFieldsParse(StrReplace(sample, "herzliche Persönlichkeit", "herzliche **Persönlichkeit**"))["de_1"] == result["de_1"], "explicit Markdown")
    Check(AnkiFieldsParse(StrReplace(sample, "warm personality.", "warm personality (and character)."))["en_1"] == "She has a very open and warm personality (and character).", "nested translation parentheses")
    example2 := "[Meaning 2] erfassen = to record, register, or collect (data, facts, or items)`n`n[Example for Meaning 2] Die App erfasst automatisch deine täglichen Schritte und deinen Schlaf. (The app automatically tracks your daily steps and your sleep.)`n`n[Note for Meaning 2] Neutral, formal, and technical register.`n`nRelated word: aufschreiben = to write down. Aufschreiben is everyday and manual."
    parsed2 := AnkiFieldsParse(example2)
    Check(parsed2.Count = 5 && parsed2["meaning"] == "erfassen = to record, register, or collect (data, facts, or items)", "Meaning 2 maps to fixed meaning field")
    Check(parsed2["de_1"] == "Die App erfasst automatisch deine täglichen Schritte und deinen Schlaf.", "inflected original sentence preserved")
    Check(parsed2["en_1"] == "The app automatically tracks your daily steps and your sleep.", "second meaning example translation")
    Check(AnkiFieldsParse("## Meaning 2`n" example2)["meaning"] == parsed2["meaning"], "optional matching heading")
    Reject(() => AnkiFieldsParse("Meaning 1`n" example2), "mismatching heading")
    partial := AnkiFieldsParse(RegExReplace(example2, "s)`n`nRelated word:.*$", ""))
    Check(partial.Count = 4 && !partial.Has("see_also"), "missing related word skipped")
    onlyMeaning := AnkiFieldsParse("[Meaning 7] Test = test")
    Check(onlyMeaning.Count = 1 && onlyMeaning["meaning"] == "Test = test", "only meaning")
    plainExample := AnkiFieldsParse("[Example for Meaning 2] Ein **Test**.")
    Check(plainExample.Count = 1 && plainExample["de_1"] == "Ein <b>Test</b>.", "missing meaning and translation skipped")
    onlyNote := AnkiFieldsParse("[Note for Meaning 8] Kontext.")
    Check(onlyNote.Count = 1 && onlyNote["think"] == "Kontext.", "only note")
    onlyRelated := AnkiFieldsParse("**Related word**: der Test = test. Der Test ist nützlich.")
    Check(onlyRelated.Count = 1 && onlyRelated.Has("see_also"), "alternate bold related heading")
    emptyRelated := AnkiFieldsParse("[Meaning 2] Test = test`nRelated word:")
    Check(emptyRelated.Count = 1 && !emptyRelated.Has("see_also"), "empty related section skipped")
    Reject(() => AnkiFieldsParse("[Meaning 2]`nRelated word:"), "all empty recognized sections rejected")
    Reject(() => AnkiFieldsParse("[Example for Meaning 1] Beispiel. (Incomplete translation"), "malformed translation rejected")
    Reject(() => AnkiFieldsParse("[Example for Meaning 1] Beispiel.)"), "unmatched closing parenthesis rejected")
    Check(AnkiFieldsParse("[Meaning 37] Test = test`n[Example for Meaning 37] Ein Test (im Kontext).")["de_1"] == "Ein <b>Test</b> (im Kontext).", "plain example with balanced internal parentheses")
    Check(!AnkiFieldsParse("[Example for Meaning 21] Ein Test.").Has("en_1"), "no fabricated translation")
    Check(!AnkiFieldsParse("[Meaning 42] Test = test`n[Example for Meaning 42] Ein Test. ()").Has("en_1"), "empty translation omitted")
    Reject(() => AnkiFieldsParse("[Meaning 42] Test = test`n[Example for Meaning 43] Ein Test."), "mixed higher meaning numbers rejected")
    Check(AnkiFieldsFormat("<script>alert(1)</script> & **Wort**") == "&lt;script&gt;alert(1)&lt;/script&gt; &amp; <b>Wort</b>", "escape untrusted HTML")
    Check(AnkiFieldsFormat("Persönlichkeiten, Persönlichkeit", "b", ["Persönlichkeit"]) == "Persönlichkeiten, <b>Persönlichkeit</b>", "avoid substring")
    Reject(() => AnkiFieldsParse(StrReplace(sample, "[Note for Meaning 1]", "[Note for Meaning 2]")), "mixed meaning numbers")
    Reject(() => AnkiFieldsParse(StrReplace(sample, "personality.)", "personality.")), "incomplete translation")
    Reject(() => AnkiFieldsParse("arbitrary selected text"), "unstructured selection")
    api := FakeAnki()
    Check(AnkiFieldsCurrentNote(api) = 101, "review cardId resolves note")
    api.selected := [101]
    Check(AnkiFieldsCurrentNote(api) = 101, "agreeing Browser/reviewer")
    api.selected := [102]
    Reject(() => AnkiFieldsCurrentNote(api), "ambiguous Browser/reviewer")
    api.reviewActive := false
    Check(AnkiFieldsCurrentNote(api) = 102, "Browser-only note")
    api.selected := [101,102]
    Reject(() => AnkiFieldsCurrentNote(api), "multi-selection")
    api.selected := []
    Reject(() => AnkiFieldsCurrentNote(api), "no current note")
    api.selected := [101]
    before := AnkiFieldsSnapshot(api, 101, result)
    Check(before.values["think"] == "Existing notes", "snapshot existing field")
    selected := Map("de_1", result["de_1"], "meaning", result["meaning"])
    AnkiFieldsApply(api, before, selected)
    Check(api.writes = 1, "one write for chosen fields")
    Check(api.fields["think"]["value"] == "Existing notes", "preserve nonselected existing value")
    Check(api.fields["unrelated"]["value"] == "Keep me", "preserve unrelated field")
    Check(api.fields["de_1"]["value"] == result["de_1"], "persist bold HTML")
    ; A partial block writes only fields supplied by the source selection.
    partialApi := FakeAnki()
    partialApi.selected := [101], partialApi.reviewActive := false
    partialApi.fields["en_1"]["value"] := "Existing translation"
    partialApi.fields["see_also"]["value"] := "Existing related words"
    partialFields := AnkiFieldsParse("[Meaning 37] Test = test`n[Example for Meaning 37] Ein **Test**.")
    partialBefore := AnkiFieldsSnapshot(partialApi, 101, partialFields)
    Check(partialBefore.values.Count = 2 && partialBefore.values.Has("meaning") && partialBefore.values.Has("de_1"), "snapshot only captured destinations")
    Reject(() => AnkiFieldsApply(partialApi, partialBefore, Map("en_1", "")), "cannot inject uncaptured translation field")
    Check(partialApi.writes = 0, "no write on uncaptured field")
    AnkiFieldsApply(partialApi, partialBefore, partialFields)
    Check(partialApi.writes = 1 && partialApi.fields["meaning"]["value"] == "Test = test" && partialApi.fields["de_1"]["value"] == "Ein <b>Test</b>.", "partial capture updates fixed destination names")
    Check(partialApi.fields["en_1"]["value"] == "Existing translation", "missing translation untouched")
    Check(partialApi.fields["think"]["value"] == "Existing notes", "missing note untouched")
    Check(partialApi.fields["see_also"]["value"] == "Existing related words", "missing related field untouched")
    Check(partialApi.fields["unrelated"]["value"] == "Keep me", "unrelated field untouched")
    partialApi.fields.Delete("en_1")
    Check(AnkiFieldsSnapshot(partialApi, 101, partialFields).values.Count = 2, "missing uncaptured destination does not block partial capture")
    before := AnkiFieldsSnapshot(api, 101, result)
    api.fields["think"]["value"] := "Changed while preview open"
    Reject(() => AnkiFieldsApply(api, before, selected), "reject stale field snapshot")
    Check(api.writes = 1, "no stale write")
    before := AnkiFieldsSnapshot(api, 101, result)
    api.selected := [102]
    Reject(() => AnkiFieldsApply(api, before, selected), "reject changed note")
    Check(api.writes = 1, "no wrong-note write")
    api.selected := [101]
    api.fields.Delete("en_1")
    Reject(() => AnkiFieldsSnapshot(api, 101, result), "missing destination field")
    Check(InStr(AnkiFieldsJson(Map("id", 101, "text", "Persönlichkeit")), '"text":"Persönlichkeit"') > 0, "UTF-8 request preserving text")
    ; Real AnkiConnect serializes non-ASCII text as JSON escapes, including
    ; the em dash that caused the false failure on the user's current note.
    rawJson := '["\u2014","\u00fc","\uD83D\uDE00","\\u2014","\\","\"","a\nb"]'
    values := Jxon_Load(&rawJson)
    Check(values[1] == Chr(0x2014), "escaped em dash decoded")
    Check(values[2] == Chr(0xFC), "escaped umlaut decoded")
    Check(values[3] == Chr(0x1F600), "escaped supplementary character decoded")
    Check(values[4] == "\u2014" && values[5] == "\", "literal backslash not double decoded")
    Check(values[6] == '"' && values[7] == "a`nb", "quote and newline escapes decoded")
    Reject(() => Jxon_DecodeString("\uD83D"), "unpaired high surrogate rejected")
    Reject(() => Jxon_DecodeString("\uDE00"), "unpaired low surrogate rejected")
    Reject(() => Jxon_DecodeString("\u20G4"), "malformed Unicode escape rejected")
    Check(AnkiFieldsSavedEqual("f" Chr(0xFC) "r <b>Wort</b>", "fu" Chr(0x0308) "r <b>Wort</b>"), "NFC composition equivalent")
    Check(!AnkiFieldsSavedEqual("f" Chr(0xFC) "r Wort", "fu" Chr(0x0308) "r <b>Wort</b>"), "markup changes still rejected")
    Check(!AnkiFieldsSavedEqual("Wort", "wort"), "case changes still rejected")
    normal := FakeAnki()
    normal.selected := [101], normal.reviewActive := false, normal.normalize := true
    before := AnkiFieldsSnapshot(normal, 101, result)
    expected := "fu" Chr(0x0308) "r <b>Wort</b> " Chr(0x2014)
    AnkiFieldsApply(normal, before, Map("de_1", expected))
    Check(normal.writes = 1 && normal.fields["de_1"]["value"] == "f" Chr(0xFC) "r <b>Wort</b> " Chr(0x2014), "native-style NFC storage accepted after one write")
    before := AnkiFieldsSnapshot(normal, 101, result)
    normal.tamper := true
    Reject(() => AnkiFieldsApply(normal, before, Map("de_1", "<b>Different word</b>")), "changed markup after write rejected")
    Check(normal.writes = 2, "unverified write never retried")
    before := AnkiFieldsSnapshot(normal, 101, result)
    Reject(() => AnkiFieldsApply(normal, before, Map("de_1", "abc" Chr(1))), "unsupported control rejected before write")
    Check(normal.writes = 2, "no write when unsupported control present")
    FileAppend count " checks passed.`n", "*"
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

Reject(fn, message) {
    try fn.Call()
    catch {
        Check(true, message)
        return
    }
    Check(false, message)
}

class FakeAnki {
    selected := []
    reviewActive := true
    writes := 0
    normalize := false
    tamper := false
    fields := Map()
    __New() {
        for name in ["meaning","de_1","en_1","think","see_also","unrelated"]
            this.fields[name] := Map("value", name = "think" ? "Existing notes" : name = "unrelated" ? "Keep me" : "", "order", A_Index - 1)
    }
    Call(action, params := unset) {
        switch action {
            case "guiSelectedNotes": return this.selected
            case "guiReviewActive": return this.reviewActive
            case "guiCurrentCard": return Map("cardId", 123)
            case "cardsInfo": return [Map("cardId",123,"note",101)]
            case "notesInfo": return [Map("noteId", params["notes"][1], "modelName", "Fixture", "fields", this.fields)]
            case "updateNoteFields":
                this.writes++
                for name, value in params["note"]["fields"]
                    this.fields[name]["value"] := this.tamper ? RegExReplace(value, "<[^>]+>") : this.normalize ? StrReplace(value,"u" Chr(0x0308),Chr(0xFC)) : value
                return ""
            default: throw Error("Unsupported mock action")
        }
    }
}
