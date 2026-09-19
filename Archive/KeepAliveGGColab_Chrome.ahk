#Requires AutoHotkey v2.0
#SingleInstance Force
SetTitleMatchMode 2

ib := InputBox("Enter how many minutes to run:", "Keep Alive Timer", , , 300, 150)
if (ib.Result != "OK" || ib.Value <= 0) {
    MsgBox "Invalid time entered. Script exit.", "Error", 16
    ExitApp
}

runDuration := ib.Value * 60 * 1000 ; minutes -> ms
startTime := A_TickCount

KeepAlive(60000) ; every 60 seconds

KeepAlive(interval) {
    global startTime, runDuration
    colabWin := "Colab ahk_class Chrome_WidgetWin_1"

    Loop {
        if (A_TickCount - startTime >= runDuration) {
            MsgBox "KeepAlive finished after " runDuration " ms.", "Done", 64
            ExitApp
        }

        Sleep 3000

        if (hwnd := WinExist(colabWin)) {
            WinActivate hwnd
            WinMaximize hwnd
            Sleep 1500

            Click 1200, 400
            Sleep 300
            Send "{WheelDown 10}"
            Sleep 300
            Send "{WheelUp 5}"
            Sleep 300
            Send "{PgDn}"
            Sleep 300
            Send "{PgUp}"
        } else {
            MsgBox "Colab Chrome window not found", "Halt", 16
            ExitApp
        }

        Sleep interval
    }
}
