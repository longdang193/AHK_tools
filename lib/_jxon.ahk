;;;; AHK v2 - https://github.com/TheArkive/JXON_ahk2
;MIT License
;Copyright (c) 2021 TheArkive
;Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:
;The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.
;THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
;
; originally posted by user coco on AutoHotkey.com
; https://github.com/cocobelgica/AutoHotkey-JSON

Jxon_Load(&src, args*) {
	key := "", is_key := false
	stack := [ tree := [] ]
	next := '"{[01234567890-tfn'
	pos := 0

	while ( (ch := SubStr(src, ++pos, 1)) != "" ) {
		if InStr(" `t`n`r", ch)
			continue
		if !InStr(next, ch, true) {
			testArr := StrSplit(SubStr(src, 1, pos), "`n")

			ln := testArr.Length
			col := pos - InStr(src, "`n",, -(StrLen(src)-pos+1))

			msg := Format("{}: line {} col {} (char {})"
			,   (next == "")      ? ["Extra data", ch := SubStr(src, pos)][1]
			  : (next == "'")     ? "Unterminated string starting at"
			  : (next == "\")     ? "Invalid \escape"
			  : (next == ":")     ? "Expecting ':' delimiter"
			  : (next == '"')     ? "Expecting object key enclosed in double quotes"
			  : (next == '"}')    ? "Expecting object key enclosed in double quotes or object closing '}'"
			  : (next == ",}")    ? "Expecting ',' delimiter or object closing '}'"
			  : (next == ",]")    ? "Expecting ',' delimiter or array closing ']'"
			  : [ "Expecting JSON value(string, number, [true, false, null], object or array)"
			    , ch := SubStr(src, pos, (SubStr(src, pos)~="[\]\},\s]|$")-1) ][1]
			, ln, col, pos)

			throw Error(msg, -1, ch)
		}

		obj := stack[1]
        is_array := (obj is Array)

		if i := InStr("{[", ch) { ; start new object / map?
			val := (i = 1) ? Map() : Array()	; ahk v2

			is_array ? obj.Push(val) : obj[key] := val
			stack.InsertAt(1,val)

			next := '"' ((is_key := (ch == "{")) ? "}" : "{[]0123456789-tfn")
		} else if InStr("}]", ch) {
			stack.RemoveAt(1)
            next := (stack[1]==tree) ? "" : (stack[1] is Array) ? ",]" : ",}"
		} else if InStr(",:", ch) {
			is_key := (!is_array && ch == ",")
			next := is_key ? '"' : '"{[0123456789-tfn'
		} else { ; string | number | true | false | null
			if (ch == '"') { ; string
				i := pos
				while i := InStr(src, '"',, i+1) {
					val := StrReplace(SubStr(src, pos+1, i-pos-1), "\\", "\u005C")
					if (SubStr(val, -1) != "\")
						break
				}
				if !i ? (pos--, next := "'") : 0
					continue

                ; Decode once from the original JSON string, including all Unicode
                ; escapes. Never re-interpret a literal backslash as an escape.
                val := Jxon_DecodeString(SubStr(src, pos+1, i-pos-1))
                pos := i ; update pos

				if is_key {
					key := val, next := ":"
					continue
				}
			} else { ; number | true | false | null
				val := SubStr(src, pos, i := RegExMatch(src, "[\]\},\s]|$",, pos)-pos)

                if IsInteger(val)
                    val += 0
                else if IsFloat(val)
                    val += 0
                else if (val == "true" || val == "false")
                    val := (val == "true")
                else if (val == "null")
                    val := ""
                else if is_key {
                    pos--, next := "#"
                    continue
                }

				pos += i-1
			}

			is_array ? obj.Push(val) : obj[key] := val
			next := obj == tree ? "" : is_array ? ",]" : ",}"
		}
	}

	return tree[1]
}


; JSON strings may escape any BMP scalar or a supplementary scalar as a
; UTF-16 surrogate pair. Reject malformed escapes instead of changing text.
Jxon_DecodeString(raw) {
    out := "", cursor := 1
    if RegExMatch(raw, "[\x00-\x1F]")
        throw Error("Unescaped control character in JSON string.")
    while p := InStr(raw, "\", true, cursor) {
        out .= SubStr(raw, cursor, p-cursor)
        escaped := SubStr(raw, p+1, 1)
        cursor := p+2
        switch escaped {
            case '"', "\", "/": out .= escaped
            case "b": out .= "`b"
            case "f": out .= "`f"
            case "n": out .= "`n"
            case "r": out .= "`r"
            case "t": out .= "`t"
            case "u":
                hex := SubStr(raw, cursor, 4)
                if !RegExMatch(hex, "i)^[0-9a-f]{4}$")
                    throw Error("Invalid JSON Unicode escape.")
                cp := Integer("0x" hex)
                cursor += 4
                if cp >= 0xD800 && cp <= 0xDBFF {
                    lowHex := SubStr(raw, cursor+2, 4)
                    if !(SubStr(raw, cursor, 2) == "\u") || !RegExMatch(lowHex, "i)^[0-9a-f]{4}$")
                        throw Error("Invalid JSON Unicode surrogate pair.")
                    low := Integer("0x" lowHex)
                    if low < 0xDC00 || low > 0xDFFF
                        throw Error("Invalid JSON Unicode surrogate pair.")
                    cp := 0x10000 + (cp-0xD800)*0x400 + low-0xDC00
                    cursor += 6
                } else if cp >= 0xDC00 && cp <= 0xDFFF {
                    throw Error("Unpaired JSON Unicode surrogate.")
                }
                if cp = 0
                    throw Error("JSON null character cannot be represented in a field.")
                out .= Chr(cp)
            default: throw Error("Invalid JSON string escape.")
        }
    }
    return out SubStr(raw, cursor)
}
