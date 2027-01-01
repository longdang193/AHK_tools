#Requires AutoHotkey v2.0
#Include lib\Appearance.ahk
#SingleInstance Force
SendMode "Input"

; STANDALONE job/CV note creator. Run this alongside the MAIN script with its old #+j handler removed.
JOBS_DIR := "C:\Users\HOANG PHI LONG DANG\OneDrive\OBSIDIAN 24 09 01\24 09 01 obsidian-go-obsidian_v.0.3.1\JOBS"
PDF_DIR  := "C:\Users\HOANG PHI LONG DANG\repos\career-ops\data.private"

; Converter and its related assets are in the myCVs repository.
CV_REPO := "C:\Users\HOANG PHI LONG DANG\repos\myCVs"
CONVERTER_PATH := CV_REPO "\build_refined_converter_generic.py"
; Verified from myCVs.zip: the PDF stylesheet is under tmp\pdfs.
CV_CSS_PATH := CV_REPO "\tmp\pdfs\cv.css"
INTER_REGULAR_PATH := CV_REPO "\fonts\Inter-Regular.ttf"
INTER_BOLD_PATH    := CV_REPO "\fonts\Inter-Bold.ttf"
; Requires Python launcher `py` and Python 3 installed on PATH.
PYTHON_COMMAND := "py -3"

#+j::{
    ; Wait for the shortcut keys to be released before Ctrl+C.
    KeyWait "j"
    while (GetKeyState("Shift", "P") || GetKeyState("LWin", "P") || GetKeyState("RWin", "P"))
        Sleep 20
    Sleep 60
    selectedPosition := GetJobSelectedText()
    try ShowJobCvDialog(selectedPosition)
    catch as e
        JobCVNotify "Could not open job/CV dialog:`n" e.Message, "Job CV", 16
}

ShowJobCvDialog(selectedPosition := "") {
    g := Gui("+AlwaysOnTop +OwnDialogs +Resize +MinSize690x550", "New Job Application and CV")
    g.MarginX := 14
    g.MarginY := 12
    g.SetFont("s10", "Segoe UI")
    g.AddText("xm", "Position (pre-filled from selected text)")
    position := g.AddEdit("xm w700", selectedPosition)
    g.AddText("xm y+9", "Company")
    company := g.AddEdit("xm w700")
    g.AddText("xm y+9", "Job description (JD URL)")
    jd := g.AddEdit("xm w700")
    g.AddText("xm y+9", "CV Markdown (required for PDF conversion)")
    cv := g.AddEdit("xm w700 r13 WantTab +VScroll")
    g.AddText("xm y+9", "Cover Letter Markdown (optional; saved separately)")
    cover := g.AddEdit("xm w700 r10 WantTab +VScroll")
    createBoth := g.AddButton("xm y+12 w170 Default", "Create Note and CV")
    createOnly := g.AddButton("x+10 w160", "Create Note Only")
    cancel := g.AddButton("x+10 w90", "Cancel")
    createBoth.OnEvent("Click", (*) => SaveJobCv(g, company, position, jd, cv, cover, true))
    createOnly.OnEvent("Click", (*) => SaveJobCv(g, company, position, jd, cv, cover, false))
    cancel.OnEvent("Click", (*) => g.Destroy())
    g.OnEvent("Close", (*) => g.Destroy())
    g.OnEvent("Escape", (*) => g.Destroy())
    AHKThemeApply(g,[createBoth])
    g.Show("Center")
    position.Focus()
}

SaveJobCv(g, companyCtrl, positionCtrl, jdCtrl, cvCtrl, coverCtrl, makePdf) {
    global JOBS_DIR, PDF_DIR, CONVERTER_PATH, CV_CSS_PATH, INTER_REGULAR_PATH, INTER_BOLD_PATH
    global PYTHON_COMMAND

    company := CleanJobComponent(companyCtrl.Value)
    position := CleanJobComponent(positionCtrl.Value)
    jd := Trim(StrReplace(StrReplace(jdCtrl.Value, "`r", ""), "`n", ""))
    cvText := Trim(StrReplace(cvCtrl.Value, "`r`n", "`n"), "`r`n`t ")
    coverText := Trim(StrReplace(coverCtrl.Value, "`r`n", "`n"), "`r`n`t ")
    if (company = "") {
        JobCVNotify "Enter a company name.", "Job CV", 48
        companyCtrl.Focus()
        return
    }
    if (position = "") {
        JobCVNotify "Enter a position.", "Job CV", 48
        positionCtrl.Focus()
        return
    }
    if (jd = "") {
        JobCVNotify "Enter the JD URL.", "Job CV", 48
        jdCtrl.Focus()
        return
    }
    if (makePdf && cvText = "") {
        JobCVNotify "Paste your CV Markdown before creating the PDF.", "Job CV", 48
        cvCtrl.Focus()
        return
    }
    if (makePdf) {
        for description, path in Map("Python converter", CONVERTER_PATH, "CV CSS", CV_CSS_PATH, "Inter Regular font", INTER_REGULAR_PATH, "Inter Bold font", INTER_BOLD_PATH) {
            if !FileExist(path) {
                JobCVNotify description " not found:`n" path "`n`nUpdate its path at the top of the AHK file.", "Job CV configuration", 16
                return
            }
        }
    }

    base := StrReplace(company, " ", "-") "-" StrReplace(position, " ", "-")
    try {
        DirCreate(JOBS_DIR)
        if makePdf
            DirCreate(PDF_DIR)
    } catch as e {
        JobCVNotify "Could not create output folder:`n" e.Message, "Job CV", 16
        return
    }
    ; Never overwrite an existing note or PDF; keep both base filenames matching.
    suffix := 1
    loop {
        stem := base (suffix = 1 ? "" : "-" suffix)
        mdPath := JOBS_DIR "\" stem ".md"
        pdfPath := PDF_DIR "\" stem ".pdf"
        coverMdPath := JOBS_DIR "\" stem "-cover.md"
        coverPdfPath := PDF_DIR "\" stem "-cover.pdf"
        if !FileExist(mdPath) && (!makePdf || !FileExist(pdfPath)) && (!coverText || !FileExist(coverMdPath)) && (!makePdf || !coverText || !FileExist(coverPdfPath))
            break
        suffix += 1
    }
    ts := FormatTime(, "yyyy-MM-dd-HH-mm")
    ; Preserve the exact user-requested YAML keys and plain text values.
    note := "---`n"
        . "aliases: []`n"
        . "status: []`n"
        . "time: " ts "`n"
        . 'tags: "#longdang/cv"' "`n"
        . "JD: " jd "`n"
        . "POSITION: " position "`n"
        . "LOCATION:`n"
        . "COMPANY: " company "`n"
        . "---`n"
    if (cvText != "") {
        ; If pasted CV starts with its own blank YAML block (--- / ---), strip that duplicate.
        cvText := RegExReplace(cvText, "^---\s*\n---\s*(\n|$)", "")
        note .= "`n" cvText "`n"
    }

    ; Create the Markdown note before converting. Keep it if conversion fails.
    try {
        f := FileOpen(mdPath, "w", "UTF-8-RAW")
        if !IsObject(f)
            throw Error("Could not open file for writing")
        f.Write(note)
        f.Close()
    } catch as e {
        JobCVNotify "Failed to save Markdown note:`n" e.Message, "Job CV", 16
        return
    }

    if (coverText != "") {
        ; The GitHub converter replaces {{POSITION}} and {{COMPANY}} in this document.
        try {
            f := FileOpen(coverMdPath, "w", "UTF-8-RAW")
            if !IsObject(f)
                throw Error("Could not open cover letter for writing")
            f.Write(coverText "`n")
            f.Close()
        } catch as e {
            JobCVNotify "CV note saved, but cover letter could not be saved:`n" e.Message, "Job CV", 16
            return
        }
    }

    if !makePdf {
        g.Destroy()
        JobCVNotify "Markdown note created:`n" mdPath, "Job CV", 64
        return
    }

    logPath := A_Temp "\job_cv_convert_" A_TickCount ".log"
    ; The supplied converter's arguments: markdown css output --inter-regular ... --inter-bold ...
    command := PYTHON_COMMAND " " CmdQ(CONVERTER_PATH) " " CmdQ(mdPath) " " CmdQ(CV_CSS_PATH)
        . " " CmdQ(pdfPath) " --inter-regular " CmdQ(INTER_REGULAR_PATH)
        . " --inter-bold " CmdQ(INTER_BOLD_PATH)
    if (coverText != "") {
        command .= " --cover-markdown " CmdQ(coverMdPath)
            . " --cover-output " CmdQ(coverPdfPath)
            . " --position " CmdQ(position) " --company " CmdQ(company)
        ; The converter defaults to CV_CSS_PATH for the cover's styling.
    }
    ; Launch converter asynchronously, capture its full log, and monitor it via a timer.
    ; Use a short .cmd launcher to avoid fragile nested Windows quoting.
    runnerPath := A_Temp "\job_cv_run_" A_TickCount ".cmd"
    exitPath := A_Temp "\job_cv_exit_" A_TickCount ".txt"
    try {
        runner := "@echo off`r`n" command " > " CmdQ(logPath) " 2>&1`r`n"
            . "echo %ERRORLEVEL% > " CmdQ(exitPath) "`r`n"
        FileAppend runner, runnerPath, "UTF-8-RAW"
    } catch as e {
        JobCVNotify "Could not prepare converter launcher:`n" e.Message, "Job CV", 16
        return
    }
    cmd := CmdQ(A_ComSpec) " /D /C " CmdQ(runnerPath)
    try Run(cmd, , "Hide", &pid)
    catch as e {
        JobCVNotify "Markdown saved, but could not start PDF converter:`n" e.Message "`n`n" mdPath, "Job CV", 16
        return
    }
    g.Destroy()
    ; Poll the child process without blocking AutoHotkey's event loop.
    task := { pid: pid, mdPath: mdPath, pdfPath: pdfPath, coverPdfPath: coverPdfPath, hasCover: coverText != "", logPath: logPath, exitPath: exitPath, runnerPath: runnerPath }
    task.timer := CheckJobCvConversion.Bind(task)
    SetTimer(task.timer, 500)
    JobCVNotify "Markdown saved. PDF conversion is running in the background:`n" stem, "Job CV"
}

CheckJobCvConversion(task) {
    if ProcessExist(task.pid)
        return
    SetTimer(task.timer, 0)
    try FileDelete(task.runnerPath)

    ; CMD echoes the exit status into a text file. Normalize its content to a
    ; NUMBER: a displayed "0" may contain BOM, NUL or whitespace characters.
    hasExitCode := false
    exitCode := 0
    try {
        rawExit := FileRead(task.exitPath, "UTF-8")
        rawExit := StrReplace(rawExit, Chr(0xFEFF), "")
        rawExit := StrReplace(rawExit, Chr(0), "")
        rawExit := Trim(rawExit, " `t`r`n")
        if RegExMatch(rawExit, "^-?\d+$") {
            exitCode := rawExit + 0
            hasExitCode := true
        }
    }
    exitSuccess := hasExitCode && (exitCode = 0)
    exitLabel := hasExitCode ? ("" exitCode) : "unavailable"

    cvExists := FileExist(task.pdfPath) != ""
    coverExists := task.hasCover && (FileExist(task.coverPdfPath) != "")
    SplitPath task.pdfPath, &pdfName

    if cvExists {
        if (task.hasCover && !coverExists) {
            JobCVNotify "CV created: " pdfName "`nCover PDF missing. Exit: " exitLabel
                . "`nLog: " task.logPath, "Job CV", 16
        } else if !exitSuccess {
            JobCVNotify "PDF file(s) exist, but converter exit status is " exitLabel "."
                . "`nLog: " task.logPath, "Job CV", 16
        } else {
            JobCVNotify "CV created: " pdfName
                . (task.hasCover ? "`nCover-letter PDF created." : ""), "Job CV"
        }
        return
    }

    if exitSuccess {
        JobCVNotify "Converter exited successfully, but CV PDF was not found:"
            . "`n" task.pdfPath "`nLog: " task.logPath, "Job CV", 16
    } else {
        JobCVNotify "CV PDF missing (converter exit: " exitLabel "). Markdown note saved."
            . "`nLog: " task.logPath, "Job CV", 16
    }
}

; TrayTip returns immediately instead of blocking execution like MsgBox.
JobCVNotify(message, title := "Job CV", severity := 0) {
    TrayTip(message, title, severity = 16 ? 3 : severity = 48 ? 2 : 1)
}

CleanJobComponent(value) {
    value := RegExReplace(value, "[\r\n]+", " ")
    value := RegExReplace(Trim(value), "[^\p{L}\p{N} ]+", " ")
    return Trim(RegExReplace(value, " +", " "))
}

CmdQ(s) {
    return Chr(34) StrReplace(s, Chr(34), Chr(34) Chr(34)) Chr(34)
}

GetJobSelectedText() {
    saved := ClipboardAll()
    try {
        A_Clipboard := ""
        Send "^c"
        if !ClipWait(1)
            return ""
        return Trim(RegExReplace(A_Clipboard, "[\r\n]+", " "))
    } finally {
        A_Clipboard := saved
    }
}
