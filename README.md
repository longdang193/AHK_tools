# AHK Tools

The active AutoHotkey v2 scripts provide shortcuts for prompts, notes, job applications, Anki fields and cloze authoring.

## Appearance

All custom windows follow the Windows app appearance by default. Dark mode uses the same palette as Windows AI Tools, including readable table-like prompt lists, tabs, checkboxes, selected items and hover states. High-contrast Windows settings override the theme. Standard operating-system error dialogs retain their native appearance.

- `Tools.ahk`: Quick Note, Obsidian Search, numbered cloze prompt.
- `PromptRegistry.ahk` and `Skills.ahk`: prompt pickers.
- `JobCV.ahk`: job and CV dialog.
- `AnkiFields.ahk`: note field preview.

Keep `lib/Appearance.ahk` alongside the other libraries when installing scripts. No dependencies or settings migration are required. Follow Windows Settings → Personalization → Colors to change the default appearance. To override for scripts launched from a PowerShell session, set `$env:AHK_TOOLS_THEME = 'dark'` (or `'light'`, `'system'`) before launching the script. Existing system-mode windows respond to Windows theme changes.

## Checks

The Windows CI workflow syntax-checks active scripts, runs deterministic parsing and native appearance fixtures, and exercises the existing Anki field preview without writing to a real Anki collection. The interactive cloze selection test remains available for a Windows desktop.
