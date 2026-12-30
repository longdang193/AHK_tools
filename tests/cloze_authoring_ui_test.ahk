#Requires AutoHotkey v2.0
#Include ..\lib\cloze_authoring.ahk
#SingleInstance Force
SendMode "Input"
SetTitleMatchMode 3

; Synthetic Edit control and isolated hotkey. Never register the real Win+Shift+Z
; while the user's Tools.ahk is running.
prior := WinExist("A")
originalClipboard := ClipboardAll()
fixture := Gui("+AlwaysOnTop", "Numbered cloze synthetic editor")
editor := fixture.AddEdit("w700 r8")
sentinel := "numbered-cloze-test-clipboard"
A_Clipboard := sentinel
scenarios := [
    {source: "avoid duration-based timers", selected: "avoid duration-based timers", number: "1", expected: "INSTART-c1::avoid duration-based timers::c1-INEND", fail: ""},
    {source: "INSTART-c1::avoid duration-based timers::c1-INEND", selected: "duration-based", number: "2", expected: "INSTART-c1::avoid INSTART-c2::duration-based::c2-INEND timers::c1-INEND", fail: ""},
    {source: "avoid INSTART-c2::duration-based::c2-INEND timers", selected: "avoid INSTART-c2::duration-based::c2-INEND timers", number: "1", expected: "INSTART-c1::avoid INSTART-c2::duration-based::c2-INEND timers::c1-INEND", fail: ""},
    {source: "Persönlichkeit – Übergröße", selected: "Persönlichkeit – Übergröße", number: "3", expected: "INSTART-c3::Persönlichkeit – Übergröße::c3-INEND", fail: ""},
    {source: "Nothing changes", selected: "Nothing changes", number: "cancel", expected: "Nothing changes", fail: ""},
    {source: "No bad index", selected: "No bad index", number: "0", expected: "No bad index", fail: "positive whole number"},
    {source: "INSTART-c1::avoid timers::c1-INEND", selected: "timers::c1-INEND", number: "2", expected: "INSTART-c1::avoid timers::c1-INEND", fail: "unmatched cloze"},
    {source: "Selection changes", selected: "Selection", number: "2", expected: "Selection changes", fail: "selection changed", change: true}
]
useHotkey := A_Args.Length && A_Args[1] = "--hotkey"
choiceSeen := false
errorSeen := false
index := 0
results := []
Hotkey "#+F12", (*) => SetTimer(Invoke, -60)
fixture.Show("AutoSize Center")
WinActivate "ahk_id " fixture.Hwnd
if !WinWaitActive("ahk_id " fixture.Hwnd,, 2)
    Finish(2, "SKIP: could not activate synthetic fixture")
SetTimer InspectDialog, 50
SetTimer (*) => Finish(1, "Timed out"), -40000
Next()

Next() {
    global index, scenarios, editor, fixture, choiceSeen, errorSeen, useHotkey
    index++
    if index > scenarios.Length
        Finish(0, "PASS: " results.Length " native selection/dialog/replacement/cancellation checks; clipboard preserved.")
    item := scenarios[index]
    choiceSeen := false
    errorSeen := false
    editor.Value := item.source
    WinActivate "ahk_id " fixture.Hwnd
    if !WinWaitActive("ahk_id " fixture.Hwnd,, 1)
        Finish(2, "SKIP: synthetic editor lost foreground")
    editor.Focus()
    at := InStr(item.source, item.selected, true)-1
    SendMessage 0xB1, at, at+StrLen(item.selected),, "ahk_id " editor.Hwnd
    if useHotkey {
        SendLevel 2
        SendEvent "#+{F12}"
        SendLevel 0
    } else
        SetTimer Invoke, -60
}
Invoke() {
    global fixture, scenarios, index, editor, choiceSeen, errorSeen
    if !WinActive("ahk_id " fixture.Hwnd)
        Finish(2, "SKIP: synthetic editor lost foreground before hotkey capture")
    try ClozeAuthorSelection()
    catch Error as err
        Finish(1, err.Message " line " err.Line)
    Sleep 100
    item := scenarios[index]
    if !choiceSeen
        Finish(1, "Prompt was not displayed for case " index)
    if (item.fail != "") != errorSeen
        Finish(1, "Unexpected validation dialog for case " index)
    if !(editor.Value == item.expected)
        Finish(1, "Editor mismatch at case " index ": " editor.Value)
    if !(A_Clipboard == sentinel)
        Finish(1, "Clipboard changed at case " index)
    results.Push(index)
    FileAppend "PASS case " index "`n", "*"
    SetTimer Next, -50
}
InspectDialog() {
    global index, scenarios, choiceSeen, errorSeen, editor
    pid := DllCall("GetCurrentProcessId", "UInt")
    hwnd := WinExist("Cloze ahk_pid " pid)
    if !hwnd
        return
    title := "ahk_id " hwnd
    item := scenarios[index]
    input := 0
    try input := ControlGetHwnd("Edit1", title)
    if input && !choiceSeen {
        if ControlGetText("Edit1", title) != "1"
            Finish(1, "Default index is not 1")
        choiceSeen := true
        if item.number = "cancel" {
            ControlClick "Button2", title
            return
        }
        ControlSetText item.number, "Edit1", title
        if item.HasOwnProp("change")
            SendMessage 0xB1, 0, 0,, "ahk_id " editor.Hwnd
        ControlClick "Button1", title
    } else if !input && choiceSeen && !errorSeen {
        msg := WinGetText(title)
        if !InStr(msg, item.fail) || item.fail = ""
            Finish(1, "Unexpected error: " msg)
        errorSeen := true
        ControlClick "Button1", title
    }
}
Finish(code, message) {
    global originalClipboard, prior, fixture
    try fixture.Destroy()
    A_Clipboard := originalClipboard
    if prior && WinExist("ahk_id " prior)
        WinActivate "ahk_id " prior
    FileAppend message "`n", code = 0 ? "*" : "**"
    ExitApp code
}
