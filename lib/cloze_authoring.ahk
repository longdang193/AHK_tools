#Include %A_LineFile%\..\Appearance.ahk
; Numbered authoring for Langcloze. Legacy flat markers are not rewritten.
ClozeWrapNumbered(text, number := "1") {
    index := Trim(number)
    ; Match a positive decimal index exactly; don't coerce or silently round.
    if !RegExMatch(index, "^[1-9][0-9]*$")
        throw ValueError("Enter a positive whole number (1, 2, 3, ...).")
    if (Trim(text) = "")
        throw ValueError("Select some text first.")

    ; Old marker grammar cannot express nested pairs. Don't mix it into a
    ; new parent; select the plain text or convert the old marker first.
    if RegExMatch(text, "INSTARTc\d+::|::INEND|\(\(c\d+::|\|\(c\d+::")
        throw ValueError("The selection includes an old cloze marker. Use numbered markers for nesting.")

    ; Scan only recognizable marker tokens in the selection. This catches
    ; a selection crossing a marker boundary without reading the whole editor.
    ; Selecting plain text inside an existing numbered cloze is allowed.
    stack := []
    pos := 1
    while (found := RegExMatch(text, "INSTART-c(\d+)(::)?|(::)?c(\d+)-INEND", &marker, pos)) {
        if (marker[1] != "") {
            if (marker[2] != "::")
                throw ValueError("Select complete cloze markers, not part of a marker.")
            stack.Push(marker[1])
        } else {
            if (marker[3] != "::" || !stack.Length || !(stack[-1] == marker[4]))
                throw ValueError("The selection has unmatched cloze markers.")
            stack.Pop()
        }
        pos := found + StrLen(marker[0])
    }
    if stack.Length
        throw ValueError("The selection has unmatched cloze markers.")

    return "INSTART-c" index "::" text "::c" index "-INEND"
}

; Capture only the current selection. The clipboard (including rich formats)
; is restored before showing the dialog or sending replacement text.
GetSelectedText() {
    ClipSaved := ClipboardAll()
    try {
        A_Clipboard := ""
        SendLevel(1)
        Send "^c"
        SendLevel(0)
        if !ClipWait(1)
            return ""

        return A_Clipboard
    } finally {
        SendLevel(0)
        A_Clipboard := ClipSaved
    }
}

ClozeAuthorSelection() {
    target := WinExist("A")
    text := GetSelectedText()
    if !target || Trim(text) = ""
        return

    choice := AHKThemeInputBox("Cloze number (1, 2, 3, ...):", "Cloze", "1", 300)
    if (choice.Result != "OK")
        return
    try {
        wrapped := ClozeWrapNumbered(text, choice.Value)
    } catch ValueError as err {
        MsgBox err.Message, "Cloze", "Icon!"
        return
    }

    ; The prompt temporarily takes focus. Don't paste into another window
    ; or replace a selection which changed while the prompt was open.
    if !WinWaitActive("ahk_id " target,, 1)
        return
    if !(GetSelectedText() == text) || !WinActive("ahk_id " target) {
        MsgBox "The selection changed; nothing was replaced.", "Cloze", "Icon!"
        return
    }
    SendText wrapped
}
