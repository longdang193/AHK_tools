; Standalone prompt picker for AutoHotkey v2.
; ## Markdown headings define tabs. Ctrl+D saves the selected startup tab.
#Requires AutoHotkey v2.0
#Include lib\Appearance.ahk
#SingleInstance Force
#Warn All, StdOut
SendMode "Input"
FileEncoding "UTF-8"

promptRegistryPath := "C:\Users\HOANG PHI LONG DANG\OneDrive\OBSIDIAN 24 09 01\24 09 01 obsidian-go-obsidian_v.0.3.1\PromptRegistry.md"
settingsPath := A_ScriptDir "\PromptRegistry.ini"

; Tune only if the destination application needs longer to process Ctrl+V.
clipboardRestoreDelayMs := 300
searchDebounceMs := 90

registryStamp := ""
registryEntries := []
registryTabs := []

pickerGui := 0
pickerTabs := 0
pickerSearch := 0
pickerList := 0
pickerPreview := 0
pickerStatus := 0
pickerPages := []
pickerTabIndex := 0
pickerTargetHwnd := 0
pickerVisible := false
pickerUpdating := false

; Read the preference once at startup; changes are also kept in memory.
try startupTab := IniRead(settingsPath, "PromptPicker", "DefaultTab", "All")
catch
    startupTab := "All"
if (Trim(startupTab) = "")
    startupTab := "All"

#+p::ShowPromptPicker()  ; Win+Shift+P: open picker / cycle selection

ShowPromptPicker() {
    global pickerVisible, pickerTargetHwnd, pickerGui, pickerTabs
    global pickerSearch, pickerList, pickerPreview, pickerStatus
    global pickerPages, pickerTabIndex, startupTab, registryTabs

    if pickerVisible {
        CyclePromptSelection()
        return
    }

    pickerTargetHwnd := WinExist("A")
    if !LoadPromptRegistry()
        return

    labels := []
    pickerPages := []
    for _, definition in registryTabs {
        labels.Push(definition.label)
        pickerPages.Push({
            key: definition.key,
            name: definition.name,
            source: definition.entries,
            query: "",
            filtered: [],
            labels: [],
            index: 1,
            ready: false
        })
    }

    pickerGui := Gui("+AlwaysOnTop +ToolWindow", "Prompt Picker")
    pickerGui.MarginX := 12
    pickerGui.MarginY := 12
    pickerGui.SetFont("s10", "Segoe UI")
    pickerGui.AddText("x12 y12 w780", "Choose a category, search, then press Enter or double-click to paste.")

    ; The tab strip only chooses a category. The search, list, and preview are
    ; SHARED controls below it, not duplicated for every Markdown heading.
    pickerTabs := pickerGui.AddTab3("x12 y48 w780 h36 -Wrap", labels)
    pickerTabs.UseTab()
    pickerGui.AddText("x12 y94 w780", "Search")
    pickerSearch := pickerGui.AddEdit("x12 y118 w780")
    pickerList := AHKThemeListBox(pickerGui,"x12 y152 w780 r8 AltSubmit", [])
    pickerPreview := pickerGui.AddEdit("x12 y346 w780 r6 ReadOnly -Wrap")

    pasteBtn := pickerGui.AddButton("x12 y505 w90 Default", "Paste")
    cancelBtn := pickerGui.AddButton("x110 y505 w90", "Cancel")
    defaultBtn := pickerGui.AddButton("x220 y505 w185", "Set tab as default")
    pickerStatus := pickerGui.AddText("x420 y511 w367", "")

    pickerSearch.OnEvent("Change", OnPromptSearchChange)
    pickerList.OnEvent("Change", OnPromptListChange)
    pickerList.OnEvent("DoubleClick", PasteSelectedPrompt)
    pickerTabs.OnEvent("Change", OnPromptTabChange)
    pasteBtn.OnEvent("Click", PasteSelectedPrompt)
    cancelBtn.OnEvent("Click", ClosePromptPicker)
    defaultBtn.OnEvent("Click", SetActiveTabAsDefault)
    pickerGui.OnEvent("Close", ClosePromptPicker)
    pickerGui.OnEvent("Escape", ClosePromptPicker)

    ; Accept both new stable keys and names saved by earlier versions.
    startIndex := 1
    for index, page in pickerPages {
        if (StrLower(page.key) = StrLower(Trim(startupTab))
            || StrLower(page.name) = StrLower(Trim(startupTab))) {
            startIndex := index
            break
        }
    }
    pickerTabIndex := startIndex
    pickerTabs.Value := startIndex
    pickerVisible := true
    ShowActivePromptPage()
    pickerStatus.Text := "Opens on: " pickerPages[startIndex].name
    AHKThemeApply(pickerGui,[pasteBtn])
    pickerGui.Show("w804 h548")
    pickerList.Focus()
}

LoadPromptRegistry() {
    global promptRegistryPath, registryStamp, registryEntries, registryTabs

    if !FileExist(promptRegistryPath) {
        PickerError("Prompt registry not found:`n" promptRegistryPath)
        return false
    }
    try stamp := FileGetTime(promptRegistryPath, "M") ":" FileGetSize(promptRegistryPath)
    catch {
        PickerError("Could not stat:`n" promptRegistryPath)
        return false
    }

    ; Opening the picker does not re-read or re-parse an unchanged file.
    if (stamp = registryStamp && registryEntries.Length > 0)
        return true

    try content := FileRead(promptRegistryPath, "UTF-8")
    catch {
        PickerError("Could not read:`n" promptRegistryPath)
        return false
    }
    entries := ParsePromptRegistry(content)
    if (entries.Length = 0) {
        PickerError("No prompts found in registry.")
        return false
    }

    groups := Map()
    groups["unheaded"] := []
    headings := []
    for _, entry in entries {
        if !groups.Has(entry.key) {
            groups[entry.key] := []
            headings.Push({key: entry.key, name: entry.category})
        }
        groups[entry.key].Push(entry)
    }

    tabs := [{key: "all", name: "All", label: "All (" entries.Length ")", entries: entries}]
    if groups["unheaded"].Length > 0 {
        tabs.Push({key: "unheaded", name: "Uncategorized",
            label: "Uncategorized (" groups["unheaded"].Length ")",
            entries: groups["unheaded"]})
    }
    for _, heading in headings {
        ; Distinguish literal ## All / ## Uncategorized from built-in tabs.
        displayName := heading.name
        if (StrLower(displayName) = "all" || StrLower(displayName) = "uncategorized")
            displayName .= " [section]"
        tabs.Push({key: heading.key, name: heading.name,
            label: displayName " (" groups[heading.key].Length ")",
            entries: groups[heading.key]})
    }

    registryEntries := entries
    registryTabs := tabs
    registryStamp := stamp
    return true
}

ActivePromptPage() {
    global pickerTabIndex, pickerPages
    if (pickerTabIndex < 1 || pickerTabIndex > pickerPages.Length)
        return 0
    return pickerPages[pickerTabIndex]
}

OnPromptTabChange(*) {
    global pickerTabs, pickerTabIndex, pickerSearch, pickerList, pickerUpdating
    global searchDebounceMs
    SetTimer(ApplyPromptFilter, 0)
    previous := ActivePromptPage()
    if IsObject(previous) {
        previous.query := pickerSearch.Value
        previous.index := pickerList.Value
    }
    pickerTabIndex := pickerTabs.Value
    ShowActivePromptPage()
    pickerList.Focus()
}

ShowActivePromptPage() {
    global pickerSearch, pickerUpdating
    page := ActivePromptPage()
    if !IsObject(page)
        return
    pickerUpdating := true
    pickerSearch.Value := page.query
    pickerUpdating := false
    if !page.ready
        BuildFilteredPrompts(page)
    RenderPromptList(page)
}

OnPromptSearchChange(*) {
    global pickerUpdating, pickerSearch, searchDebounceMs
    if pickerUpdating
        return
    page := ActivePromptPage()
    if !IsObject(page)
        return
    page.query := pickerSearch.Value
    page.ready := false
    SetTimer(ApplyPromptFilter, -searchDebounceMs)
}

ApplyPromptFilter() {
    page := ActivePromptPage()
    if !IsObject(page)
        return
    if !page.ready {
        BuildFilteredPrompts(page)
        RenderPromptList(page)
    }
}

BuildFilteredPrompts(page) {
    tokens := []
    query := Trim(StrLower(page.query))
    if (query != "") {
        for _, term in StrSplit(RegExReplace(query, "\s+", " "), " ") {
            if (term != "")
                tokens.Push(term)
        }
    }
    filtered := []
    labels := []
    for _, entry in page.source {
        matches := true
        for _, term in tokens {
            if !InStr(entry.searchText, term) {
                matches := false
                break
            }
        }
        if matches {
            filtered.Push(entry)
            labels.Push(entry.label)
        }
    }
    page.filtered := filtered
    page.labels := labels
    page.index := filtered.Length > 0 ? 1 : 0
    page.ready := true
}

RenderPromptList(page) {
    global pickerList, pickerPreview
    pickerList.Opt("-Redraw")
    try {
        pickerList.Delete()
        if (page.filtered.Length = 0) {
            pickerList.Add(["(No matching prompts)"])
            pickerList.Value := 1
            pickerPreview.Value := (Trim(page.query) = "")
                ? "No prompts in this tab."
                : "No prompt matches the current search."
        } else {
            pickerList.Add(page.labels)
            if (page.index < 1 || page.index > page.filtered.Length)
                page.index := 1
            pickerList.Value := page.index
            pickerPreview.Value := page.filtered[page.index].body
        }
    } finally {
        pickerList.Opt("+Redraw")
    }
}

OnPromptListChange(*) {
    global pickerList, pickerPreview
    page := ActivePromptPage()
    if (!IsObject(page) || page.filtered.Length = 0)
        return
    index := pickerList.Value
    if (index < 1 || index > page.filtered.Length)
        return
    page.index := index
    pickerPreview.Value := page.filtered[index].body
}

CyclePromptSelection() {
    global pickerList, pickerPreview
    EnsureCurrentFilter()
    page := ActivePromptPage()
    if (!IsObject(page) || page.filtered.Length = 0)
        return
    page.index := Mod(page.index, page.filtered.Length) + 1
    pickerList.Value := page.index
    pickerPreview.Value := page.filtered[page.index].body
}

EnsureCurrentFilter() {
    SetTimer(ApplyPromptFilter, 0)
    ApplyPromptFilter()
}

PasteSelectedPrompt(*) {
    global pickerTargetHwnd, pickerList
    EnsureCurrentFilter()
    page := ActivePromptPage()
    if (!IsObject(page) || page.filtered.Length = 0) {
        SoundBeep(750, 100)
        return
    }
    index := pickerList.Value
    if (index < 1 || index > page.filtered.Length)
        index := page.index
    if (index < 1 || index > page.filtered.Length)
        index := 1
    selectedText := page.filtered[index].body
    target := pickerTargetHwnd
    ClosePromptPicker()

    ; Never paste into a different window if the original target is gone.
    if (!target || !WinExist("ahk_id " target)) {
        PickerError("The original target window is no longer available.")
        return
    }
    WinActivate("ahk_id " target)
    if !WinWaitActive("ahk_id " target, , 0.7) {
        PickerError("Could not reactivate the original window.")
        return
    }
    PasteText(selectedText)
}

SetActiveTabAsDefault(*) {
    global settingsPath, startupTab, pickerStatus
    page := ActivePromptPage()
    if !IsObject(page)
        return
    try IniWrite(page.key, settingsPath, "PromptPicker", "DefaultTab")
    catch {
        PickerError("Could not save default tab:`n" settingsPath)
        return
    }
    startupTab := page.key
    pickerStatus.Text := "Opens on: " page.name
}

ClosePromptPicker(*) {
    global pickerGui, pickerTabs, pickerSearch, pickerList, pickerPreview
    global pickerStatus, pickerPages, pickerTabIndex, pickerTargetHwnd
    global pickerVisible, pickerUpdating
    SetTimer(ApplyPromptFilter, 0)
    pickerVisible := false
    if IsObject(pickerGui)
        pickerGui.Destroy()
    pickerGui := 0
    pickerTabs := 0
    pickerSearch := 0
    pickerList := 0
    pickerPreview := 0
    pickerStatus := 0
    pickerPages := []
    pickerTabIndex := 0
    pickerTargetHwnd := 0
    pickerUpdating := false
}

ParsePromptRegistry(content) {
    entries := []
    inBlock := false
    fence := ""
    header := ""
    category := ""
    bodyLines := []

    for _, rawLine in StrSplit(content, "`n", "`r") {
        line := RTrim(rawLine, " `t")
        if !inBlock {
            if RegExMatch(line, "^ {0,3}##[ `t]+(.+?)\s*$", &heading) {
                category := Trim(RegExReplace(heading[1], "[ `t]+#+[ `t]*$"))
                continue
            }
            if RegExMatch(line, "^ {0,3}#[ `t]+") {
                category := ""
                continue
            }
            if RegExMatch(line, "^(" Chr(96) "{3,})([^" Chr(96) "]*)$", &opening) {
                fence := opening[1]
                header := Trim(opening[2])
                bodyLines := []
                inBlock := true
            }
            continue
        }
        if (line = fence) {
            body := Trim(JoinPromptLines(bodyLines))
            if (body != "") {
                label := MakePromptLabel(body)
                key := category = "" ? "unheaded" : "section:" StrLower(category)
                entries.Push({
                    id: header, category: category, key: key,
                    body: body, label: label,
                    searchText: StrLower(category "`n" header "`n" label "`n" body)
                })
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

JoinPromptLines(lines) {
    result := ""
    for index, line in lines
        result .= (index = 1 ? "" : "`n") line
    return result
}

MakePromptLabel(body) {
    for _, rawLine in StrSplit(body, "`n", "`r") {
        line := Trim(rawLine)
        if (line = "" || RegExMatch(line, "^#+\s*"))
            continue
        line := RegExReplace(line, "\s+", " ")
        return StrLen(line) > 140 ? SubStr(line, 1, 137) "..." : line
    }
    return "(empty prompt)"
}

PasteText(content) {
    global clipboardRestoreDelayMs
    originalClipboard := ClipboardAll()
    try {
        A_Clipboard := content
        if !ClipWait(0.5) {
            SendText(content)
            return
        }
        Send "^v"
        Sleep clipboardRestoreDelayMs
    } finally {
        A_Clipboard := originalClipboard
    }
}

PickerError(message) {
    SoundBeep(750, 100)
    TrayTip(message, "Prompt Picker")
}

#HotIf WinActive("Prompt Picker ahk_class AutoHotkeyGUI")
^f::{
    global pickerSearch
    if IsObject(pickerSearch)
        pickerSearch.Focus()
}
^d::SetActiveTabAsDefault()  ; Save selected tab (persisted in PromptRegistry.ini)
#HotIf
