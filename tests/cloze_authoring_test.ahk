#Requires AutoHotkey v2.0
#Include ..\lib\cloze_authoring.ahk
count := 0
try {
    Check(ClozeWrapNumbered("avoid timers") == "INSTART-c1::avoid timers::c1-INEND", "default c1")
    Check(ClozeWrapNumbered("Dauer", "2") == "INSTART-c2::Dauer::c2-INEND", "explicit c2")
    Check(ClozeWrapNumbered("test", " 3 ") == "INSTART-c3::test::c3-INEND", "trim index")
    Check(ClozeWrapNumbered("test", "12") == "INSTART-c12::test::c12-INEND", "higher index")
    inner := ClozeWrapNumbered("duration-based", "2")
    expected := "INSTART-c1::avoid INSTART-c2::duration-based::c2-INEND timers::c1-INEND"
    Check(ClozeWrapNumbered("avoid " inner " timers") == expected, "wrap complete inner cloze")
    outer := ClozeWrapNumbered("avoid duration-based timers")
    Check(StrReplace(outer, "duration-based", inner) == expected, "wrap plain selection inside outer cloze")
    Check(ClozeWrapNumbered(expected, "3") == "INSTART-c3::" expected "::c3-INEND", "three levels")
    Check(ClozeWrapNumbered(inner " and " ClozeWrapNumbered("timer", "4")) == "INSTART-c1::" inner " and INSTART-c4::timer::c4-INEND::c1-INEND", "balanced siblings")
    Check(ClozeWrapNumbered("foo " ClozeWrapNumbered("bar")) == "INSTART-c1::foo INSTART-c1::bar::c1-INEND::c1-INEND", "same number pairs")
    sample := "  <b>Persönlichkeit</b>`r`nÜber die Größe – 你好  "
    Check(ClozeWrapNumbered(sample, "5") == "INSTART-c5::" sample "::c5-INEND", "exact whitespace Unicode and markup")
    for value in ["", " ", "0", "01", "-1", "1.5", "1e2", "abc", "1 2"]
        Reject(() => ClozeWrapNumbered("test", value), "invalid index " value)
    Reject(() => ClozeWrapNumbered("  "), "empty selection")
    Reject(() => ClozeWrapNumbered("INSTART-c1::avoid " inner), "unclosed outer marker")
    Reject(() => ClozeWrapNumbered("duration-based::c2-INEND timers"), "crossing close marker")
    Reject(() => ClozeWrapNumbered("INSTART-c2::duration-based::c1-INEND"), "mismatch")
    Reject(() => ClozeWrapNumbered("INSTART-c1::a INSTART-c2::b::c1-INEND c::c2-INEND"), "overlapping instead of nested")
    Reject(() => ClozeWrapNumbered("INSTART-c2"), "partial start token")
    Reject(() => ClozeWrapNumbered("c2-INEND timers"), "partial end token")
    Reject(() => ClozeWrapNumbered("INSTARTc1::old::INEND"), "do not mix legacy INSTART")
    Reject(() => ClozeWrapNumbered("((c1::old))"), "do not mix legacy paren")
    Reject(() => ClozeWrapNumbered("|(c1::old|)"), "do not mix legacy pipe")
    Check(ClozeWrapNumbered("ordinary (quoted) text::literal") == "INSTART-c1::ordinary (quoted) text::literal::c1-INEND", "ordinary punctuation")
    FileAppend count " numbered cloze checks passed." "`n", "*"
    ExitApp 0
} catch Error as err {
    FileAppend err.Message " (" err.Line ")" "`n", "**"
    ExitApp 1
}
Check(ok, message) {
    global count
    if !ok
        throw Error(message)
    count++
}
Reject(fn, message) {
    try fn()
    catch ValueError {
        Check(true, message)
        return
    }
    throw Error("Expected refusal: " message)
}
