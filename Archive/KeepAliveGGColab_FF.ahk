#Requires AutoHotkey v2.0
#SingleInstance Force
SetTitleMatchMode 2

KeepAlive(60000) ; every 60 seconds

KeepAlive(interval) {
    colabWin := "Colab ahk_class MozillaWindowClass"

    Loop {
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
            MsgBox "Colab Firefox window not found", "Halt", 16
            return
        }

        Sleep interval
    }
}
