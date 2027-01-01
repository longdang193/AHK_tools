#Requires AutoHotkey v2.0
#Include lib\Appearance.ahk
#SingleInstance Force
SendMode "Input"
A_BatchLines := -1
FileEncoding "UTF-8"

basePath := "C:\Users\HOANG PHI LONG DANG\repos\AHK\Skills"
promptRegistryPath := "C:\Users\HOANG PHI LONG DANG\OneDrive\OBSIDIAN 24 09 01\24 09 01 obsidian-go-obsidian_v.0.3.1\PromptRegistry.md"

promptRegistryEntries := []
promptPickerFilteredEntries := []
promptPickerVisible := false
promptPickerIndex := 1
promptPickerTargetHwnd := 0

PromptPickerGui := 0
PromptSearchCtrl := 0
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
    global promptRegistryPath, promptRegistryEntries, promptPickerFilteredEntries
    global promptPickerVisible, promptPickerIndex, promptPickerTargetHwnd
    global PromptPickerGui, PromptSearchCtrl, PromptListCtrl, PromptPreviewCtrl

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

    promptPickerFilteredEntries := []
    promptPickerIndex := 1
    promptPickerVisible := true

    PromptPickerGui := Gui("+AlwaysOnTop +ToolWindow", "Prompt Picker")
    PromptPickerGui.MarginX := 12
    PromptPickerGui.MarginY := 12
    PromptPickerGui.SetFont("s10", "Segoe UI")

    PromptPickerGui.AddText(
        "w640",
        "Type to filter prompts. Use arrow keys or click, then press Enter or double-click to paste."
    )

    PromptPickerGui.AddText("xm y+10", "Search")
    PromptSearchCtrl := PromptPickerGui.AddEdit("w640")

    PromptListCtrl := AHKThemeListBox(PromptPickerGui,"xm w640 r8 AltSubmit", [])
    PromptPreviewCtrl := PromptPickerGui.AddEdit("xm w640 r6 ReadOnly -Wrap")

    pasteBtn := PromptPickerGui.AddButton("xm w90 Default", "Paste")
    cancelBtn := PromptPickerGui.AddButton("x+8 w90", "Cancel")

    PromptSearchCtrl.OnEvent("Change", (*) => FilterPromptList())
    PromptListCtrl.OnEvent("Change", (*) => OnPromptListChange())
    PromptListCtrl.OnEvent("DoubleClick", (*) => PasteSelectedPrompt())
    pasteBtn.OnEvent("Click", (*) => PasteSelectedPrompt())
    cancelBtn.OnEvent("Click", (*) => ClosePromptPicker())
    PromptPickerGui.OnEvent("Close", (*) => ClosePromptPicker())
    PromptPickerGui.OnEvent("Escape", (*) => ClosePromptPicker())

    FilterPromptList()
    AHKThemeApply(PromptPickerGui,[pasteBtn])
    PromptPickerGui.Show()

    ; Start in the prompt list so Up/Down immediately changes selection.
    ; Search remains available through Ctrl+F or Tab.
    PromptListCtrl.Focus()
}

FilterPromptList(*) {
    global promptRegistryEntries, promptPickerFilteredEntries, promptPickerIndex
    global PromptSearchCtrl, PromptListCtrl, PromptPreviewCtrl

    query := IsObject(PromptSearchCtrl)
        ? StrLower(Trim(PromptSearchCtrl.Value))
        : ""

    filtered := []
    items := []

    for _, entry in promptRegistryEntries {
        if PromptEntryMatchesSearch(entry, query) {
            filtered.Push(entry)
            items.Push(entry.label)
        }
    }

    promptPickerFilteredEntries := filtered
    PromptListCtrl.Delete()

    if (items.Length = 0) {
        promptPickerIndex := 0
        PromptListCtrl.Add(["(No matching prompts)"])
        PromptListCtrl.Value := 1
        PromptPreviewCtrl.Value := "No prompt matches the current search."
        return
    }

    PromptListCtrl.Add(items)
    promptPickerIndex := 1
    PromptListCtrl.Value := 1
    UpdatePromptPreview()
}

PromptEntryMatchesSearch(entry, query) {
    if (query = "")
        return true

    ; Match against the registry fence/header, generated label, and full body.
    haystack := StrLower(entry.id "`n" entry.label "`n" entry.body)

    ; Multiple search words use AND logic, regardless of their order.
    normalizedQuery := RegExReplace(query, "\s+", " ")
    for _, term in StrSplit(normalizedQuery, " ") {
        if (term != "" && !InStr(haystack, term))
            return false
    }

    return true
}

OnPromptListChange() {
    global promptPickerFilteredEntries, promptPickerIndex, PromptListCtrl

    if (promptPickerFilteredEntries.Length = 0) {
        promptPickerIndex := 0
        return
    }

    idx := PromptListCtrl.Value
    if (idx = "" || idx < 1)
        idx := 1

    promptPickerIndex := idx
    UpdatePromptPreview()
}

PasteSelectedPrompt() {
    global promptPickerFilteredEntries, promptPickerIndex, promptPickerTargetHwnd

    if (promptPickerFilteredEntries.Length = 0) {
        SoundBeep(750, 150)
        return
    }

    if (promptPickerIndex < 1)
        promptPickerIndex := 1
    if (promptPickerIndex > promptPickerFilteredEntries.Length)
        promptPickerIndex := promptPickerFilteredEntries.Length

    selectedPrompt := promptPickerFilteredEntries[promptPickerIndex].body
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
    global promptPickerVisible, promptPickerFilteredEntries, promptPickerTargetHwnd
    global PromptPickerGui, PromptSearchCtrl, PromptListCtrl, PromptPreviewCtrl

    if IsObject(PromptPickerGui)
        PromptPickerGui.Destroy()

    PromptPickerGui := 0
    PromptSearchCtrl := 0
    PromptListCtrl := 0
    PromptPreviewCtrl := 0
    promptPickerFilteredEntries := []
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
    global promptPickerFilteredEntries, promptPickerIndex
    global PromptListCtrl, PromptPreviewCtrl

    if (promptPickerFilteredEntries.Length = 0) {
        PromptPreviewCtrl.Value := "No prompt matches the current search."
        return
    }

    if (promptPickerIndex < 1)
        promptPickerIndex := 1
    if (promptPickerIndex > promptPickerFilteredEntries.Length)
        promptPickerIndex := promptPickerFilteredEntries.Length

    previewText := promptPickerFilteredEntries[promptPickerIndex].body
    PromptListCtrl.Value := promptPickerIndex
    PromptPreviewCtrl.Value := previewText
}

CyclePromptSelection() {
    global promptPickerFilteredEntries, promptPickerIndex

    if (promptPickerFilteredEntries.Length = 0)
        return

    promptPickerIndex += 1
    if (promptPickerIndex > promptPickerFilteredEntries.Length)
        promptPickerIndex := 1

    UpdatePromptPreview()
}

#HotIf WinActive("Prompt Picker ahk_class AutoHotkeyGUI")
^f::{
    global PromptSearchCtrl
    if IsObject(PromptSearchCtrl)
        PromptSearchCtrl.Focus()
}
#HotIf
