#!/usr/bin/env python3
"""Take the README screenshots of the documentation site.

Usage:
    .venv/bin/pip install playwright && .venv/bin/python -m playwright install chromium
    .venv/bin/python tools/screenshots.py [BASE_URL] [OUT_DIR]

BASE_URL  the docs site, default https://nanosonde.github.io/dmz-isolator/
          (or a local `mkdocs serve`: http://127.0.0.1:8000/dmz-isolator/)
OUT_DIR   default .github/assets

Writes 1920x900 PNGs at 125 % zoom:
    docs-home.png       home page, light mode
    docs-setup-cli.png  setup step 3.2, dark mode, CLI tab selected
"""
import sys
from pathlib import Path

from playwright.sync_api import sync_playwright

BASE = sys.argv[1] if len(sys.argv) > 1 else "https://nanosonde.github.io/dmz-isolator/"
OUT = Path(sys.argv[2] if len(sys.argv) > 2 else Path(__file__).resolve().parent.parent / ".github/assets")
if not BASE.endswith("/"):
    BASE += "/"

# 1536x720 CSS pixels at 1.25 = 1920x900 image pixels
VIEW = {"viewport": {"width": 1536, "height": 720}, "device_scale_factor": 1.25}


def home(browser):
    page = browser.new_page(**VIEW, color_scheme="light")
    page.goto(BASE, wait_until="networkidle")
    page.wait_for_timeout(1500)  # fonts and the repo widget
    page.screenshot(path=OUT / "docs-home.png")


def setup_cli(browser):
    page = browser.new_page(**VIEW, color_scheme="dark")
    page.goto(BASE + "setup/03-router/", wait_until="networkidle")
    # Linked content tabs: one click switches every tab on the page to CLI
    page.locator(".tabbed-labels label", has_text="CLI").first.click()
    page.wait_for_timeout(500)
    # Put the step 3.2 heading just below the header bar
    heading = page.locator("h2", has_text="Devices: VLAN for the VM")
    heading.evaluate("e => window.scrollTo(0, e.getBoundingClientRect().top + window.scrollY - 75)")
    page.wait_for_timeout(1500)
    page.screenshot(path=OUT / "docs-setup-cli.png")


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    with sync_playwright() as p:
        browser = p.chromium.launch()
        home(browser)
        setup_cli(browser)
        browser.close()
    print(f"wrote {OUT / 'docs-home.png'} and {OUT / 'docs-setup-cli.png'} from {BASE}")


if __name__ == "__main__":
    main()
