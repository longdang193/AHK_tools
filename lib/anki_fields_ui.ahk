#Requires AutoHotkey v2.0
#Include anki_fields.ahk
#Include %A_LineFile%\..\Appearance.ahk

AnkiFieldsCapture(call := unset) {
    static busy := false
    if busy
        return
    busy := true
    try {
        sourceWindow := WinExist("A")
        if !sourceWindow
            throw Error("No active source window.")
        saved := ClipboardAll()
        try {
            A_Clipboard := ""
            ; Avoid sending Ctrl+C with the hotkey modifiers still held.
            KeyWait "n"
            KeyWait "LWin"
            KeyWait "RWin"
            KeyWait "Shift"
            if !WinActive("ahk_id " sourceWindow)
                throw Error("Source window changed. Select the text again.")
            Send "^c"
            if !ClipWait(1.5)
                throw Error("No selected text was copied.")
            text := A_Clipboard
            styles := AnkiFieldsClipboardStyles(AnkiFieldsNormalizeSelection(text))
        } finally A_Clipboard := saved
        fields := AnkiFieldsParse(text, styles)
        if !IsSet(call)
            call := AnkiFieldsRequest
        before := AnkiFieldsSnapshot(call, AnkiFieldsCurrentNote(call), fields)
        AnkiFieldsPreview(call, before, fields)
    } catch Error as err {
        MsgBox err.Message, "Anki note fields", "Icon!"
    } finally busy := false
}

AnkiFieldsPreview(call, before, fields, activate := true) {
    ; Existing values are never preselected. User sees the raw HTML that Anki
    ; will receive, including explicit bold/italic tags.
    preview := Gui("+AlwaysOnTop +OwnDialogs", "Anki note fields")
    preview.SetFont("s10", "Segoe UI")
    preview.AddText("w680", "Note " before.id " · " before.model "`nFirst field: " before.summary)
    preview.AddText("w680", "Only captured fields are shown. Existing nonempty fields are unchecked to prevent accidental replacement.")
    choices := Map()
    details := ""
    destinations := AnkiFieldsDestinations()
    for section in ["meaning", "example", "translation", "note", "related"] {
        name := destinations[section]
        if !fields.Has(name)
            continue
        old := before.values[name]
        same := old == fields[name]
        options := (same ? "Disabled " : "") (old = "" && !same ? "Checked" : "")
        choices[name] := preview.AddCheckbox("w680 " options, name (same ? " (already matches)" : old != "" ? " (replace existing value)" : ""))
        details .= name "`r`n"
        if old != ""
            details .= "Existing: " old "`r`n"
        details .= "New: " fields[name] "`r`n`r`n"
    }
    preview.AddEdit("w680 r13 ReadOnly", details)
    apply := preview.AddButton("w140 Default", "Fill selected fields")
    cancel := preview.AddButton("x+12 w100", "Cancel")
    preview.OnEvent("Close", (*) => preview.Destroy())
    preview.OnEvent("Escape", (*) => preview.Destroy())
    cancel.OnEvent("Click", (*) => preview.Destroy())
    apply.OnEvent("Click", (*) => AnkiFieldsConfirm(preview, call, before, fields, choices, apply))
    AHKThemeApply(preview,[apply])
    hwnd := preview.Hwnd
    preview.Show("AutoSize Center" (activate ? "" : " NA"))
    ; Wait until preview closes so another capture cannot target a different
    ; Anki note while this operation is pending.
    WinWaitClose("ahk_id " hwnd)
}

AnkiFieldsConfirm(preview, call, before, fields, choices, button) {
    chosen := Map()
    for name, check in choices {
        if check.Value = 1 && !(before.values[name] == fields[name])
            chosen[name] := fields[name]
    }
    if chosen.Count = 0 {
        MsgBox "No changed fields selected.", "Anki note fields", "Icon!"
        return
    }
    button.Enabled := false
    try {
        AnkiFieldsApply(call, before, chosen)
        preview.Destroy()
        TrayTip "Updated " chosen.Count " field(s).", "Anki note fields"
    } catch Error as err {
        ; Do not retry after an uncertain write; require recapture.
        preview.Destroy()
        MsgBox err.Message "`nInspect the note before running again.", "Anki note fields", "Icon!"
    }
}
