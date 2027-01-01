#Requires AutoHotkey v2.0
#Include ..\lib\Appearance.ahk

checks := 0, g := ""
OnError(ReportUnhandled)
try {
    Check("default system",AHKThemeNormalize("unknown"),"system")
    Check("explicit dark",AHKThemeResolve("dark",1),"dark")
    Check("system dark",AHKThemeResolve("system",0),"dark")
    Check("system light",AHKThemeResolve("system",1),"light")
    Check("high contrast wins",AHKThemeResolve("dark",0,true),"contrast")
    AHKThemeSetMode("dark")
    Check("dark fixture mode",AHKThemeEffective(),"dark")
    g := Gui(,"AHK Tools appearance fixture")
    g.SetFont("s10","Segoe UI")
    tab := g.AddTab3("xm w360 h36 -Wrap",["Prompts","Jobs"])
    tab.UseTab()
    label := g.AddText("xm w360","Choose a category")
    inputCtrl := g.AddEdit("xm w360","Selected text")
    list := AHKThemeListBox(g,"xm w360 r4 AltSubmit",["First prompt","Selected prompt","Third prompt"])
    preview := g.AddEdit("xm w360 r3 ReadOnly","Preview text")
    checkBox := g.AddCheckBox("xm w360 Checked","Preserve existing field")
    primary := g.AddButton("xm w140 h35 Default","Paste")
    secondary := g.AddButton("x+8 w140 h35","Cancel")
    tab.Value := 2
    list.Choose(2)
    global clickCount := 0
    primary.OnEvent("Click",CountClick)
    AHKThemeApply(g,[primary])
    g.Show("NA AutoSize")
    Check("native tab type",tab.Type,"Tab3")
    Check("native tab selected",tab.Value,2)
    Check("native tab title",AHKThemeTabLabel(tab.Hwnd,1),"Jobs")
    tabRc := Buffer(16,0)
    Check("native tab bounds",SendMessage(0x130A,1,tabRc.Ptr,tab.Hwnd),1)
    CheckPaletteRegion(tab.Hwnd,"selected tab",AHKThemeColors("dark")["selected"],tabRc)
    Check("native list selection",list.Value,2)
    Check("native list text",list.Text,"Selected prompt")
    rowRc := Buffer(16,0)
    Check("native list bounds",SendMessage(0x198,1,rowRc.Ptr,list.Hwnd)>=0,true)
    CheckPaletteRegion(list.Hwnd,"selected list item",AHKThemeColors("dark")["selected"],rowRc)
    CheckPaletteRegion(label.Hwnd,"static label",AHKThemeColors("dark")["window"])
    CheckPaletteRegion(inputCtrl.Hwnd,"editable text",AHKThemeColors("dark")["input"])
    CheckPaletteRegion(preview.Hwnd,"readonly preview",AHKThemeColors("dark")["input"])
    CheckPaletteRegion(checkBox.Hwnd,"checkbox label",AHKThemeColors("dark")["window"])
    CheckPaletteRegion(primary.Hwnd,"primary button",AHKThemeColors("dark")["primary"])
    SendMessage(0x200,0,0x00050005,secondary.Hwnd)
    CheckPaletteRegion(secondary.Hwnd,"hovered button",AHKThemeColors("dark")["hover"])
    SendMessage(0x2A3,0,0,secondary.Hwnd)
    SendMessage(0xF5,0,0,primary.Hwnd),Sleep(50)
    Check("native button click",clickCount,1)
    SendMessage(0xF5,0,0,checkBox.Hwnd),Sleep(50)
    Check("native checkbox click",checkBox.Value,0)
    SendMessage(0xB1,2,7,inputCtrl.Hwnd)
    oldSelection := SendMessage(0xB0,0,0,inputCtrl.Hwnd)
    AHKThemeSetMode("light")
    Check("light restores native palette",AHKThemeEffective(),"light")
    Check("light list selection unchanged",list.Text,"Selected prompt")
    Check("light tab selection unchanged",tab.Value,2)
    AHKThemeSetMode("dark")
    Check("text remains unchanged",inputCtrl.Value,"Selected text")
    Check("edit selection unchanged",SendMessage(0xB0,0,0,inputCtrl.Hwnd),oldSelection)
    Check("preview remains unchanged",preview.Value,"Preview text")
    Check("dark list selection unchanged",list.Text,"Selected prompt")
    Check("dark tab selection unchanged",tab.Value,2)
    ; Warm cached brushes; destroy/recreate and switch modes without leaking.
    before := GuiResources()
    Loop 15 {
        AHKThemeSetMode(A_Index&1?"light":"dark")
        temp := Gui(,"Theme cycle")
        temp.AddText("","Label"),temp.AddEdit("w140","Text"),AHKThemeListBox(temp,"w120 r2",["One","Two"]),temp.AddButton("","OK")
        AHKThemeApply(temp),temp.Show("Hide"),temp.Destroy()
    }
    Sleep 50
    after := GuiResources()
    Check("GDI handles bounded",after<=before+8,true)
    AHKThemeSetMode("dark")
    ; Exercise the real themed prompt with native controls, no editing of
    ; the clipboard, hotkeys or real document. Programmatic cancel and OK.
    SetTimer AnswerInput.Bind(false), -100
    answer := AHKThemeInputBox("Cloze number","Theme fixture input","1",300)
    Check("themed input accepts",answer.Result,"OK")
    Check("themed input value",answer.Value,"3")
    SetTimer AnswerInput.Bind(true), -100
    answer := AHKThemeInputBox("Search","Theme fixture input","",300)
    Check("themed input cancellation",answer.Result,"Cancel")
    FileAppend(checks " appearance checks passed. GDI handles " before " -> " after ".`n","*")
} catch as err {
    FileAppend(err.Message "`n" err.Stack "`n","**")
    ExitApp 1
} finally {
    if IsObject(g)
        try g.Destroy()
}
ExitApp 0

AnswerInput(cancel) {
    title := "Theme fixture input ahk_class AutoHotkeyGUI ahk_pid " DllCall("GetCurrentProcessId","UInt")
    if !WinWait(title,,3)
        throw Error("Themed prompt did not open")
    if cancel
        ControlClick "Button2",title,,,, "NA"
    else {
        Check("native prompt default",ControlGetText("Edit1",title),"1")
        ControlSetText "3","Edit1",title
        ControlClick "Button1",title,,,, "NA"
    }
}

Check(label,actual,expected) {
    global checks
    if actual!=expected
        throw Error(label ": expected " expected ", got " actual)
    checks++
    FileAppend("PASS " label "`n","*")
}
ReportUnhandled(err,mode) {
    FileAppend(err.Message "`n" err.Stack "`n","**")
    ExitApp 1
}
CountClick(*) {
    global clickCount
    clickCount++
}
GuiResources() => DllCall("GetGuiResources","ptr",DllCall("GetCurrentProcess","ptr"),"uint",0,"uint")
CheckPaletteRegion(hwnd,label,rgb,region := unset) {
    bounds := Buffer(16,0)
    DllCall("GetClientRect","ptr",hwnd,"ptr",bounds)
    width := NumGet(bounds,8,"Int"),height := NumGet(bounds,12,"Int")
    dc := DllCall("gdi32\CreateCompatibleDC","ptr",0,"ptr")
    bmp := DllCall("gdi32\CreateBitmap","int",width,"int",height,"uint",1,"uint",32,"ptr",0,"ptr")
    old := DllCall("gdi32\SelectObject","ptr",dc,"ptr",bmp,"ptr")
    try {
        DllCall("FillRect","ptr",dc,"ptr",bounds,"ptr",AHKThemeBrush(0xFF00FF))
        SendMessage(0x318,dc,0xC,hwnd)
        if !IsSet(region)
            region := bounds
        left := Max(2,NumGet(region,0,"Int")+2),top := Max(2,NumGet(region,4,"Int")+2)
        right := Min(width-2,NumGet(region,8,"Int")-2),bottom := Min(height-2,NumGet(region,12,"Int")-2)
        color := AHKThemeRgb(rgb),matches := 0,readable := 0,ratios := Map()
        Loop Max(0,bottom-top) {
            y := top+A_Index-1
            Loop Max(0,right-left) {
                pixel := DllCall("gdi32\GetPixel","ptr",dc,"int",left+A_Index-1,"int",y,"uint")
                if pixel=color
                    matches++
                else if pixel!=0xFFFFFFFF && pixel!=AHKThemeRgb(0xFF00FF) {
                    if !ratios.Has(pixel)
                        ratios[pixel] := Luminance(pixel)>Luminance(color) && ContrastRatio(pixel,color)>=4.5
                    if ratios[pixel]
                        readable++
                }
            }
        }
        FileAppend(label " rendered " matches " palette background pixels and " readable " readable foreground pixels.`n","*")
        Check(label " dark background",matches>(right-left)*(bottom-top)*0.45,true)
        Check(label " readable text",readable>=8,true)
    } finally {
        DllCall("gdi32\SelectObject","ptr",dc,"ptr",old)
        DllCall("gdi32\DeleteObject","ptr",bmp),DllCall("gdi32\DeleteDC","ptr",dc)
    }
}
Luminance(color) => 0.2126*LinearChannel(color&0xFF)+0.7152*LinearChannel((color>>8)&0xFF)+0.0722*LinearChannel((color>>16)&0xFF)
LinearChannel(x) {
    x /= 255.0
    return x<=0.04045?x/12.92:((x+0.055)/1.055)**2.4
}
ContrastRatio(a,b) {
    a := Luminance(a),b := Luminance(b)
    return (Max(a,b)+0.05)/(Min(a,b)+0.05)
}
