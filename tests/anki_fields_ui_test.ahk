#Requires AutoHotkey v2.0
#Include ..\lib\anki_fields_ui.ahk
#SingleInstance Force
SendMode "Input"
SetTitleMatchMode 3

; The production Capture path runs in a real foreground Edit control.
; Use a different shortcut so the installed script remains untouched.
; All Anki calls go to a fake object. Any write is a test failure.
prior := WinExist("A")
fixture := 0
partialMode := A_Args.Length && A_Args[1] = "--partial"
sample := "
(
[Meaning 1] die Persönlichkeit = personality / character
[Example for Meaning 1] Sie hat eine sehr offene und herzliche Persönlichkeit. (She has a very open and warm personality.)
[Note for Meaning 1] Unlike English personality (Persönlichkeit haben).
Related word: die Person = person. Die Person names a human being.
)"
if partialMode
    sample := "[Meaning 2] erfassen = to record, register, or collect (data, facts, or items)`n[Note for Meaning 2] Neutral, formal, and technical register."
fake := FixtureAnki()
SetTimer CheckPreview, 100
SetTimer (*) => Finish(1, "Timed out waiting for preview"), -10000
if A_Args.Length && A_Args[1] = "--capture" {
    ; Optional interactive smoke test. Never send a copy command if our
    ; own fixture is not the active foreground window.
    fixture := Gui("+AlwaysOnTop", "Anki fields synthetic capture test")
    sourceCtrl := fixture.AddEdit("w520 r8", sample)
    Hotkey "#+F12", (*) => SetTimer(CaptureFixture, -200)
    fixture.Show("AutoSize Center")
    WinActivate "ahk_id " fixture.Hwnd
    if !WinWaitActive("ahk_id " fixture.Hwnd,, 2)
        Finish(1, "Could not activate synthetic fixture")
    sourceCtrl.Focus()
    SendMessage 0xB1, 0, -1,, "ahk_id " sourceCtrl.Hwnd
    SendLevel 2
    SendEvent "#+{F12}"
    SendLevel 0
} else {
    ; Regression test without foreground keyboard dependence.
    fields := AnkiFieldsParse(sample)
    before := AnkiFieldsSnapshot(fake, AnkiFieldsCurrentNote(fake), fields)
    AnkiFieldsPreview(fake, before, fields, false)
}
CaptureFixture() {
    global fixture, sourceCtrl, fake
    if !WinActive("ahk_id " fixture.Hwnd)
        Finish(1, "Synthetic fixture lost foreground before capture")
    sourceCtrl.Focus()
    SendMessage 0xB1, 0, -1,, "ahk_id " sourceCtrl.Hwnd
    AnkiFieldsCapture(fake)
}

CheckPreview() {
    global fake, partialMode
    pid := DllCall("GetCurrentProcessId", "UInt")
    errorWindow := WinExist("Anki note fields ahk_class #32770 ahk_pid " pid)
    if errorWindow {
        errorText := WinGetText("ahk_id " errorWindow)
        ControlClick "Button1", "ahk_id " errorWindow
        Finish(1, "Unexpected error: " errorText)
    }
    hwnd := WinExist("Anki note fields ahk_class AutoHotkeyGUI ahk_pid " pid)
    if !hwnd
        return
    SetTimer CheckPreview, 0
    try {
        title := "ahk_id " hwnd
        details := ControlGetText("Edit1", title)
        if partialMode {
            if !InStr(details, "New: erfassen = to record, register, or collect")
                throw Error("Meaning 2 not mapped to meaning in partial preview.")
            if !InStr(details, "New: Neutral, formal, and technical register.")
                throw Error("Captured note missing from partial preview.")
            for _, absent in ["de_1", "en_1", "see_also"] {
                if InStr(details, absent)
                    throw Error("Uncaptured field appeared in preview: " absent)
            }
            if ControlGetText("Button1", title) != "meaning" || ControlGetChecked("Button1", title) != 1
                throw Error("Captured empty meaning destination should be checked.")
            if !InStr(ControlGetText("Button2", title), "think") || ControlGetChecked("Button2", title) != 0
                throw Error("Existing think should not be preselected.")
            if ControlGetText("Button3", title) != "Fill selected fields" || ControlGetText("Button4", title) != "Cancel"
                throw Error("Partial preview contains unexpected destination controls.")
            cancelButton := "Button4"
        } else {
            if !InStr(details, "New: die Persönlichkeit = personality / character")
                throw Error("Meaning missing from preview.")
            if !InStr(details, "herzliche <b>Persönlichkeit</b>")
                throw Error("Bold expression missing from preview.")
            if !InStr(details, "Existing: Existing fixture note")
                throw Error("Existing value missing from preview.")
            if ControlGetText("Button1", title) != "meaning" || ControlGetChecked("Button1", title) != 1
                throw Error("Empty meaning field should be preselected.")
            if ControlGetChecked("Button4", title) != 0
                throw Error("Existing think field should not be preselected.")
            cancelButton := "Button7"
        }
        if fake.writes != 0 || fake.reads != 1
            throw Error("Unexpected fake API calls.")
        ControlClick cancelButton, title,,,, "NA"
        Sleep 200
        if WinExist(title)
            throw Error("Cancel failed to close preview.")
        Finish(0, partialMode ? "PASS: native partial preview only captured meaning and think; cancellation, zero writes." : "PASS: real preview with safe defaults, cancellation, zero writes.")
    } catch Error as err {
        if WinExist("ahk_id " hwnd)
            WinClose "ahk_id " hwnd
        Finish(1, err.Message)
    }
}

Finish(code, message) {
    global fixture, prior
    try fixture.Destroy()
    if IsObject(fixture) && prior && WinExist("ahk_id " prior)
        WinActivate "ahk_id " prior
    FileAppend message "`n", code = 0 ? "*" : "**"
    ExitApp code
}

class FixtureAnki {
    writes := 0
    reads := 0
    Call(action, params := unset) {
        switch action {
            case "guiSelectedNotes": return [101]
            case "guiReviewActive": return false
            case "notesInfo":
                this.reads++
                fields := Map()
                for name in ["meaning", "de_1", "en_1", "think", "see_also"]
                    fields[name] := Map("value", name = "think" ? "Existing fixture note" : "", "order", A_Index-1)
                return [Map("noteId", 101, "modelName", "Fixture", "fields", fields)]
            case "updateNoteFields":
                this.writes++
                throw Error("Writes are not allowed in this test.")
            default: throw Error("Unexpected fake API action: " action)
        }
    }
}
