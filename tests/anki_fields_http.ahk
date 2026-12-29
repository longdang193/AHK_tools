#Requires AutoHotkey v2.0
#Include ..\lib\anki_fields.ahk

port := Integer(A_Args[1])
try {
    ; Include actual problematic ASCII-escaped punctuation, a supplementary
    ; scalar, a literal escape sequence, and decomposed German text.
    value := "fu" Chr(0x0308) "r <b>Wort</b> " Chr(0x2014) " " Chr(0x1F600) " literal \u2014 " AnkiFieldsFormat(Chr(96) "künstlerisch" Chr(96))
    meaning := "erfassen = to record, register, or collect (data, facts, or items)"
    fields := Map("meaning", meaning, "de_1", value)
    before := AnkiFieldsSnapshot(MockCall, AnkiFieldsCurrentNote(MockCall), fields)
    if before.values.Count != 2 || before.values.Has("en_1")
        throw Error("Partial snapshot included an uncaptured field")
    AnkiFieldsApply(MockCall, before, fields)
    result := AnkiFieldsSnapshot(MockCall, 101, fields)
    if result.values["meaning"] != meaning
        throw Error("Meaning did not reach the fixed destination field")
    if !(result.values["de_1"] == "f" Chr(0xFC) "r <b>Wort</b> " Chr(0x2014) " " Chr(0x1F600) " literal \u2014 <code>künstlerisch</code>")
        throw Error("Unicode or HTML changed after read-back")
    FileAppend "HTTP partial meaning/de_1 mapping, ASCII-escaped Unicode and NFC round trip passed.`n", "*"
} catch Error as err {
    FileAppend err.Message " line " err.Line "`n", "**"
    ExitApp 1
}
ExitApp 0

MockCall(action, params := unset) {
    global port
    return IsSet(params) ? AnkiFieldsRequest(action, params, port) : AnkiFieldsRequest(action,,port)
}
