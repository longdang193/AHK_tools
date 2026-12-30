# Numbered Langcloze authoring (preview)

This shortcut requires matching numbered-marker support in the Anki templates.
Do not install this version until the corresponding Anki Scripts update is ready.

- **Win + Shift + Z:** select text, then enter its cloze index (1, 2, 3,
  etc.; default 1). Enter confirms; Escape cancels. Selecting the smaller text
  inside an existing numbered cloze and choosing 2 nests it. You can also
  select a phrase containing complete numbered clozes and wrap it as a parent.
- **Win + Ctrl + Shift + Z:** original flat c1 syntax, unchanged.

Example:

INSTART-c1::avoid INSTART-c2::duration-based::c2-INEND timers::c1-INEND

The current five reversed Langcloze templates support indices 1 through 5.
Other indices need a corresponding card. Existing old-marker notes are not
migrated or rewritten. Do not mix the two marker grammars inside a nested
cloze; use the numbered format for both levels.

The tool rejects complete unmatched or mismatched numbered markers inside the
selection. It cannot inspect off-selection editor text through the clipboard,
so select the phrase itself or the full pair of markers, not part of a marker.
Nothing is inserted if the prompt is cancelled or the selection changes.
