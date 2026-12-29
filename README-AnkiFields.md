# Fill current Anki note from selected text

Run **AnkiFields.ahk** with AutoHotkey v2 and keep Anki Desktop open with
AnkiConnect installed (the existing local endpoint at 127.0.0.1:8765).
This is a separate script and does not change the existing Tools.ahk
hotkeys. It does not use or require an AI provider.

1. Open a saved note in Anki's reviewer or select exactly one note in Browse.
   If a Browser selection and the reviewer disagree, close Browse or stop
   reviewing first. Save any edits before using this tool.
2. Select one numbered structured block, or just its available sections, in
   your browser, chat, or other app.
3. Press **Win + Shift + N**. The script captures the selection and restores
   your previous clipboard contents.
4. Review the current note ID, note type, first field, and all proposed
   values. Empty fields are checked; existing nonempty fields are unchecked.
   Explicitly check any existing field you want to replace.
5. Click **Fill selected fields**. The script checks the current note and
   old field values again, updates only checked fields, and reads them back.

The note type must contain the captured destination fields. No fields, notes,
cards, tags, or media are created. There is no assumption about field
order, deck, or note type. An unsaved Add Cards note is not supported.
Read-back verification compares the complete saved HTML and text, decoding
all JSON Unicode escapes (including em dashes and emoji) and accepting only
Anki's normal NFC Unicode composition. A real content or markup mismatch
still reports the affected field and never retries a write. If Anki reports
an uncertain write or the note changes, inspect the note before running the
script again.

## Expected selection

    [Meaning 1] die Persönlichkeit = personality / character
    [Example for Meaning 1] Sie hat eine sehr offene und herzliche Persönlichkeit. (She has a very open and warm personality.)
    [Note for Meaning 1] Neutral register. Unlike English personality, it is often used with a positive evaluative tone (Persönlichkeit haben).
    Related word: die Person = person. Die Person names a human being, while die Persönlichkeit focuses on their inner traits.

| Selected section | Existing field |
| --- | --- |
| Meaning (without label) | meaning |
| Original example, target expression in bold | de_1 |
| Final parenthetical translation, without enclosing parentheses | en_1 |
| Note (without label) | think |
| Related word (without label) | see_also |

The destinations are fixed regardless of the source heading number; e.g.,
`[Meaning 2]` or `[Meaning 37]` both fill `meaning`. All numbered headings in
one selection must refer to the same meaning. A note, related word, or example
can be omitted; an example may omit its final parenthetical translation.
Only nonempty captured fields appear in preview and can be updated. Missing
sections never clear existing values. Unbalanced example parentheses are
rejected so incomplete translations are not written.
The parser preserves the original example and translation. Formatted selections use the Windows HTML clipboard when it matches the copied text. Bold, italic, and inline-code spans (including inflections, multiword phrases, and nested styles) are preserved; other source markup is not imported. When HTML is unavailable or cannot be aligned, explicit Markdown
bold/italic and paired backticks are converted to safe Anki HTML. Otherwise, a matching lexical
target (with common German noun articles removed) is bolded, and the explanatory
terms are italicized where identifiable. If a target is inflected or split
across the sentence, use explicit Markdown emphasis for those portions; the
tool does not invent a grammatical analysis. Other markup is escaped.

## Tests

Run on Windows:

    AutoHotkey64.exe /ErrorStdOut=UTF-8 tests\anki_fields_test.ahk
    AutoHotkey64.exe /ErrorStdOut=UTF-8 tests\anki_fields_rich_test.ahk
    AutoHotkey64.exe /ErrorStdOut=UTF-8 tests\anki_fields_ui_test.ahk
    AutoHotkey64.exe /ErrorStdOut=UTF-8 tests\anki_fields_ui_test.ahk --partial
    AutoHotkey64.exe /Validate /ErrorStdOut=UTF-8 AnkiFields.ahk
    python tests\test_http_transport.py "C:\Program Files\AutoHotkey\v2\AutoHotkey64.exe"

The tests use only synthetic notes and a fake AnkiConnect client. No real
collection is modified. The supplied German example, escaped markup,
malformed selections, note identity ambiguity, stale note detection, field
mapping and preservation of nonselected fields are covered.

The UI test opens the real preview without taking foreground focus, with
synthetic data, and checks cancellation. The partial case verifies omitted
fields never appear as writable choices.
For an interactive smoke test on an available desktop, append `--capture` to
its command. That mode briefly opens a synthetic foreground selection, invokes the same
capture handler with an alternate hotkey, verifies the preview and cancels.
All requests are mocked; it cannot change real Anki notes.

To exercise the same HTTP read-back against the locally installed Anki
backend, use the optional `--anki-packages` argument with the Anki installation's
`app_packages` directory. This creates a temporary, disposable collection,
not the user's collection. The fixture verifies exactly one update to `meaning` and `de_1`, leaving the
uncaptured translation untouched. It also checks
an escaped em dash, emoji, a literal Unicode escape, bold markup and a
decomposed German umlaut, which Anki stores in composed NFC form.

The rich-text test includes the erlangen example, exact bold/italic spans, UTF-8 CF_HTML byte offsets, and safe plain fallback. Append `--clipboard` to exercise native Windows clipboard retrieval with a synthetic selection; all prior clipboard formats are restored. No real notes are modified.
