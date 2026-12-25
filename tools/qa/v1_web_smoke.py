#!/usr/bin/env python3
"""Real browser candidate boot, user input & IndexedDB round-trip; not physical QA."""
import argparse
import json
import os
import threading
from functools import partial
from http.server import ThreadingHTTPServer
from pathlib import Path

from playwright.sync_api import sync_playwright
from qa_web_profile import Handler, inspect, sha


def run(web_dir, output, head):
    assert len(head) == 40
    output.mkdir(parents=True, exist_ok=True)
    server = ThreadingHTTPServer(("127.0.0.1", 0), partial(Handler, directory=str(web_dir)))
    threading.Thread(target=server.serve_forever, daemon=True).start()
    results = []
    try:
        with sync_playwright() as p:
            browser_options = {"executable_path": os.environ["CHROMIUM"]} if os.getenv("CHROMIUM") else {"channel": "chrome"}
            browser = p.chromium.launch(
                **browser_options, headless=True,
                args=["--no-sandbox", "--disable-dev-shm-usage", "--enable-unsafe-swiftshader",
                      "--use-gl=angle", "--use-angle=swiftshader"])
            for name, w, h, mobile in (("portrait", 390, 844, True), ("desktop", 1280, 960, False)):
                ctx = browser.new_context(viewport={"width": w, "height": h}, has_touch=mobile,
                                          is_mobile=mobile, device_scale_factor=1)
                page = ctx.new_page()
                errors = []
                page.on("pageerror", lambda e: errors.append(str(e)))
                page.on("console", lambda m: errors.append(m.text) if "SCRIPT ERROR" in m.text else None)
                url = f"http://127.0.0.1:{server.server_port}/index.html"

                def ready():
                    page.goto(url, wait_until="domcontentloaded")
                    page.wait_for_function("window.__MARICA_V1_GODOT_READY === true && window.__MARICA_V1_QA", timeout=90000)
                    page.wait_for_timeout(400)

                def click(label):
                    page.wait_for_function("(label) => !!window.__MARICA_V1_QA.controls[label]", arg=label)
                    x, y = page.evaluate("(label) => window.__MARICA_V1_QA.controls[label]", label)
                    assert 0 < x < 1 and 0 < y < 1, (label, x, y)
                    if mobile:
                        page.touchscreen.tap(x * w, y * h)
                    else:
                        page.mouse.click(x * w, y * h)

                def capture(suffix):
                    path = output / f"{name}-{suffix}.png"
                    page.screenshot(path=str(path))
                    return {"file": path.name, "sha256": sha(path), "sample_colors": inspect(path, w, h)}

                ready()
                page.wait_for_function("window.__MARICA_V1_QA.active === 1")
                first = capture("start")
                click("Cultivos")
                page.wait_for_function("window.__MARICA_V1_QA.tab === 1")
                click("Plantar")
                page.wait_for_function("window.__MARICA_V1_QA.plots === 1")
                second = capture("planted")
                click("Cidade")
                page.wait_for_function("window.__MARICA_V1_QA.tab === 3")
                click("Adotar Galinha · 25 Coins")
                page.wait_for_function("window.__MARICA_V1_QA.active === 2 && window.__MARICA_V1_QA.coins === 55")
                # Godot Web asynchronous filesystem synchronization.
                page.wait_for_timeout(2200)
                ready()
                page.wait_for_function("window.__MARICA_V1_QA.active === 2 && window.__MARICA_V1_QA.plots === 1 && window.__MARICA_V1_QA.coins === 55")
                third = capture("reloaded")
                assert not errors, errors
                results.append({"viewport": [w, h], "emulated_touch": mobile, "physical_device": False,
                                "plant_adopt_reload": "PASS", "screenshots": [first, second, third]})
                ctx.close()
            browser.close()
    finally:
        server.shutdown()
        server.server_close()
    (output / "manifest.json").write_text(json.dumps({
        "head_sha": head, "godot": "4.7.2-stable", "cases": results,
        "physical_device_tested": False, "artist_runtime_approved": False,
        "export": {path.name: sha(path) for path in web_dir.iterdir() if path.is_file()}
    }, indent=2) + "\n")
    print(f"MARICA_V1_WEB_SMOKE_PASS head={head} cases={len(results)}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--web-dir", required=True, type=Path)
    parser.add_argument("--output", required=True, type=Path)
    parser.add_argument("--head-sha", required=True)
    args = parser.parse_args()
    run(args.web_dir, args.output, args.head_sha)
