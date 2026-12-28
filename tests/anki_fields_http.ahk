#Requires AutoHotkey v2.0
#Include ..\lib\anki_fields.ahk

try {
    result := AnkiFieldsRequest("updateNoteFields", Map("note", Map("id", 101, "fields", Map("de_2", "Sie hat eine <b>Persönlichkeit</b>."))), Integer(A_Args[1]))
    if result != ""
        throw Error("Unexpected update response")
    result := AnkiFieldsRequest("notesInfo", Map("notes",[101]), Integer(A_Args[1]))
    if result[1]["fields"]["de_2"]["value"] != "Sie hat eine <b>Persönlichkeit</b>."
        throw Error("Unicode or HTML changed")
    FileAppend "HTTP UTF-8 round trip passed.`n", "*"
} catch Error as err {
    FileAppend err.Message " line " err.Line "`n", "**"
    ExitApp 1
}
ExitApp 0
