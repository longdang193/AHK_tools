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
expected = "fu\u0308r <b>Wort</b> \u2014 \U0001f600 literal \\u2014"
normalized = unicodedata.normalize("NFC", expected)
state = {"de_2": "", "writes": 0}
collection = None
native_id = None


def save(value):
    if collection is None:
        state["de_2"] = unicodedata.normalize("NFC", value)
    else:
        note = collection.get_note(native_id)
        note["Back"] = value
        collection.update_note(note)


def read():
    if collection is None:
        return state["de_2"]
    return collection.get_note(native_id)["Back"]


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
            if note != {"id": 101, "fields": {"de_2": expected}}:
                error = "Unexpected UTF-8 note payload"
            else:
                save(note["fields"]["de_2"])
                state["writes"] += 1
        elif action == "notesInfo":
            result = [{"noteId": 101, "modelName": "Fixture", "fields": {"de_2": {"value": read(), "order": 0}}}]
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
                assert read() == normalized
                assert state["writes"] == 1
                print("PASS: one verified write; " + ("native Anki scratch backend" if collection else "mock NFC backend"))
            finally:
                if proc.poll() is None:
                    proc.kill()
                    proc.wait()
    finally:
        if collection:
            collection.close()
