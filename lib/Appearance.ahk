#Requires AutoHotkey v2.0
; One native appearance module shared by the standalone AHK Tools scripts.
; The palette matches Windows AI Tools. No startup polling, private files,
; external libraries or process-wide theme hooks. High contrast wins.
global _ahkThemeMode := ""
global _ahkThemeEffective := ""
global _ahkThemePalette := ""
global _ahkThemeWindows := Map()
global _ahkThemeBrushes := Map()
global _ahkThemeInstalled := false

AHKThemeMode() {
    global _ahkThemeMode
    if _ahkThemeMode=""
        _ahkThemeMode := AHKThemeNormalize(EnvGet("AHK_TOOLS_THEME"))
    return _ahkThemeMode
}

AHKThemeSystemMode() {
    hc := Buffer(A_PtrSize=8?16:12,0)
    NumPut("UInt",hc.Size,hc)
    highContrast := DllCall("SystemParametersInfoW","uint",0x42,"uint",hc.Size,"ptr",hc,"uint",0) && (NumGet(hc,4,"UInt")&1)
    light := 1
    try light := RegRead("HKCU\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize","AppsUseLightTheme",1)
    return AHKThemeResolve(AHKThemeMode(),light,highContrast)
}

AHKThemePalette() {
    global _ahkThemePalette, _ahkThemeEffective
    if !IsObject(_ahkThemePalette) {
        _ahkThemeEffective := AHKThemeSystemMode()
        _ahkThemePalette := AHKThemeColors(_ahkThemeEffective)
    }
    return _ahkThemePalette
}

AHKThemeEffective() {
    global _ahkThemeEffective
    AHKThemePalette()
    return _ahkThemeEffective
}

AHKThemeInstall() {
    global _ahkThemeInstalled
    if _ahkThemeInstalled
        return
    _ahkThemeInstalled := true
    for message in [0x133,0x134,0x135,0x138]
        OnMessage(message,AHKThemeCtlColor)
    OnMessage(0x2B,AHKThemeListItemDraw)
    OnMessage(0x1A,AHKThemeSettingChange)
    OnMessage(0x31A,AHKThemeSettingChange)
    OnExit(AHKThemeStopMonitoring)
}

AHKThemeStopMonitoring(*) {
    global _ahkThemeInstalled
    _ahkThemeInstalled := false
    SetTimer(AHKThemeRefresh,0)
    for message in [0x133,0x134,0x135,0x138]
        OnMessage(message,AHKThemeCtlColor,0)
    OnMessage(0x2B,AHKThemeListItemDraw,0)
    OnMessage(0x1A,AHKThemeSettingChange,0)
    OnMessage(0x31A,AHKThemeSettingChange,0)
}

AHKThemeSettingChange(*) => SetTimer(AHKThemeRefresh,-1)

AHKThemeSetMode(mode) {
    global _ahkThemeMode
    _ahkThemeMode := AHKThemeNormalize(mode)
    AHKThemeRefresh()
}

AHKThemeRefresh() {
    global _ahkThemeEffective, _ahkThemePalette, _ahkThemeWindows
    next := AHKThemeSystemMode()
    if next=_ahkThemeEffective && IsObject(_ahkThemePalette)
        return
    _ahkThemeEffective := next,_ahkThemePalette := AHKThemeColors(next)
    for hwnd in _ahkThemeWindows.Clone() {
        g := GuiFromHwnd(hwnd)
        if !IsObject(g) || !g.HasOwnProp("_ahkTheme") {
            try _ahkThemeWindows.Delete(hwnd)
        } else AHKThemeApply(g)
    }
}

AHKThemeClass(hwnd) {
    buf := Buffer(256,0)
    DllCall("GetClassNameW","ptr",hwnd,"ptr",buf,"int",128)
    return StrGet(buf,"UTF-16")
}

AHKThemeCtlColor(hdc,child,msg,hwnd) {
    global _ahkThemeWindows,_ahkThemeEffective
    if !IsSet(_ahkThemeWindows) || !_ahkThemeWindows.Has(hwnd) || !IsSet(_ahkThemeEffective) || _ahkThemeEffective!="dark"
        return
    p := AHKThemePalette(),className := AHKThemeClass(child)
    input := msg=0x133 || msg=0x134 || className="Edit" || className="ListBox"
    bg := input?p["input"]:p["window"]
    fg := DllCall("IsWindowEnabled","ptr",child)?p["text"]:p["disabled"]
    DllCall("gdi32\SetTextColor","ptr",hdc,"uint",AHKThemeRgb(fg))
    DllCall("gdi32\SetBkColor","ptr",hdc,"uint",AHKThemeRgb(bg))
    return AHKThemeBrush(bg)
}

AHKThemeApply(g, primary := unset) {
    global _ahkThemeWindows
    AHKThemeInstall()
    p := AHKThemePalette(), mode := AHKThemeEffective(), dark := mode="dark"
    if !g.HasOwnProp("_ahkTheme")
        g._ahkTheme := Map()
    if IsSet(primary) {
        g._ahkTheme := Map()
        for ctrl in primary
            g._ahkTheme[ctrl.Hwnd] := true
    }
    if !_ahkThemeWindows.Has(g.Hwnd) {
        for hwnd in _ahkThemeWindows.Clone()
            if !IsObject(GuiFromHwnd(hwnd)) {
                try _ahkThemeWindows.Delete(hwnd)
            }
        _ahkThemeWindows[g.Hwnd] := true
    }
    g.BackColor := dark?Format("{:06X}",p["window"]):"Default"
    AHKThemeNativeTitle(g.Hwnd,dark,mode="contrast")
    for ctrl in g {
        controlType := ctrl.Type
        if controlType="Button" || controlType="CheckBox" {
            if !ctrl.HasOwnProp("_ahkThemeDraw") {
                ctrl._ahkThemeDraw := true
                ctrl.OnNotify(-12,AHKThemeButtonDraw)
            }
            AHKThemeSubclass(ctrl.Hwnd,2)
        } else if controlType="Text"
            ctrl.SetFont(dark?"c" Format("{:06X}",p["text"]):"cDefault")
        else if controlType="Edit" || controlType="ListBox"
            AHKThemeSetNative(ctrl.Hwnd,dark?"DarkMode_Explorer":"")
        else if controlType="Tab3" || controlType="Tab2" || controlType="Tab"
            AHKThemeSubclass(ctrl.Hwnd,1)
    }
    DllCall("RedrawWindow","ptr",g.Hwnd,"ptr",0,"ptr",0,"uint",0x185)
}

; The native list box retains its item strings, selection and keyboard
; behavior. Owner drawing is needed because system selection colors can
; otherwise be light even when the parent is dark.
AHKThemeListBox(g,options,items) {
    AHKThemeInstall()
    ctrl := g.AddListBox(options " +0x50",items) ; LBS_OWNERDRAWFIXED | LBS_HASSTRINGS
    ctrl._ahkThemeList := true
    dc := DllCall("GetDC","ptr",ctrl.Hwnd,"ptr")
    if dc {
        font := SendMessage(0x31,0,0,ctrl.Hwnd)
        old := font?DllCall("gdi32\SelectObject","ptr",dc,"ptr",font,"ptr"):0
        try {
            tm := Buffer(60,0)
            if DllCall("gdi32\GetTextMetricsW","ptr",dc,"ptr",tm) {
                height := SendMessage(0x1A1,0,0,ctrl.Hwnd)
                if height<NumGet(tm,0,"Int")
                    SendMessage(0x1A0,0,NumGet(tm,0,"Int")+2,ctrl.Hwnd)
            }
        } finally {
            if old
                DllCall("gdi32\SelectObject","ptr",dc,"ptr",old)
            DllCall("ReleaseDC","ptr",ctrl.Hwnd,"ptr",dc)
        }
    }
    return ctrl
}

AHKThemeListItemDraw(wParam,data,msg,hwnd) {
    if !data || NumGet(data,0,"UInt")!=2 ; ODT_LISTBOX
        return
    child := NumGet(data,A_PtrSize=8?24:20,"Ptr"),ctrl := GuiCtrlFromHwnd(child)
    if !IsObject(ctrl) || ctrl.Type!="ListBox" || !ctrl.HasOwnProp("_ahkThemeList")
        return
    item := NumGet(data,8,"UInt"),state := NumGet(data,16,"UInt")
    hdc := NumGet(data,A_PtrSize=8?32:24,"Ptr"),rc := AHKThemeCopyRect(data+(A_PtrSize=8?40:28))
    p := AHKThemePalette(),dark := AHKThemeEffective()="dark",selected := state&1,disabled := state&4
    brush := dark?AHKThemeBrush(selected?p["selected"]:p["input"]):DllCall("GetSysColorBrush","int",selected?13:5,"ptr")
    fg := dark?(disabled?p["disabled"]:p["text"]):AHKThemeSystemColor(disabled?17:(selected?14:8))
    DllCall("FillRect","ptr",hdc,"ptr",rc,"ptr",brush)
    if item!=0xFFFFFFFF {
        length := SendMessage(0x18A,item,0,child)
        if length>=0 && length<1000000 {
            buf := Buffer((length+1)*2,0)
            SendMessage(0x189,item,buf.Ptr,child)
            DllCall("InflateRect","ptr",rc,"int",-4,"int",0)
            AHKThemeControlText(ctrl,hdc,rc,StrGet(buf,"UTF-16"),fg,0x4|0x20|0x8000|0x800,!!(state&0x10))
        }
    }
    return 1
}

AHKThemeTabLabel(hwnd,index) {
    ; TCITEMW: only request the text from the native tab control.
    buf := Buffer(4096,0),item := Buffer(A_PtrSize=8?40:28,0)
    NumPut("UInt",1,item,0),NumPut("Ptr",buf.Ptr,item,A_PtrSize=8?16:12)
    NumPut("Int",2048,item,A_PtrSize=8?24:16)
    return SendMessage(0x133C,index,item.Ptr,hwnd)?StrGet(buf,"UTF-16"):""
}

AHKThemePaintTab(ctrl,hdc,rc) {
    p := AHKThemePalette(),count := SendMessage(0x1304,0,0,ctrl.Hwnd),selected := SendMessage(0x130B,0,0,ctrl.Hwnd)
    DllCall("FillRect","ptr",hdc,"ptr",rc,"ptr",AHKThemeBrush(p["window"]))
    Loop count {
        i := A_Index-1,cell := Buffer(16,0)
        if !SendMessage(0x130A,i,cell.Ptr,ctrl.Hwnd)
            continue
        ; Native tab scrolling, sizing and selection continue to work.
        if NumGet(cell,8,"Int")<=0 || NumGet(cell,0,"Int")>=NumGet(rc,8,"Int")
            continue
        DllCall("FillRect","ptr",hdc,"ptr",cell,"ptr",AHKThemeBrush(i=selected?p["selected"]:p["surface"]))
        DllCall("FrameRect","ptr",hdc,"ptr",cell,"ptr",AHKThemeBrush(i=selected?p["accent"]:p["border"]))
        DllCall("InflateRect","ptr",cell,"int",-4,"int",-1)
        AHKThemeControlText(ctrl,hdc,cell,AHKThemeTabLabel(ctrl.Hwnd,i),p["text"],0x1|0x4|0x20|0x8000|0x800,i=selected&&DllCall("GetFocus","ptr")=ctrl.Hwnd)
    }
}

; The two existing one-line prompts receive the same theme in dark mode.
; Light/high-contrast keeps the native InputBox, including its OS settings.
AHKThemeInputBox(prompt,title,defaultValue:="",width:=0) {
    AHKThemeInstall()
    AHKThemeRefresh()
    if AHKThemeEffective()!="dark"
        return InputBox(prompt,title,width?"w" width " h125":"",defaultValue)
    prior := WinExist("A"),g := Gui("+OwnDialogs",title),result := {Result:"Cancel",Value:""}
    g.SetFont("s10","Segoe UI")
    w := width?Max(180,width-28):320
    g.AddText("w" w,prompt)
    inputCtrl := g.AddEdit("xm w" w,defaultValue)
    ok := g.AddButton("xm y+10 w90 Default","OK")
    cancel := g.AddButton("x+8 w90","Cancel")
    ok.OnEvent("Click",(*)=>AHKThemeCloseInput(g,inputCtrl,result,prior,true))
    cancel.OnEvent("Click",(*)=>AHKThemeCloseInput(g,inputCtrl,result,prior,false))
    g.OnEvent("Close",(*)=>AHKThemeCloseInput(g,inputCtrl,result,prior,false))
    g.OnEvent("Escape",(*)=>AHKThemeCloseInput(g,inputCtrl,result,prior,false))
    AHKThemeApply(g,[ok])
    hwnd := g.Hwnd,g.Show("AutoSize Center"),inputCtrl.Focus()
    SendMessage(0xB1,0,-1,inputCtrl.Hwnd)
    WinWaitClose("ahk_id " hwnd)
    return result
}

AHKThemeCloseInput(g,inputCtrl,result,prior,accepted) {
    restore := WinActive("ahk_id " g.Hwnd)
    result.Result := accepted?"OK":"Cancel"
    result.Value := inputCtrl.Value
    g.Destroy()
    if restore && prior && WinExist("ahk_id " prior)
        WinActivate("ahk_id " prior)
}

AHKThemeNormalize(value) {
    value := Type(value) = "String" ? StrLower(Trim(value)) : ""
    return value = "dark" || value = "light" ? value : "system"
}

AHKThemeResolve(mode, systemLight, highContrast := false) {
    mode := AHKThemeNormalize(mode)
    return highContrast ? "contrast" : (mode = "system" ? (systemLight ? "light" : "dark") : mode)
}

AHKThemeRgb(rgb) => ((rgb & 0xFF) << 16) | (rgb & 0xFF00) | ((rgb >> 16) & 0xFF)

AHKThemeColors(mode) {
    if mode = "dark"
        return Map("window", 0x202227, "title", 0x191B20, "input", 0x191C21, "surface", 0x292C32, "text", 0xF1F3F6, "secondary", 0xBFC6D1, "border", 0x535964, "button", 0x353941, "hover", 0x444B55, "accent", 0x8AB9F2, "primary", 0x2466A5, "white", 0xFFFFFF, "disabled", 0x888F9A, "disabledBg", 0x2B2E34, "selected", 0x293B51)
    return Map() ; Light and high contrast use the Windows palette.
}

AHKThemeBrush(rgb) {
    global _ahkThemeBrushes
    if !_ahkThemeBrushes.Has(rgb)
        _ahkThemeBrushes[rgb] := DllCall("gdi32\CreateSolidBrush", "uint", AHKThemeRgb(rgb), "ptr")
    return _ahkThemeBrushes[rgb]
}

AHKThemeNativeTitle(hwnd, dark, contrast := false) {
    ; Windows 11 caption colors also support explicit dark while the OS is
    ; light. Older versions ignore unsupported attributes; use the documented
    ; immersive title flag, with its older Windows 10 attribute as fallback.
    value := dark ? 1 : 0
    try {
        result := DllCall("dwmapi\DwmSetWindowAttribute", "ptr", hwnd, "uint", 20, "int*", &value, "uint", 4, "int")
        if result
            DllCall("dwmapi\DwmSetWindowAttribute", "ptr", hwnd, "uint", 19, "int*", &value, "uint", 4)
        p := AHKThemePalette()
        caption := dark && !contrast ? AHKThemeRgb(p["title"]) : 0xFFFFFFFF
        text := dark && !contrast ? AHKThemeRgb(p["text"]) : 0xFFFFFFFF
        DllCall("dwmapi\DwmSetWindowAttribute", "ptr", hwnd, "uint", 35, "uint*", &caption, "uint", 4)
        DllCall("dwmapi\DwmSetWindowAttribute", "ptr", hwnd, "uint", 36, "uint*", &text, "uint", 4)
    }
}

AHKThemeSetNative(hwnd, theme) {
    ; Best-effort control theme on Windows versions exposing dark visual
    ; styles. Core text/background colors are supplied through Win32 messages.
    try DllCall("uxtheme\SetWindowTheme", "ptr", hwnd, "ptr", theme = "" ? 0 : StrPtr(theme), "ptr", 0)
}

AHKThemeButtonDraw(ctrl, nm) {
    if AHKThemeEffective() != "dark"
        return
    stageOffset := A_PtrSize = 8 ? 24 : 12
    if NumGet(nm, stageOffset, "UInt") != 1 ; CDDS_PREPAINT
        return
    hdc := NumGet(nm, A_PtrSize = 8 ? 32 : 16, "Ptr")
    rc := nm + (A_PtrSize = 8 ? 40 : 20)
    state := NumGet(nm, A_PtrSize = 8 ? 64 : 40, "UInt")
    AHKThemePaintButton(ctrl, hdc, rc, state)
    return 4 ; CDRF_SKIPDEFAULT
}

AHKThemePaintButton(ctrl, hdc, rc, state) {
    p := AHKThemePalette(), primary := ctrl.Gui._ahkTheme.Has(ctrl.Hwnd)
    disabled := !DllCall("IsWindowEnabled", "ptr", ctrl.Hwnd) || (state & 4)
    if ctrl.Type = "CheckBox" {
        AHKThemeCheckBoxDraw(ctrl, hdc, rc, state, p, disabled)
        return
    }
    fill := disabled ? p["disabledBg"] : (primary ? p["primary"] : ((state & 0x41) ? p["hover"] : p["button"]))
    fg := disabled ? p["disabled"] : (primary ? p["white"] : p["text"])
    DllCall("FillRect", "ptr", hdc, "ptr", rc, "ptr", AHKThemeBrush(fill))
    DllCall("FrameRect", "ptr", hdc, "ptr", rc, "ptr", AHKThemeBrush(primary && !disabled ? p["primary"] : p["border"]))
    padded := AHKThemeCopyRect(rc)
    DllCall("InflateRect", "ptr", padded, "int", -4, "int", -2)
    AHKThemeControlText(ctrl, hdc, padded, ctrl.Text, fg, 0x1 | 0x4 | 0x20 | 0x8000, !disabled && (state & 0x10))
}

AHKThemeCopyRect(rc) {
    dst := Buffer(16, 0)
    Loop 4
        NumPut("Int", NumGet(rc, (A_Index-1)*4, "Int"), dst, (A_Index-1)*4)
    return dst
}

AHKThemeCheckBoxDraw(ctrl, hdc, rc, state, p, disabled) {
    DllCall("FillRect", "ptr", hdc, "ptr", rc, "ptr", AHKThemeBrush(p["window"]))
    left := NumGet(rc, 0, "Int"), top := NumGet(rc, 4, "Int"), bottom := NumGet(rc, 12, "Int")
    dpi := A_ScreenDPI
    try dpi := DllCall("GetDpiForWindow", "ptr", ctrl.Hwnd, "uint")
    ; GetDpiForWindow may be unavailable on older Windows. Preserve the
    ; native control size and use a DPI-scaled indicator and label gap.
    if dpi < 48
        dpi := A_ScreenDPI
    size := Min(bottom-top-2, Max(10, Round(14*dpi/96)))
    if size < 2
        return
    gap := Max(4, Round(6*dpi/96))
    x := left+1, y := top + Floor((bottom-top-size)/2)
    glyph := Buffer(16, 0)
    NumPut("Int", x, "Int", y, "Int", x+size, "Int", y+size, glyph)
    checked := SendMessage(0xF0, 0, 0, ctrl.Hwnd) ; BM_GETCHECK, incl. indeterminate
    fill := disabled ? p["disabledBg"] : (checked ? p["primary"] : p["input"])
    border := disabled ? p["border"] : ((state & 0x41) || checked ? p["accent"] : p["border"])
    DllCall("FillRect", "ptr", hdc, "ptr", glyph, "ptr", AHKThemeBrush(fill))
    DllCall("FrameRect", "ptr", hdc, "ptr", glyph, "ptr", AHKThemeBrush(border))
    if checked {
        ; Draw the mark with a stock DC pen, not a font-dependent glyph
        ; or a new GDI handle per paint. Restore the HDC state afterwards.
        oldPen := DllCall("gdi32\SelectObject", "ptr", hdc, "ptr", DllCall("gdi32\GetStockObject", "int", 19, "ptr"), "ptr")
        oldColor := DllCall("gdi32\SetDCPenColor", "ptr", hdc, "uint", AHKThemeRgb(disabled ? p["disabled"] : p["white"]), "uint")
        try {
            if checked = 2 {
                DllCall("gdi32\MoveToEx", "ptr", hdc, "int", x+Round(size*.25), "int", y+Floor(size/2), "ptr", 0)
                DllCall("gdi32\LineTo", "ptr", hdc, "int", x+Round(size*.75), "int", y+Floor(size/2))
            } else {
                Loop 2 {
                    dy := A_Index-1
                    DllCall("gdi32\MoveToEx", "ptr", hdc, "int", x+Round(size*.22), "int", y+Round(size*.49)+dy, "ptr", 0)
                    DllCall("gdi32\LineTo", "ptr", hdc, "int", x+Round(size*.43), "int", y+Round(size*.68)+dy)
                    DllCall("gdi32\LineTo", "ptr", hdc, "int", x+Round(size*.78), "int", y+Round(size*.29)+dy)
                }
            }
        } finally {
            DllCall("gdi32\SetDCPenColor", "ptr", hdc, "uint", oldColor)
            if oldPen
                DllCall("gdi32\SelectObject", "ptr", hdc, "ptr", oldPen)
        }
    }
    labelRect := AHKThemeCopyRect(rc)
    NumPut("Int",x+size+gap,labelRect,0)
    ; Label is painted separately, guaranteeing readable text on the dark
    ; window even when a native checkbox ignores WM_CTLCOLORSTATIC.
    AHKThemeControlText(ctrl, hdc, labelRect, ctrl.Text, disabled ? p["disabled"] : p["text"], 0x10, !disabled && (state & 0x10))
}

AHKThemeControlText(ctrl, hdc, rect, text, color, flags, focused := false) {
    previousColor := DllCall("gdi32\SetTextColor", "ptr", hdc, "uint", AHKThemeRgb(color), "uint")
    previousMode := DllCall("gdi32\SetBkMode", "ptr", hdc, "int", 1)
    font := SendMessage(0x31, 0, 0, ctrl.Hwnd)
    oldFont := font ? DllCall("gdi32\SelectObject", "ptr", hdc, "ptr", font, "ptr") : 0
    try {
        if SendMessage(0x129, 0, 0, ctrl.Hwnd) & 2 ; UISF_HIDEACCEL
            flags |= 0x100000
        if flags & 0x10 { ; DT_WORDBREAK: retain full disclosure, not ellipsis.
            extent := AHKThemeCopyRect(rect.Ptr)
            DllCall("DrawTextW", "ptr", hdc, "wstr", text, "int", -1, "ptr", extent, "uint", flags | 0x400)
            height := NumGet(extent,12,"Int")-NumGet(extent,4,"Int")
            available := NumGet(rect,12,"Int")-NumGet(rect,4,"Int")
            if height < available
                NumPut("Int",NumGet(rect,4,"Int")+Floor((available-height)/2),rect,4)
        }
        DllCall("DrawTextW", "ptr", hdc, "wstr", text, "int", -1, "ptr", rect, "uint", flags)
        if focused
            DllCall("DrawFocusRect", "ptr", hdc, "ptr", rect)
    } finally {
        if oldFont
            DllCall("gdi32\SelectObject", "ptr", hdc, "ptr", oldFont)
        DllCall("gdi32\SetTextColor", "ptr", hdc, "uint", previousColor)
        DllCall("gdi32\SetBkMode", "ptr", hdc, "int", previousMode)
    }
}


AHKThemeSubclassCallback() {
    static proc := CallbackCreate(AHKThemeSubclassProc, , 6)
    return proc
}

AHKThemeSubclass(hwnd, kind) {
    proc := AHKThemeSubclassCallback()
    ; A repeated SetWindowSubclass for the same (proc,id) updates refData.
    DllCall("comctl32\SetWindowSubclass", "ptr", hwnd, "ptr", proc, "uptr", 1, "uptr", kind)
}

AHKThemeButtonState(hwnd) {
    state := SendMessage(0xF2,0,0,hwnd) ; BM_GETSTATE (not the paint message)
    point := Buffer(8,0), rect := Buffer(16,0)
    DllCall("GetCursorPos","ptr",point)
    DllCall("GetWindowRect","ptr",hwnd,"ptr",rect)
    x := NumGet(point,0,"Int"), y := NumGet(point,4,"Int")
    hot := x>=NumGet(rect,0,"Int") && x<NumGet(rect,8,"Int") && y>=NumGet(rect,4,"Int") && y<NumGet(rect,12,"Int")
    return ((state & 4) ? 1 : 0) | ((state & 8) ? 0x10 : 0) | ((hot || (state & 0x200) || DllCall("GetPropW","ptr",hwnd,"str","AHK.Tools.Dark.Hot","ptr")) ? 0x40 : 0)
}


AHKThemeSystemColor(index) => AHKThemeRgb(DllCall("GetSysColor","int",index,"uint"))

AHKThemeSubclassProc(hwnd, msg, wParam, lParam, id, kind) {
    global _ahkThemeInstalled, _ahkThemeEffective
    if msg = 0x82 { ; WM_NCDESTROY
        DllCall("RemovePropW","ptr",hwnd,"str","AHK.Tools.Dark.Hot","ptr")
        DllCall("comctl32\RemoveWindowSubclass","ptr",hwnd,"ptr",AHKThemeSubclassCallback(),"uptr",id)
        return DllCall("comctl32\DefSubclassProc","ptr",hwnd,"uint",msg,"uptr",wParam,"ptr",lParam,"ptr")
    }
    dark := IsSet(_ahkThemeInstalled) && _ahkThemeInstalled && IsSet(_ahkThemeEffective) && _ahkThemeEffective="dark"
    if dark && (msg = 0xF || msg = 0x318 || msg = 0x317) {
        ps := Buffer(A_PtrSize = 8 ? 72 : 64, 0)
        hdc := msg = 0xF ? DllCall("BeginPaint","ptr",hwnd,"ptr",ps,"ptr") : wParam
        try {
            if hdc {
                rc := Buffer(16, 0)
                DllCall("GetClientRect","ptr",hwnd,"ptr",rc)
                ctrl := GuiCtrlFromHwnd(hwnd)
                if IsObject(ctrl) {
                    if kind=1
                        AHKThemePaintTab(ctrl,hdc,rc)
                    else AHKThemePaintButton(ctrl,hdc,rc,AHKThemeButtonState(hwnd))
                }
            }
        } finally {
            if msg = 0xF
                DllCall("EndPaint","ptr",hwnd,"ptr",ps)
        }
        return 0
    }
    result := DllCall("comctl32\DefSubclassProc","ptr",hwnd,"uint",msg,"uptr",wParam,"ptr",lParam,"ptr")
    ; Native interaction is unchanged. Repaint on transitions (rather than
    ; a timer or replacing the control) to prevent a standard hover/press
    ; paint slipping through. WM_MOUSELEAVE is requested by native controls.
    if dark && kind != 1 && (msg = 0x200 || msg = 0x2A3 || msg = 0x201 || msg = 0x202 || msg = 0x7 || msg = 0x8 || msg = 0xA || msg = 0xC || msg = 0xF3 || msg = 0xF4 || msg = 0x14E || msg = 0x14F || msg = 0x100 || msg = 0x101) {
        if msg = 0x200 {
            if DllCall("GetPropW","ptr",hwnd,"str","AHK.Tools.Dark.Hot","ptr")
                return result
            DllCall("SetPropW","ptr",hwnd,"str","AHK.Tools.Dark.Hot","ptr",1)
            tme := Buffer(A_PtrSize = 8 ? 24 : 16,0)
            NumPut("UInt",tme.Size,"UInt",2,"Ptr",hwnd,tme)
            DllCall("TrackMouseEvent","ptr",tme)
        } else if msg = 0x2A3
            DllCall("RemovePropW","ptr",hwnd,"str","AHK.Tools.Dark.Hot","ptr")
        DllCall("InvalidateRect","ptr",hwnd,"ptr",0,"int",0)
    }
    if dark && kind=1 && (msg=0x201 || msg=0x202 || msg=0x100 || msg=0x101 || msg=0x130C || msg=0x7 || msg=0x8 || msg=0x5)
        DllCall("InvalidateRect","ptr",hwnd,"ptr",0,"int",0)
    return result
}

