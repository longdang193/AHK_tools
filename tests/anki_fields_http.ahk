#Requires AutoHotkey v2.0
#Include ..\lib\anki_fields.ahk

port := Integer(A_Args[1])
try {
    ; Include actual problematic ASCII-escaped punctuation, a supplementary
    ; scalar, a literal escape sequence, and decomposed German text.
    value := "fu" Chr(0x0308) "r <b>Wort</b> " Chr(0x2014) " " Chr(0x1F600) " literal \u2014"
    fields := Map("de_2", value)
    before := AnkiFieldsSnapshot(MockCall, AnkiFieldsCurrentNote(MockCall), fields)
    AnkiFieldsApply(MockCall, before, fields)
    result := AnkiFieldsSnapshot(MockCall, 101, fields)
    if !(result.values["de_2"] == "f" Chr(0xFC) "r <b>Wort</b> " Chr(0x2014) " " Chr(0x1F600) " literal \u2014")
        throw Error("Unicode or HTML changed after read-back")
    FileAppend "HTTP ASCII-escaped Unicode and NFC round trip passed.`n", "*"
} catch Error as err {
    FileAppend err.Message " line " err.Line "`n", "**"
    ExitApp 1
}
ExitApp 0

MockCall(action, params := unset) {
    global port
    return IsSet(params) ? AnkiFieldsRequest(action, params, port) : AnkiFieldsRequest(action,,port)
}
