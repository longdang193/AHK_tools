#Requires AutoHotkey v2.0
#SingleInstance Force
SendMode "Input"
SetWorkingDir A_ScriptDir

QuickNotesFilePath := "C:\Users\HOANG PHI LONG DANG\OneDrive\OBSIDIAN 24 09 01\24 09 01 obsidian-go-obsidian_v.0.3.1\QuickNotes.md"
OldSelectedTextFilePath := "C:\Users\HOANG PHI LONG DANG\OneDrive\OBSIDIAN 24 09 01\24 09 01 obsidian-go-obsidian_v.0.3.1\German_New_Words\Inputs\Word List (DE).md"

QuickNotesVaultRoot := "C:\Users\HOANG PHI LONG DANG\OneDrive\OBSIDIAN 24 09 01\24 09 01 obsidian-go-obsidian_v.0.3.1"
QuickNotesImagesDir := QuickNotesVaultRoot "\src\Images"

QuickNoteGui := 0
QuickNoteMode := "quick"
QuickNoteNoteCtrl := 0
QuickNoteTagsCtrl := 0
PendingImages := Map()

; Shift + Win + D => Google Search
#+d::{
    A_Clipboard := ""
    Send "^c"
    if ClipWait(1) && (A_Clipboard != "") {
        searchQuery := "https://www.google.com/search?q=" A_Clipboard
        Run searchQuery
    }
}

; Shift + Win + A => Google Search with "aussprache"
#+a::{
    A_Clipboard := ""
    Send "^c"
    if ClipWait(1) && (A_Clipboard != "") {
        searchQuery := "https://www.google.com/search?q=aussprache+" A_Clipboard
        Run searchQuery
    }
}

; Shift + Win + O => Open quick note dialog with selected text prefilled
#+o::{
    selectedText := GetSelectedText()
    OpenQuickNoteDialog("selected", selectedText)
}

; Shift + Win + Q => Open quick note dialog
#+q::{
    selectedText := GetSelectedText()
    OpenQuickNoteDialog("quick", selectedText)
}

; Shift + Win + E => Insert YYYY-MM-DD-HH-mm-ss timestamp
#+e::{
    ts := FormatTime(, "yyyy-MM-dd-HH-mm-ss")
    SendText ts
}

^!o::{  ; Ctrl+Alt+O
    ib := InputBox("Enter your search term:", "Obsidian Search")
    if (ib.Result != "OK")
        return

    userSearch := StrReplace(ib.Value, "`r", "")
    userSearch := StrReplace(userSearch, "`n", "")

    encoded := StrReplace(userSearch, " ", "%20")
    encoded := StrReplace(encoded, "&", "%26")

    Run "obsidian://search?query=" encoded
}

UriEncode(str) {
    static unreserved := "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz-_.~"

    byteCount := StrPut(str, "UTF-8") - 1
    buf := Buffer(byteCount)
    StrPut(str, buf, "UTF-8")

    out := ""
    Loop byteCount {
        b := NumGet(buf, A_Index - 1, "UChar")
        ch := Chr(b)
        if InStr(unreserved, ch)
            out .= ch
        else
            out .= "%" Format("{:02X}", b)
    }
    return out
}

OpenQuickNoteDialog(mode, defaultNote := "") {
    global QuickNoteGui, QuickNoteMode, QuickNoteNoteCtrl, QuickNoteTagsCtrl

    QuickNoteMode := mode

    if !IsObject(QuickNoteGui) {
        QuickNoteGui := Gui("+AlwaysOnTop +OwnDialogs +MinSize420x220", "Quick Note")
        QuickNoteGui.MarginX := 12
        QuickNoteGui.MarginY := 12
        QuickNoteGui.SetFont("s10", "Segoe UI")

        QuickNoteGui.AddText(, "Note")
        QuickNoteNoteCtrl := QuickNoteGui.AddEdit("w420 h110")
        QuickNoteGui.AddText("y+10", "Tags")
        QuickNoteTagsCtrl := QuickNoteGui.AddEdit("w420")

        saveBtn := QuickNoteGui.AddButton("w90 y+14 Default", "Save")
        cancelBtn := QuickNoteGui.AddButton("x+10 w90", "Cancel")
        saveBtn.OnEvent("Click", (*) => SaveQuickNote())
        cancelBtn.OnEvent("Click", (*) => HideQuickNoteGui())
        QuickNoteGui.OnEvent("Close", (*) => HideQuickNoteGui())
        QuickNoteGui.OnEvent("Escape", (*) => HideQuickNoteGui())
    }

    QuickNoteNoteCtrl.Value := defaultNote
    QuickNoteTagsCtrl.Value := ""
    QuickNoteGui.Show("AutoSize Center")
    QuickNoteNoteCtrl.Focus()
}

HideQuickNoteGui() {
    global QuickNoteGui
    if IsObject(QuickNoteGui)
        QuickNoteGui.Hide()
    ClearPendingImages()
}

SaveQuickNote() {
    global QuickNotesFilePath, OldSelectedTextFilePath, QuickNoteMode, QuickNoteGui, QuickNoteNoteCtrl, QuickNoteTagsCtrl

    note := Trim(QuickNoteNoteCtrl.Value)
    tags := NormalizeQuickNoteField(QuickNoteTagsCtrl.Value)

    if (note = "") {
        MsgBox "Please enter note before saving.", "Quick Note", 48
        QuickNoteNoteCtrl.Focus()
        return
    }

    note := FinalizePendingImages(note)

    if (QuickNoteMode = "selected") {
        entry := note
        if (tags != "")
            entry .= " (" tags ")"
        entry .= "`r`n`r`n"
        targetFilePath := OldSelectedTextFilePath
        successMessage := "Saved to Word List (DE).md"
    } else {
        ts := FormatTime(, "yyyy-MM-dd-HH-mm-ss")
        entry := ts ": " note "`r`n"
        entry .= "tags: " tags "`r`n"
        entry .= "***`r`n`r`n"
        targetFilePath := QuickNotesFilePath
        successMessage := "Saved to QuickNotes.md"
    }

    existing := ""
    if FileExist(targetFilePath) {
        try {
            existing := FileRead(targetFilePath, "UTF-8")
        } catch {
            MsgBox "Could not read target file for prepend.", "Quick Note", 16
            return
        }
    }

    newContent := InsertEntryAfterMetadata(existing, entry)
    if !WriteTextFileAtomic(targetFilePath, newContent, "UTF-8") {
        MsgBox "Could not write target file.", "Quick Note", 16
        return
    }

    QuickNoteGui.Hide()
    TrayTip successMessage, "Quick Note"
    ClearPendingImages()
}

WriteTextFileAtomic(path, content, encoding := "UTF-8") {
    dir := ""
    SplitPath path, , &dir
    if (dir = "")
        dir := A_WorkingDir

    tmp := dir "\.tmp_" A_TickCount "_" Random(1000, 9999) ".tmp"
    try {
        f := FileOpen(tmp, "w", encoding)
        if !IsObject(f)
            return false
        f.Write(content)
        f.Close()
        FileMove(tmp, path, 1)
        return true
    } catch {
        try {
            if FileExist(tmp)
                FileDelete(tmp)
        }
        return false
    }
}

InsertEntryAfterMetadata(existing, entry) {
    if (existing = "")
        return entry

    newline := "`r`n"
    if InStr(existing, "`r`n")
        newline := "`r`n"
    else if InStr(existing, "`n")
        newline := "`n"
    else if InStr(existing, "`r")
        newline := "`r"

    prefix := ""
    rest := existing

    ; preserve BOM if present
    if (SubStr(rest, 1, 1) = Chr(0xFEFF)) {
        prefix := SubStr(rest, 1, 1)
        rest := SubStr(rest, 2)
    }

    ; preserve leading whitespace/newlines (Obsidian sometimes adds blanks)
    if RegExMatch(rest, "s)\\A[ \\t\\r\\n]*", &lead) {
        prefix .= lead[0]
        rest := SubStr(rest, StrLen(lead[0]) + 1)
    }

    ; find YAML block anywhere near top, then insert after closing fence.
    ; also repairs earlier wrong inserts by moving any pre-YAML content below metadata.
    yamlStart := _FindYamlFenceLine(rest, 1)
    if (yamlStart = 0)
        return prefix entry rest

    scanPos := _NextLineStart(rest, yamlStart)
    while (scanPos > 0) {
        if _LineIsYamlFence(rest, scanPos) {
            afterFence := _NextLineStart(rest, scanPos)
            if (afterFence = 0)
                afterFence := StrLen(rest) + 1

            preYaml := SubStr(rest, 1, yamlStart - 1)
            yamlBlock := SubStr(rest, yamlStart, afterFence - yamlStart)
            tail := SubStr(rest, afterFence)

            head := prefix yamlBlock
            if (head != "" && SubStr(head, -StrLen(newline) + 1) != newline)
                head .= newline
            return head entry preYaml tail
        }
        scanPos := _NextLineStart(rest, scanPos)
    }

    return prefix entry rest
}

_NextLineStart(text, pos) {
    if RegExMatch(text, "`r`n|`n|`r", &m, pos) {
        return m.Pos + m.Len
    }
    return 0
}

_LineIsYamlFence(text, pos) {
    nlPos := 0
    if RegExMatch(text, "`r`n|`n|`r", &m, pos)
        nlPos := m.Pos
    else
        nlPos := StrLen(text) + 1

    line := SubStr(text, pos, nlPos - pos)
    line := Trim(line, " `t")
    return (line = "---")
}

_FindYamlFenceLine(text, pos) {
    scanPos := pos
    while (scanPos > 0) {
        if _LineIsYamlFence(text, scanPos)
            return scanPos
        scanPos := _NextLineStart(text, scanPos)
    }
    return 0
}

InsertClipboardImageIntoQuickNote() {
    global PendingImages, QuickNoteNoteCtrl

    if !IsObject(QuickNoteNoteCtrl)
        return

    tmpDir := A_Temp "\ahk_quicknote_images"
    try DirCreate(tmpDir)

    fileName := "clip_" FormatTime(, "yyyy-MM-dd-HH-mm-ss") ".png"
    tmpPath := tmpDir "\" fileName

    if !SaveClipboardImagePng(tmpPath) {
        SoundBeep(750, 150)
        MsgBox "No image in clipboard.", "Quick Note", 48
        return
    }

    id := MakePendingImageId()
    PendingImages[id] := { tmpPath: tmpPath, fileName: fileName }
    md := "{{img:" id "}}"
    InsertTextAtCaret(QuickNoteNoteCtrl, md)
}

MakePendingImageId() {
    return FormatTime(, "yyyyMMdd_HHmmss") "_" A_TickCount "_" Random(1000, 9999)
}

FinalizePendingImages(note) {
    global PendingImages, QuickNotesImagesDir

    if (PendingImages.Count = 0)
        return note

    try DirCreate(QuickNotesImagesDir)

    for id, info in PendingImages {
        placeholder := "{{img:" id "}}"
        if !InStr(note, placeholder)
            continue

        finalPath := QuickNotesImagesDir "\" info.fileName
        try {
            FileMove(info.tmpPath, finalPath, 1)
        } catch as e {
            MsgBox "Could not move image to vault:`n" finalPath "`n`n" e.Message, "Quick Note", 16
            continue
        }

        note := StrReplace(note, placeholder, "![[src/Images/" info.fileName "]]")
    }

    return note
}

ClearPendingImages() {
    global PendingImages
    try {
        for _, info in PendingImages {
            if FileExist(info.tmpPath)
                FileDelete(info.tmpPath)
        }
    }
    PendingImages := Map()
}

QuickNotePasteSmart() {
    if ClipboardHasImage()
        InsertClipboardImageIntoQuickNote()
    else
        Send "^v"
}

ClipboardHasImage() {
    ; CF_BITMAP=2, CF_DIB=8, CF_DIBV5=17, plus common registered PNG formats.
    static pngFmt := 0
    static imagePngFmt := 0
    if (!pngFmt)
        pngFmt := DllCall("RegisterClipboardFormatW", "Str", "PNG", "UInt")
    if (!imagePngFmt)
        imagePngFmt := DllCall("RegisterClipboardFormatW", "Str", "image/png", "UInt")

    if DllCall("IsClipboardFormatAvailable", "UInt", 2)
        || DllCall("IsClipboardFormatAvailable", "UInt", 8)
        || DllCall("IsClipboardFormatAvailable", "UInt", 17)
        return true

    if (pngFmt && DllCall("IsClipboardFormatAvailable", "UInt", pngFmt))
        return true

    if (imagePngFmt && DllCall("IsClipboardFormatAvailable", "UInt", imagePngFmt))
        return true

    return false
}

InsertTextAtCaret(editCtrl, text) {
    ; EM_REPLACESEL replaces current selection (caret if none) with text.
    ; wParam=1 => can undo.
    DllCall("User32.dll\SendMessageW", "Ptr", editCtrl.Hwnd, "UInt", 0x00C2, "Ptr", 1, "Str", text)
}

SaveClipboardImagePng(path) {
    if !DllCall("OpenClipboard", "Ptr", 0)
        return false

    ok := false
    pBitmap := 0

    try {
        if !ClipboardHasImage()
            return false

        if !EnsureGdiPlusStarted()
            return false

        if SaveClipboardPngStream(path)
            return true

        if (hBitmap := DllCall("GetClipboardData", "UInt", 2, "Ptr")) { ; CF_BITMAP
            if DllCall("Gdiplus.dll\GdipCreateBitmapFromHBITMAP", "Ptr", hBitmap, "Ptr", 0, "PtrP", &pBitmap) != 0
                return false
        } else if (hDib := DllCall("GetClipboardData", "UInt", 17, "Ptr")) || (hDib := DllCall("GetClipboardData", "UInt", 8, "Ptr")) { ; CF_DIBV5/CF_DIB
            pDib := DllCall("Kernel32.dll\GlobalLock", "Ptr", hDib, "Ptr")
            if !pDib
                return false
            try {
                pInfo := pDib
                pBits := DibBitsPtr(pInfo)
                if !pBits
                    return false
                if DllCall("Gdiplus.dll\GdipCreateBitmapFromGdiDib", "Ptr", pInfo, "Ptr", pBits, "PtrP", &pBitmap) != 0
                    return false
            } finally {
                DllCall("Kernel32.dll\GlobalUnlock", "Ptr", hDib)
            }
        } else {
            return false
        }

        clsid := Buffer(16, 0)
        if !GetEncoderClsid("image/png", clsid)
            return false

        wpath := Buffer((StrLen(path) + 1) * 2, 0)
        StrPut(path, wpath, "UTF-16")
        if DllCall("Gdiplus.dll\GdipSaveImageToFile", "Ptr", pBitmap, "Ptr", wpath, "Ptr", clsid, "Ptr", 0) = 0
            ok := true
    } finally {
        if (pBitmap)
            DllCall("Gdiplus.dll\GdipDisposeImage", "Ptr", pBitmap)
        DllCall("CloseClipboard")
    }

    return ok
}

SaveClipboardPngStream(path) {
    static pngFmt := 0
    static imagePngFmt := 0
    if (!pngFmt)
        pngFmt := DllCall("RegisterClipboardFormatW", "Str", "PNG", "UInt")
    if (!imagePngFmt)
        imagePngFmt := DllCall("RegisterClipboardFormatW", "Str", "image/png", "UInt")

    if (pngFmt) {
        h := DllCall("GetClipboardData", "UInt", pngFmt, "Ptr")
        if h
            return WriteHGlobalToFile(h, path)
    }

    if (imagePngFmt) {
        h := DllCall("GetClipboardData", "UInt", imagePngFmt, "Ptr")
        if h
            return WriteHGlobalToFile(h, path)
    }

    return false
}

WriteHGlobalToFile(hMem, path) {
    p := DllCall("Kernel32.dll\GlobalLock", "Ptr", hMem, "Ptr")
    if !p
        return false
    sz := DllCall("Kernel32.dll\GlobalSize", "Ptr", hMem, "UPtr")
    try {
        f := FileOpen(path, "w")
        if !IsObject(f)
            return false
        f.RawWrite(p, sz)
        f.Close()
        return true
    } finally {
        DllCall("Kernel32.dll\GlobalUnlock", "Ptr", hMem)
    }
}

EnsureGdiPlusStarted() {
    static started := false
    static token := 0
    if started
        return true

    h := DllCall("Kernel32.dll\LoadLibraryW", "Str", "Gdiplus.dll", "Ptr")
    if (!h)
        return false

    si := Buffer(A_PtrSize = 8 ? 24 : 16, 0)
    NumPut("UInt", 1, si, 0)
    if DllCall("Gdiplus.dll\GdiplusStartup", "PtrP", &token, "Ptr", si, "Ptr", 0) != 0
        return false

    started := true
    return true
}

DibBitsPtr(pInfo) {
    biSize := NumGet(pInfo, 0, "UInt")
    if (biSize < 40)
        return 0

    bitCount := NumGet(pInfo, 14, "UShort")
    compression := NumGet(pInfo, 16, "UInt")
    clrUsed := NumGet(pInfo, 32, "UInt")

    colorCount := clrUsed
    if (colorCount = 0 && bitCount <= 8)
        colorCount := 1 << bitCount

    extraMasks := 0
    if (compression = 3) ; BI_BITFIELDS
        extraMasks := 12

    return pInfo + biSize + extraMasks + (colorCount * 4)
}

GetEncoderClsid(mimeType, clsidBuf) {
    size := 0
    count := 0
    if !EnsureGdiPlusStarted()
        return false
    if DllCall("Gdiplus.dll\GdipGetImageEncodersSize", "UIntP", &count, "UIntP", &size) != 0
        return false

    encoders := Buffer(size, 0)
    if DllCall("Gdiplus.dll\GdipGetImageEncoders", "UInt", count, "UInt", size, "Ptr", encoders) != 0
        return false

    structSize := (A_PtrSize = 8) ? 104 : 76
    mimeOffset := (A_PtrSize = 8) ? 48 : 36

    Loop count {
        base := (A_Index - 1) * structSize
        pMime := NumGet(encoders, base + mimeOffset, "Ptr")
        if !pMime
            continue
        if (StrGet(pMime, "UTF-16") = mimeType) {
            DllCall("RtlMoveMemory", "Ptr", clsidBuf.Ptr, "Ptr", encoders.Ptr + base, "UPtr", 16)
            return true
        }
    }
    return false
}

NormalizeQuickNoteField(value) {
    value := StrReplace(value, "`r`n", " ")
    value := StrReplace(value, "`n", " ")
    value := StrReplace(value, "`r", " ")
    return Trim(value)
}

GetSelectedText() {
    ClipSaved := ClipboardAll()
    A_Clipboard := ""
    Send "^c"
    if !ClipWait(1) {
        A_Clipboard := ClipSaved
        return ""
    }

    selectedText := A_Clipboard
    A_Clipboard := ClipSaved
    return selectedText
}

#HotIf WinActive("Quick Note ahk_class AutoHotkeyGUI")
+Enter::SaveQuickNote()
^v::QuickNotePasteSmart()
#HotIf

; Shift + Win + X => Append selected text to file with ";" delimiter
#+x::{
    ClipSaved := ClipboardAll()
    A_Clipboard := ""
    Send "^c"
    if !ClipWait(1) {
        A_Clipboard := ClipSaved
        return
    }

    text := A_Clipboard
    text := StrReplace(text, "`r`n", " ")
    text := StrReplace(text, "`n", " ")
    text := StrReplace(text, "`r", " ")
    text := Trim(text)

    if (text = "") {
        A_Clipboard := ClipSaved
        return
    }

    filePath := "C:\Users\HOANG PHI LONG DANG\OneDrive\OBSIDIAN 24 09 01\24 09 01 obsidian-go-obsidian_v.0.3.1\Timestamps.md"
    file := FileOpen(filePath, "a", "UTF-8")
    if IsObject(file) {
        if (file.Length > 0)
            file.Write(";")
        file.Write(text)
        file.Close()
    }

    A_Clipboard := ClipSaved
}

; Shift + Win + Z => Wrap selected text in |(c1:: ... |)
#+z::{
    ClipSaved := ClipboardAll()
    A_Clipboard := ""
    Send "^c"
    if !ClipWait(1) {
        A_Clipboard := ClipSaved
        return
    }

    text := Trim(A_Clipboard)
    if (text = "") {
        A_Clipboard := ClipSaved
        return
    }

    wrapped := "|(c1::" text "|)"
    A_Clipboard := wrapped
    ClipWait()
    Send "^v"

    Sleep 100
    A_Clipboard := ClipSaved
}
