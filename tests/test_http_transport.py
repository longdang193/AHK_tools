"""Loopback-only fake server; never contacts or modifies Anki."""
import http.server
import json
import pathlib
import subprocess
import sys
import threading

ROOT = pathlib.Path(__file__).resolve().parents[1]
state = {"de_2": ""}
expected = "Sie hat eine <b>Persönlichkeit</b>."

class Handler(http.server.BaseHTTPRequestHandler):
    def do_POST(self):
        raw = self.rfile.read(int(self.headers["Content-Length"]))
        data = json.loads(raw.decode("utf-8"))
        action = data["action"]
        result = None
        error = None
        if data["version"] != 6:
            error = "Unexpected API version"
        elif action == "updateNoteFields":
            note = data["params"]["note"]
            if note != {"id": 101, "fields": {"de_2": expected}}:
                error = "Unexpected UTF-8 note payload"
            else:
                state.update(note["fields"])
        elif action == "notesInfo":
            result = [{"noteId": 101, "fields": {"de_2": {"value": state["de_2"]}}}]
        else:
            error = "Unexpected action"
        payload = json.dumps({"result": result, "error": error}, ensure_ascii=False).encode("utf-8")
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(payload)))
        self.end_headers()
        self.wfile.write(payload)

with http.server.ThreadingHTTPServer(("127.0.0.1", 0), Handler) as server:
    threading.Thread(target=server.serve_forever, daemon=True).start()
    try:
        proc = subprocess.run(
            [sys.argv[1], "/ErrorStdOut=UTF-8", str(ROOT / "tests" / "anki_fields_http.ahk"), str(server.server_port)],
            check=False, timeout=10, capture_output=True,
        )
        print(proc.stdout.decode("utf-8", errors="replace"))
        print(proc.stderr.decode("utf-8", errors="replace"))
        proc.check_returncode()
        assert state["de_2"] == expected
    finally:
        server.shutdown()
