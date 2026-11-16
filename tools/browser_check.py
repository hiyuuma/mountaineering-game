#!/usr/bin/env python3
"""Offline Chromium acceptance probe using CDP pipes (no server or open port).

The sandbox prohibits bind(), so Fetch interception serves the already-exported
bytes at a private synthetic HTTPS origin. This checks a real browser, WebGL and
IndexedDB, but is not a substitute for the reviewer's itch.io/browser gate.
"""
import base64
import json
import mimetypes
import os
from pathlib import Path
import queue
import subprocess
import sys
import threading
import time
from urllib.parse import unquote, urlparse

from run_checks import ROOT, REPORT, environment

CHROME = Path("/home/hatch/.cache/ms-playwright/chromium-1254/chrome-linux64/chrome")
ORIGIN = "https://mountaineering.local.test"

class Browser:
    def __init__(self):
        self.events = []
        self.responses = {}
        self.incoming = queue.Queue()
        self.ident = 0
        self.session = None
        self.served = []
        self.blocked = []
        self.stderr = (REPORT / "chromium.log").open("w")
        flags = [str(CHROME), "--headless=new", "--no-sandbox", "--no-zygote", "--disable-gpu-sandbox", "--disable-crashpad-for-testing", "--disable-breakpad", "--disable-dev-shm-usage", "--disable-background-networking", "--disable-component-update", "--disable-default-apps", "--disable-sync", "--metrics-recording-only", "--no-first-run", "--no-default-browser-check", "--password-store=basic", "--remote-debugging-pipe", "--use-angle=swiftshader", "--enable-unsafe-swiftshader", "--no-process-singleton", "--window-size=1280,720", f"--user-data-dir={ROOT / '.runtime/chromium-profile'}", "about:blank"]
        # Chrome's pipe protocol uses FDs 3/4; the shell only duplicates our
        # anonymous stdin/stdout pipes. No workspace data is sent externally.
        self.process = subprocess.Popen(["bash", "-c", 'exec 3<&0 4>&1; exec "$@"', "cdp", *flags], cwd=ROOT, env=environment(), stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=self.stderr)
        self.reader = threading.Thread(target=self._read, daemon=True)
        self.reader.start()

    def _read(self):
        buffer = b""
        while True:
            chunk = os.read(self.process.stdout.fileno(), 65536)
            if not chunk:
                self.incoming.put(None)
                return
            buffer += chunk
            while b"\0" in buffer:
                message, buffer = buffer.split(b"\0", 1)
                if message:
                    try:
                        self.incoming.put(json.loads(message))
                    except json.JSONDecodeError:
                        self.events.append({"unparsed_stdout": message[:200].decode(errors="replace")})

    def send(self, method, params=None, session=True):
        self.ident += 1
        message = {"id": self.ident, "method": method, "params": params or {}}
        if session and self.session:
            message["sessionId"] = self.session
        self.process.stdin.write(json.dumps(message).encode() + b"\0")
        self.process.stdin.flush()
        return self.ident

    def pump(self, timeout=1):
        try:
            message = self.incoming.get(timeout=timeout)
        except queue.Empty:
            if self.process.poll() is not None:
                raise RuntimeError(f"Chromium exited with {self.process.returncode}; see chromium.log")
            return
        if message is None:
            raise RuntimeError(f"Chromium pipe closed; exit={self.process.poll()}; see chromium.log")
        if "id" in message:
            self.responses[message["id"]] = message
        elif message.get("method") == "Fetch.requestPaused":
            self.serve(message)
        else:
            self.events.append(message)

    def call(self, method, params=None, timeout=30, session=True):
        ident = self.send(method, params, session)
        deadline = time.monotonic() + timeout
        while ident not in self.responses:
            if time.monotonic() > deadline:
                raise TimeoutError(method)
            self.pump(min(0.25, deadline - time.monotonic()))
        response = self.responses.pop(ident)
        if "error" in response:
            raise RuntimeError(f"{method}: {response['error']}")
        return response.get("result", {})

    def serve(self, event):
        params = event["params"]
        request_url = params["request"]["url"]
        parsed = urlparse(request_url)
        if not request_url.startswith(ORIGIN + "/"):
            self.blocked.append(request_url)
            self.send("Fetch.failRequest", {"requestId": params["requestId"], "errorReason": "BlockedByClient"})
            return
        relative = unquote(parsed.path).lstrip("/") or "index.html"
        asset = (ROOT / "build/web" / relative).resolve()
        if not asset.is_relative_to(ROOT / "build/web") or not asset.is_file():
            payload, code, mime = b"Not found", 404, "text/plain"
        else:
            payload, code = asset.read_bytes(), 200
            mime = "application/wasm" if asset.suffix == ".wasm" else mimetypes.guess_type(asset.name)[0] or "application/octet-stream"
            self.served.append({"path": relative, "bytes": len(payload)})
        self.send("Fetch.fulfillRequest", {"requestId": params["requestId"], "responseCode": code, "responseHeaders": [{"name": "Content-Type", "value": mime}, {"name": "Cache-Control", "value": "no-store"}], "body": base64.b64encode(payload).decode()})

    def evaluate(self, expression, await_promise=False):
        result = self.call("Runtime.evaluate", {"expression": expression, "awaitPromise": await_promise, "returnByValue": True}, timeout=30)
        if "exceptionDetails" in result:
            raise RuntimeError(result["exceptionDetails"])
        return result.get("result", {}).get("value")

    def settle(self, seconds=1):
        deadline = time.monotonic() + seconds
        while time.monotonic() < deadline:
            self.pump(min(0.1, deadline - time.monotonic()))

    def screenshot(self, name):
        result = self.call("Page.captureScreenshot", {"format": "png", "captureBeyondViewport": False})
        (REPORT / name).write_bytes(base64.b64decode(result["data"]))

    def click(self, x, y):
        self.call("Input.dispatchMouseEvent", {"type": "mouseMoved", "x": x, "y": y})
        self.call("Input.dispatchMouseEvent", {"type": "mousePressed", "x": x, "y": y, "button": "left", "clickCount": 1})
        self.call("Input.dispatchMouseEvent", {"type": "mouseReleased", "x": x, "y": y, "button": "left", "clickCount": 1})
        self.settle(0.4)

    def wait_game(self, seconds=60):
        deadline = time.monotonic() + seconds
        while time.monotonic() < deadline:
            self.settle(0.2)
            if self.evaluate("document.readyState === 'complete' && (!document.getElementById('status') || getComputedStyle(document.getElementById('status')).display === 'none')"):
                self.settle(0.5)
                return
            if self.evaluate("document.getElementById('status-notice')?.innerText || ''"):
                raise RuntimeError(self.evaluate("document.getElementById('status-notice').innerText"))
        raise TimeoutError("Godot Web startup")

    def close(self):
        if self.process.poll() is None:
            try:
                self.send("Browser.close", session=False)
                self.process.wait(timeout=5)
            except (OSError, subprocess.TimeoutExpired):
                self.process.terminate()
                self.process.wait(timeout=5)
        self.stderr.close()

def main():
    report = {"method": "Chromium CDP over anonymous pipes; exported files fulfilled locally at a synthetic HTTPS origin", "origin": ORIGIN, "no_public_deployment": True, "reviewer_browser_gate_pending": True, "passed": False}
    browser = None
    try:
        browser = Browser()
        report["version"] = browser.call("Browser.getVersion", session=False)
        target = browser.call("Target.createTarget", {"url": "about:blank"}, session=False)["targetId"]
        browser.session = browser.call("Target.attachToTarget", {"targetId": target, "flatten": True}, session=False)["sessionId"]
        for method in ["Page.enable", "Runtime.enable"]:
            browser.call(method)
        browser.call("Emulation.setDeviceMetricsOverride", {"width": 1280, "height": 720, "deviceScaleFactor": 1, "mobile": False})
        browser.call("Fetch.enable", {"patterns": [{"urlPattern": "*", "requestStage": "Request"}]})
        browser.call("Storage.clearDataForOrigin", {"origin": ORIGIN, "storageTypes": "all"})
        browser.call("Page.navigate", {"url": ORIGIN + "/index.html"})
        browser.wait_game()
        report["startup"] = True
        report["features"] = browser.evaluate("({secureContext: isSecureContext, indexedDB: !!window.indexedDB, webAssembly: !!window.WebAssembly, width:innerWidth, height:innerHeight})")
        browser.screenshot("web-01-title.png")
        # Coordinates come from the actual Godot layout at 1280x720, not DOM
        # guesses: the game intentionally renders its UI inside a canvas.
        layout = json.loads((REPORT / "screenshots.json").read_text())["captures"]
        def click_button(screen, key):
            rect = layout[screen]["buttons"][key]
            browser.click(rect["x"] + rect["width"] / 2, rect["y"] + rect["height"] / 2)
        click_button("01-title", "new")
        browser.screenshot("web-02-mountains.png")
        click_button("02-mountains", "mountain_fuji")
        browser.screenshot("web-03-preparation.png")
        click_button("03-preparation", "depart")
        browser.settle(12)
        browser.screenshot("web-04-expedition.png")
        report["indexeddb_databases_before_reload"] = browser.evaluate("indexedDB.databases()", True)
        # Query the browser's actual IndexedDB contents via the browser protocol.
        browser.call("IndexedDB.enable")
        names = browser.call("IndexedDB.requestDatabaseNames", {"securityOrigin": ORIGIN})["databaseNames"]
        report["database_names"] = names
        report["databases"] = []
        for name in names:
            detail = browser.call("IndexedDB.requestDatabase", {"securityOrigin": ORIGIN, "databaseName": name})
            report["databases"].append(detail)
            for store in detail.get("databaseWithObjectStores", {}).get("objectStores", []):
                content = browser.call("IndexedDB.requestData", {"securityOrigin": ORIGIN, "databaseName": name, "objectStoreName": store["name"], "indexName": "", "skipCount": 0, "pageSize": 100})
                report.setdefault("stored_entries", []).append({"database": name, "store": store["name"], "data": content})
        browser.call("Page.reload", {"ignoreCache": True})
        browser.wait_game()
        browser.screenshot("web-05-reloaded-title.png")
        click_button("01-title-with-save", "continue")
        browser.settle(1)
        browser.screenshot("web-06-continued.png")
        report["reload_and_continue_clicked"] = True
        report["passed"] = bool(names)
    except Exception as exc:
        report["error"] = f"{type(exc).__name__}: {exc}"
    finally:
        if browser:
            report["served_assets"] = browser.served
            report["blocked_requests"] = browser.blocked
            report["console_events"] = [event for event in browser.events if event.get("method") in ["Runtime.consoleAPICalled", "Runtime.exceptionThrown"]]
            browser.close()
        (REPORT / "browser-check.json").write_text(json.dumps(report, indent=2, ensure_ascii=False))
    print(json.dumps({key: report[key] for key in ["passed", "startup", "error"] if key in report}, ensure_ascii=False), flush=True)
    return 0 if report["passed"] else 1

if __name__ == "__main__":
    sys.exit(main())
