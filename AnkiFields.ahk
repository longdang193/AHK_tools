#Requires AutoHotkey v2.0
#Include lib\anki_fields_ui.ahk
#SingleInstance Force
SendMode "Input"

; Win+Shift+N: capture selected AI response, preview, then fill current note.
#+n::AnkiFieldsCapture()
