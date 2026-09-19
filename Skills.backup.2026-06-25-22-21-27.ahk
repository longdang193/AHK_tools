#Requires AutoHotkey v2.0
#SingleInstance Force
SendMode "Input"
A_BatchLines := -1
FileEncoding "UTF-8"

basePath := "C:\Users\HOANG PHI LONG DANG\repos\AHK\Skills"
promptRegistryPath := "C:\Users\HOANG PHI LONG DANG\OneDrive\OBSIDIAN 24 09 01\24 09 01 obsidian-go-obsidian_v.0.3.1\PromptRegistry.md"

promptRegistryEntries := []
promptPickerVisible := false
promptPickerIndex := 1
promptPickerTargetHwnd := 0

PromptPickerGui := 0
PromptListCtrl := 0
PromptPreviewCtrl := 0

; --- Hotkeys ---
#+F1:: PasteFromFile("Skill_F1.txt")   ; Shift + Win + F1
#+F2:: PasteFromFile("Skill_F2.txt")   ; Shift + Win + F2
#+F3:: PasteFromFile("Skill_F3.txt")   ; Shift + Win + F3
#+F4:: PasteFromFile("Skill_F4.txt")   ; Shift + Win + F4
#+F5:: PasteFromFile("Skill_F5.txt")   ; Shift + Win + F5
#+F6:: PasteFromFile("Skill_F6.txt")   ; Shift + Win + F6
#+F7:: PasteFromFile("Skill_F7.txt")   ; Shift + Win + F7
#+F8:: PasteFromFile("Skill_F8.txt")   ; Shift + Win + F8
#+F9:: PasteFromFile("Skill_F9.txt")   ; Shift + Win + F9
#+p:: ShowPromptPicker()

PasteFromFile(fileName) {
    global basePath
    fullPath := basePath "\" fileName

    if !FileExist(fullPath) {
        SoundBeep(750, 150)
        TrayTip("File not found:`n" fullPath, "AHK")
        return
    }

    try {
        content := FileRead(fullPath)
    } catch {
        SoundBeep(750, 150)
        TrayTip("Couldn't read:`n" fullPath, "AHK")
        return
    }

    PasteText(content)
}

PasteText(content) {
    clipSaved := ClipboardAll()

    try {
        A_Clipboard := ""
        A_Clipboard := content

        if !WaitForClipboardContent(content, 1200) {
            SendText(content)
            return
        }

        ; Give the destination window time to become ready, then keep the
        ; selected prompt on the clipboard until it has processed Ctrl+V.
        Sleep 75
        Send "^v"
        Sleep 800
    } finally {
        A_Clipboard := clipSaved
    }
}

WaitForClipboardContent(expected, timeoutMs := 1000) {
    start := A_TickCount
    while (A_TickCount - start < timeoutMs) {
        if (A_Clipboard = expected)
            return true
        Sleep 20
    }
    return false
}

ShowPromptPicker() {
    global promptRegistryPath, promptRegistryEntries, promptPickerVisible, promptPickerIndex
    global PromptPickerGui, PromptListCtrl, PromptPreviewCtrl
    global promptPickerTargetHwnd

    if (promptPickerVisible) {
        CyclePromptSelection()
        return
    }

    ; Remember the window that should receive the selected prompt before
    ; the picker GUI takes focus.
    promptPickerTargetHwnd := WinExist("A")

    if !FileExist(promptRegistryPath) {
        SoundBeep(750, 150)
        TrayTip("Prompt registry not found:`n" promptRegistryPath, "AHK")
        return
    }

    try {
        promptRegistryContent := FileRead(promptRegistryPath)
    } catch {
        SoundBeep(750, 150)
        TrayTip("Couldn't read:`n" promptRegistryPath, "AHK")
        return
    }

    promptRegistryEntries := ParsePromptRegistry(promptRegistryContent)
    if (promptRegistryEntries.Length = 0) {
        SoundBeep(750, 150)
        TrayTip("No prompts found in registry.", "AHK")
        return
    }

    promptPickerIndex := 1
    promptPickerVisible := true

    items := []
    for _, entry in promptRegistryEntries
        items.Push(entry.label)

    PromptPickerGui := Gui("+AlwaysOnTop +ToolWindow", "Prompt Picker")
    PromptPickerGui.MarginX := 12
    PromptPickerGui.MarginY := 12
    PromptPickerGui.SetFont("s10", "Segoe UI")
    PromptPickerGui.AddText("w640", "Press `Shift + Win + P` to open. Press it again to move to next prompt. Use arrow keys or click, then press `Enter` or double-click to paste.")

    PromptListCtrl := PromptPickerGui.AddListBox("w640 r8 AltSubmit", items)
    PromptPreviewCtrl := PromptPickerGui.AddEdit("w640 r6 ReadOnly -Wrap")

    pasteBtn := PromptPickerGui.AddButton("xm w90 Default", "Paste")
    cancelBtn := PromptPickerGui.AddButton("x+8 w90", "Cancel")

    PromptListCtrl.OnEvent("Change", (*) => OnPromptListChange())
    PromptListCtrl.OnEvent("DoubleClick", (*) => PasteSelectedPrompt())
    pasteBtn.OnEvent("Click", (*) => PasteSelectedPrompt())
    cancelBtn.OnEvent("Click", (*) => ClosePromptPicker())
    PromptPickerGui.OnEvent("Close", (*) => ClosePromptPicker())
    PromptPickerGui.OnEvent("Escape", (*) => ClosePromptPicker())

    PromptListCtrl.Value := 1
    UpdatePromptPreview()
    PromptPickerGui.Show()
    PromptListCtrl.Focus()
}

OnPromptListChange() {
    global promptPickerIndex, PromptListCtrl
    idx := PromptListCtrl.Value
    if (idx = "")
        idx := 1
    promptPickerIndex := idx
    UpdatePromptPreview()
}

PasteSelectedPrompt() {
    global promptRegistryEntries, promptPickerIndex, promptPickerTargetHwnd

    if (promptRegistryEntries.Length = 0)
        return

    if (promptPickerIndex < 1)
        promptPickerIndex := 1
    if (promptPickerIndex > promptRegistryEntries.Length)
        promptPickerIndex := promptRegistryEntries.Length

    selectedPrompt := promptRegistryEntries[promptPickerIndex].body
    targetHwnd := promptPickerTargetHwnd

    ClosePromptPicker()

    ; Explicitly return focus to the window from which the picker was opened.
    if (targetHwnd && WinExist("ahk_id " targetHwnd)) {
        WinActivate("ahk_id " targetHwnd)

        if !WinWaitActive("ahk_id " targetHwnd, , 1) {
            SoundBeep(750, 150)
            TrayTip("Could not reactivate the target window.", "AHK")
            return
        }
    }

    PasteText(selectedPrompt)
}

ClosePromptPicker() {
    global promptPickerVisible, PromptPickerGui, promptPickerTargetHwnd

    if IsObject(PromptPickerGui)
        PromptPickerGui.Destroy()

    PromptPickerGui := 0
    promptPickerVisible := false
    promptPickerTargetHwnd := 0
}

ParsePromptRegistry(content) {
    entries := []
    lines := StrSplit(content, "`n", "`r")
    inBlock := false
    fence := ""
    header := ""
    bodyLines := []

    for _, rawLine in lines {
        line := RTrim(rawLine, " `t")

        if (!inBlock) {
            if RegExMatch(line, "^(" Chr(96) "{3,})([^" Chr(96) "]*)$", &fenceMatch) {
                fence := fenceMatch[1]
                header := Trim(fenceMatch[2])
                inBlock := true
                bodyLines := []
            }
            continue
        }

        if (line = fence) {
            body := Trim(JoinLines(bodyLines))
            if (body != "") {
                entry := { id: header, body: body, label: MakePromptLabel(body) }
                entries.Push(entry)
            }
            inBlock := false
            fence := ""
            header := ""
            bodyLines := []
            continue
        }

        bodyLines.Push(rawLine)
    }

    return entries
}

JoinLines(lines) {
    text := ""
    for _, line in lines
        text .= (text = "" ? "" : "`n") line
    return text
}

MakePromptLabel(body) {
    for _, rawLine in StrSplit(body, "`n", "`r") {
        line := Trim(rawLine)
        if (line = "")
            continue
        if RegExMatch(line, "^#+\s*")
            continue
        line := RegExReplace(line, "\s+", " ")
        if (StrLen(line) > 140)
            return SubStr(line, 1, 137) "..."
        return line
    }
    return "(empty prompt)"
}

UpdatePromptPreview() {
    global promptRegistryEntries, promptPickerIndex, PromptListCtrl, PromptPreviewCtrl

    if (promptRegistryEntries.Length = 0)
        return

    if (promptPickerIndex < 1)
        promptPickerIndex := 1
    if (promptPickerIndex > promptRegistryEntries.Length)
        promptPickerIndex := promptRegistryEntries.Length

    previewText := promptRegistryEntries[promptPickerIndex].body
    PromptListCtrl.Value := promptPickerIndex
    PromptPreviewCtrl.Value := previewText
}

CyclePromptSelection() {
    global promptRegistryEntries, promptPickerIndex

    if (promptRegistryEntries.Length = 0)
        return

    promptPickerIndex += 1
    if (promptPickerIndex > promptRegistryEntries.Length)
        promptPickerIndex := 1
    UpdatePromptPreview()
}
