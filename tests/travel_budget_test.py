"""Browser checks for the travel budget calculator on travel.html (no database needed).

Serve the repo:  python -m http.server 8000 --bind 127.0.0.1
Run (with Playwright for Python and the installed Chrome):
    python tests/travel_budget_test.py http://127.0.0.1:8000
Passes when it prints N/N passed and exits 0.
"""
import sys
from playwright.sync_api import sync_playwright

BASE = sys.argv[1]
results = []


def check(name, ok, detail=""):
    results.append(bool(ok))
    print(("PASS " if ok else "FAIL ") + name + (f"  [{detail}]" if detail else ""))


def shown(page):
    ids = ["b-total", "b-pair", "b-hotel", "b-airfare", "b-dining", "b-transport", "b-leisure", "b-monthly"]
    return {i: page.text_content(f"#{i}") for i in ids}


with sync_playwright() as p:
    browser = p.chromium.launch(channel="chrome", headless=True)
    page = browser.new_page(viewport={"width": 1280, "height": 900})
    errors = []
    page.on("pageerror", lambda e: errors.append(str(e)))
    page.goto(f"{BASE}/travel.html")
    page.wait_for_load_state("networkidle")

    # Defaults match the planning calculator: Dallas, Terra, sharing, 5 nights, comfortable
    page.check("input[name=room][value=habitat]")   # change something, then come back, so the script ran
    page.check("input[name=room][value=terra]")
    s = shown(page)
    check("default scenario matches the planning numbers",
          s == {"b-total": "$1,653", "b-pair": "$3,306", "b-hotel": "$543", "b-airfare": "$450",
                "b-dining": "$360", "b-transport": "$100", "b-leisure": "$200", "b-monthly": "$184"}, s)
    check("two-guest total shown when sharing", page.is_visible("#b-pair"))

    # Own room, Houston, Habitat, 3 nights, treat yourself
    page.check("input[name=traveling][value=solo]")
    page.check("input[name=city][value=hou]")
    page.check("input[name=room][value=habitat]")
    page.check("input[name=nights][value='3']")
    page.check("input[name=style][value=treat]")
    s = shown(page)
    check("own room pays the whole room, and the rest scales by nights and style",
          s["b-hotel"] == "$966" and s["b-airfare"] == "$400" and s["b-dining"] == "$270"
          and s["b-transport"] == "$60" and s["b-leisure"] == "$120" and s["b-total"] == "$1,816"
          and s["b-monthly"] == "$202", s)
    check("two-guest total hidden for an own room", not page.is_visible("#b-pair"))

    # Pills are real radios: keyboard arrows move the choice
    page.focus("input[name=nights][value='3']")
    page.keyboard.press("ArrowRight")
    check("arrow key moves the nights choice", page.is_checked("input[name=nights][value='4']"))

    m = browser.new_page(viewport={"width": 390, "height": 844})
    m.on("pageerror", lambda e: errors.append(str(e)))
    m.goto(f"{BASE}/travel.html")
    m.wait_for_load_state("networkidle")
    overflow = m.evaluate("document.documentElement.scrollWidth - document.documentElement.clientWidth")
    check("390px: no horizontal overflow", overflow <= 0, str(overflow))
    m.locator("#budget").screenshot(path=sys.argv[2] + "/budget-390.png") if len(sys.argv) > 2 else None
    page.locator("#budget").screenshot(path=sys.argv[2] + "/budget-1280.png") if len(sys.argv) > 2 else None

    check("no script errors", not errors, "; ".join(errors))
    browser.close()

print(f"\n{sum(results)}/{len(results)} passed")
sys.exit(0 if all(results) else 1)
