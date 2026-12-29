"""Loopback fixture; optionally exercise the installed Anki backend in a temporary collection."""
import argparse
import http.server
import json
import pathlib
import subprocess
import sys
import tempfile
import threading
import unicodedata

ROOT = pathlib.Path(__file__).resolve().parents[1]
parser = argparse.ArgumentParser()
parser.add_argument("ahk")
parser.add_argument("--anki-packages", type=pathlib.Path)
args = parser.parse_args()
expected = "fu\u0308r <b>Wort</b> \u2014 \U0001f600 literal \\u2014 <code>künstlerisch</code>"
normalized = unicodedata.normalize("NFC", expected)
expected_meaning = "erfassen = to record, register, or collect (data, facts, or items)"
state = {"meaning": "Synthetic fixture", "de_1": "", "en_1": "Existing translation", "writes": 0}
collection = None
native_id = None


def save(fields):
    if collection is None:
        state["meaning"] = fields["meaning"]
        state["de_1"] = unicodedata.normalize("NFC", fields["de_1"])
    else:
        note = collection.get_note(native_id)
        note["Front"] = fields["meaning"]
        note["Back"] = fields["de_1"]
        collection.update_note(note)


def read():
    if collection is None:
        return state["meaning"], state["de_1"]
    note = collection.get_note(native_id)
    return note["Front"], note["Back"]


class Handler(http.server.BaseHTTPRequestHandler):
    def do_POST(self):
        raw = self.rfile.read(int(self.headers["Content-Length"]))
        data = json.loads(raw.decode("utf-8"))
        action = data["action"]
        result = None
        error = None
        if data["version"] != 6:
            error = "Unexpected API version"
        elif action == "guiSelectedNotes":
            result = [101]
        elif action == "guiReviewActive":
            result = False
        elif action == "updateNoteFields":
            note = data["params"]["note"]
            if note != {"id": 101, "fields": {"meaning": expected_meaning, "de_1": expected}}:
                error = "Unexpected UTF-8 note payload"
            else:
                save(note["fields"])
                state["writes"] += 1
        elif action == "notesInfo":
            meaning, example = read()
            result = [{"noteId": 101, "modelName": "Fixture", "fields": {
                "meaning": {"value": meaning, "order": 0},
                "de_1": {"value": example, "order": 1},
                "en_1": {"value": state["en_1"], "order": 2},
            }}]
        else:
            error = "Unexpected action"
        # Installed AnkiConnect sends non-ASCII as \uXXXX, including surrogate pairs.
        payload = json.dumps({"result": result, "error": error}, ensure_ascii=True).encode("utf-8")
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(payload)))
        self.end_headers()
        self.wfile.write(payload)


with tempfile.TemporaryDirectory(prefix="anki-fields-transport-") as temp:
    if args.anki_packages:
        sys.path.insert(0, str(args.anki_packages))
        from anki.collection import Collection
        collection = Collection(str(pathlib.Path(temp) / "synthetic.anki2"))
        note = collection.new_note(collection.models.by_name("Basic"))
        note["Front"] = "Synthetic field verification fixture"
        note["Back"] = ""
        collection.add_note(note, 1)
        native_id = note.id
    try:
        with http.server.HTTPServer(("127.0.0.1", 0), Handler) as server:
            # Keep all native Anki backend work on the opening thread.
            proc = subprocess.Popen([args.ahk, "/ErrorStdOut=UTF-8", str(ROOT / "tests" / "anki_fields_http.ahk"), str(server.server_port)], stdout=subprocess.PIPE, stderr=subprocess.PIPE)
            server.timeout = 0.1
            import time
            deadline = time.monotonic() + 15
            try:
                while proc.poll() is None and time.monotonic() < deadline:
                    server.handle_request()
                if proc.poll() is None:
                    proc.kill()
                    raise RuntimeError("AHK transport timed out")
                stdout, stderr = proc.communicate()
                print(stdout.decode("utf-8", errors="replace"))
                print(stderr.decode("utf-8", errors="replace"))
                if proc.returncode:
                    raise RuntimeError(f"AHK transport failed ({proc.returncode})")
                assert read() == (expected_meaning, normalized)
                assert state["en_1"] == "Existing translation"
                assert state["writes"] == 1
                print("PASS: one verified write; " + ("native Anki scratch backend" if collection else "mock NFC backend"))
            finally:
                if proc.poll() is None:
                    proc.kill()
                    proc.wait()
    finally:
        if collection:
            collection.close()
