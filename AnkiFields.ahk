#Requires AutoHotkey v2.0
#Include lib\anki_fields.ahk
#SingleInstance Force
SendMode "Input"

; Win+Shift+N: capture selected AI response, preview, then fill current note.
#+n::AnkiFieldsCapture()

AnkiFieldsCapture() {
    static busy := false
    if busy
        return
    busy := true
    try {
        saved := ClipboardAll()
        try {
            A_Clipboard := ""
            ; Avoid sending Ctrl+C with the hotkey modifiers still held.
            KeyWait "n"
            KeyWait "LWin"
            KeyWait "RWin"
            KeyWait "Shift"
            Send "^c"
            if !ClipWait(1.5)
                throw Error("No selected text was copied.")
            text := A_Clipboard
        } finally A_Clipboard := saved
        fields := AnkiFieldsParse(text)
        call := AnkiFieldsRequest
        before := AnkiFieldsSnapshot(call, AnkiFieldsCurrentNote(call), fields)
        AnkiFieldsPreview(call, before, fields)
    } catch Error as err {
        MsgBox err.Message, "Anki note fields", "Icon!"
    } finally busy := false
}

AnkiFieldsPreview(call, before, fields) {
    ; Existing values are never preselected. User sees the raw HTML that Anki
    ; will receive, including explicit bold/italic tags.
    gui := Gui("+AlwaysOnTop +OwnDialogs", "Anki note fields")
    gui.SetFont("s10", "Segoe UI")
    gui.AddText("w680", "Note " before.id " · " before.model "`nFirst field: " before.summary)
    gui.AddText("w680", "Review the values below. Existing nonempty fields are unchecked to prevent accidental replacement.")
    choices := Map()
    details := ""
    for name in ["meaning_2", "de_2", "en_2", "think", "see_also"] {
        old := before.values[name]
        same := old == fields[name]
        options := (same ? "Disabled " : "") (old = "" && !same ? "Checked" : "")
        choices[name] := gui.AddCheckbox("w680 " options, name (same ? " (already matches)" : old != "" ? " (replace existing value)" : ""))
        details .= name "`r`n"
        if old != ""
            details .= "Existing: " old "`r`n"
        details .= "New: " fields[name] "`r`n`r`n"
    }
    gui.AddEdit("w680 r13 ReadOnly", details)
    apply := gui.AddButton("w140 Default", "Fill selected fields")
    cancel := gui.AddButton("x+12 w100", "Cancel")
    gui.OnEvent("Close", (*) => gui.Destroy())
    gui.OnEvent("Escape", (*) => gui.Destroy())
    cancel.OnEvent("Click", (*) => gui.Destroy())
    apply.OnEvent("Click", (*) => AnkiFieldsConfirm(gui, call, before, fields, choices, apply))
    gui.Show("AutoSize Center")
    ; Wait until preview closes so another capture cannot target a different
    ; Anki note while this operation is pending.
    WinWaitClose("ahk_id " gui.Hwnd)
}

AnkiFieldsConfirm(gui, call, before, fields, choices, button) {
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
        gui.Destroy()
        TrayTip "Updated " chosen.Count " field(s).", "Anki note fields"
    } catch Error as err {
        ; Do not retry after an uncertain write; require recapture.
        gui.Destroy()
        MsgBox err.Message "`nInspect the note before running again.", "Anki note fields", "Icon!"
    }
}
