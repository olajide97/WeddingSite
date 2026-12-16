"""Browser checks for rsvp.html, run against the live Supabase project.

Before each run: run tests/sql/reset_test_guests.sql (Supabase SQL Editor or MCP execute_sql),
then serve the repo:  python -m http.server 8000 --bind 127.0.0.1
Run (in a venv with playwright installed, using the installed Chrome):
    python tests/rsvp_browser_test.py http://127.0.0.1:8000 <screenshot dir>
Passes when it prints N/N passed and exits 0. The rate-limit check runs last on purpose:
it uses up this machine's lookups until the reset script runs again.
"""
import sys
from playwright.sync_api import sync_playwright

BASE, SHOTS = sys.argv[1], sys.argv[2]
NOT_FOUND = "We couldn't find that name. Try it exactly as it is on your invitation."
RATE_LIMITED = "Too many tries. Please wait a few minutes and try again."
FUN_QUESTION = "What song will get you on the dance floor?"
results = []


def check(name, ok, detail=""):
    results.append(bool(ok))
    print(("PASS " if ok else "FAIL ") + name + (f"  [{detail}]" if detail else ""))


def wait_status(page, text, timeout=15000):
    """Wait until #status contains text; returns the status text (or what it was at timeout)."""
    try:
        page.wait_for_function("t => document.getElementById('status').textContent.includes(t)",
                               arg=text, timeout=timeout)
    except Exception:
        pass
    return page.text_content("#status")


def open_invite(page, name="Test Guest"):
    page.goto(f"{BASE}/rsvp.html")
    page.fill("#name", name)
    page.click("#lookup button[type=submit]")
    page.wait_for_selector("#confirm:not([hidden])", timeout=15000)
    page.click("[data-action=confirm-yes]")
    page.wait_for_selector("#answers:not([hidden]) .rsvp-event", timeout=15000)
    return page.locator(".rsvp-event")


with sync_playwright() as p:
    browser = p.chromium.launch(channel="chrome", headless=True)
    page = browser.new_page(viewport={"width": 1280, "height": 900})
    errors = []
    page.on("pageerror", lambda e: errors.append(str(e)))

    # ---- Lookup ------------------------------------------------------------
    page.goto(f"{BASE}/rsvp.html")
    page.wait_for_load_state("networkidle")
    check("rsvp.js loads with no script errors", not errors, "; ".join(errors))

    check("no code entry on the page",
          page.locator("#code, #show-code, #code-row").count() == 0)
    page.goto(f"{BASE}/rsvp.html?code=TEST01")
    page.wait_for_load_state("networkidle")
    check("?code= link shows the plain name search",
          page.is_visible("#name") and not page.is_visible("#answers"))

    page.goto(f"{BASE}/rsvp.html")
    page.fill("#name", "  test   GUEST ")
    page.click("#lookup button[type=submit]")
    try:
        page.wait_for_selector("#confirm:not([hidden])", timeout=15000)
    except Exception:
        pass
    confirm_name = page.text_content("#confirm-name") if page.locator("#confirm-name").count() else None
    check("name lookup shows 'Is this you?' with matched name", confirm_name == "Test Guest", str(confirm_name))

    if page.locator("[data-action=confirm-no]").count():
        page.click("[data-action=confirm-no]")
    check("confirm no returns to an empty name box",
          page.locator("#name").count() and page.is_visible("#name") and page.input_value("#name") == "")

    cards = page.locator(".rsvp-event")
    if page.locator("#name").count():
        page.fill("#name", "Test Guest")
        page.click("#lookup button[type=submit]")
        try:
            page.wait_for_selector("#confirm:not([hidden])", timeout=15000)
            page.click("[data-action=confirm-yes]")
            page.wait_for_selector("#answers:not([hidden]) .rsvp-event", timeout=15000)
        except Exception:
            pass
    check("confirm yes opens the four event cards", cards.count() == 4, str(cards.count()))

    page.goto(f"{BASE}/rsvp.html")
    if page.locator("#name").count():
        page.fill("#name", "Nobody Known Here")
        page.click("#lookup button[type=submit]")
    status = wait_status(page, "couldn't find")
    check("unknown name shows not-found copy", status == NOT_FOUND, status)

    page.goto(f"{BASE}/rsvp.html")
    if page.locator("#name").count():
        page.fill("#name", "test")
        page.click("#lookup button[type=submit]")
    status = wait_status(page, "couldn't find")
    check("one-word name shows not-found copy", status == NOT_FOUND, status)

    # ---- Answers (ported checks) --------------------------------------------
    cards = open_invite(page)
    hello = page.text_content("#hello")
    check("'Hello, Test' appears", hello == "Hello, Test", hello)
    check("four event cards", cards.count() == 4, str(cards.count()))
    names = [cards.nth(i).locator(".ev-name").text_content() for i in range(cards.count())]
    dates = [cards.nth(i).locator(".ev-date").text_content() for i in range(cards.count())]
    check("events in site order with site dates",
          names == ["Welcome Party", "Wedding Day", "Beach Day", "Friday Event"]
          and dates[1] == "Wednesday, Oct 13" and dates[2] == "Thursday, Oct 14", f"{names} {dates}")
    check("shirt sizes hidden until an event is accepted",
          page.locator("#shirts").count() == 1 and not page.is_visible("#shirts"))
    label = page.text_content("#fun-label") if page.locator("#fun-label").count() else None
    check("song label is the FUN_QUESTION text", label == FUN_QUESTION, str(label))

    page.evaluate("document.querySelectorAll('.rsvp-event input[type=radio]').forEach(r => r.checked = false)")
    page.click("#answers button[type=submit]")
    status = page.text_content("#status")
    flagged = page.locator(".rsvp-event.needs-answer").count()
    check("send with events unanswered shows red message", "Please answer every event" in status
          and "error" in page.get_attribute("#status", "class"), status)
    check("unanswered cards are outlined", flagged == 4, str(flagged))
    page.screenshot(path=f"{SHOTS}/rsvp-unanswered.png", full_page=True)

    first = cards.nth(0)
    check("plus-one hidden before answering", not first.locator(".plus-one").is_visible())
    first.locator("input[value=yes]").check()
    check("accepting shows plus-one checkbox", first.locator(".plus-one input[type=checkbox]").is_visible())
    shirts_after_yes = page.is_visible("#shirts") if page.locator("#shirts").count() else False
    plus_size_before = page.is_visible("#plus-shirt-wrap") if page.locator("#plus-shirt-wrap").count() else True
    first.locator(".plus-one input[type=checkbox]").check()
    plus_size_after = page.is_visible("#plus-shirt-wrap") if page.locator("#plus-shirt-wrap").count() else False
    check("plus-one shirt size appears when a plus one is ticked",
          shirts_after_yes and not plus_size_before and plus_size_after)
    for i in range(1, 4):
        cards.nth(i).locator("input[value=no]").check()
    page.click("#answers button[type=submit]")
    check("plus one with no name blocks sending",
          page.is_visible("#answers") and first.evaluate("e => e.classList.contains('needs-answer')"))

    first.locator(".plus-one input[type=text]").fill("Sam Test")
    cards.nth(1).locator("input[value=yes]").check()

    def send_and_status():
        page.click("#answers button[type=submit]")
        return page.text_content("#status")

    has_details = page.locator("#phone").count() == 1
    if has_details:
        page.fill("#phone", ""); page.fill("#email", "")
    status = send_and_status()
    check("contact required blocks sending",
          status == "Please add a phone number or email so we can reach you." and page.is_visible("#answers"), status)
    if has_details:
        page.fill("#email", "nope")
    status = send_and_status()
    check("bad email blocks sending", status == "Please check your email address.", status)
    if has_details:
        page.fill("#email", "a@b.co"); page.fill("#phone", "123")
    status = send_and_status()
    check("bad phone blocks sending", status == "Please check your phone number.", status)
    if has_details:
        page.fill("#phone", "")
        page.fill("#arrive", "2027-10-14"); page.fill("#leave", "2027-10-12")
    status = send_and_status()
    check("reversed dates block sending", status == "Your leave date is before your arrival date.", status)
    if has_details:
        page.fill("#arrive", "2027-10-12"); page.fill("#leave", "2027-10-14")
        page.select_option("#shirt-size", "M"); page.select_option("#plus-shirt-size", "L")
        page.fill("#fun-answer", "Golden")
    page.click("#answers button[type=submit]")
    try:
        page.wait_for_selector("#done:not([hidden])", timeout=15000)
    except Exception:
        pass
    summary = page.locator("#summary li").all_text_contents()
    check("Thank you summary shows", page.is_visible("#done") and len(summary) >= 4, str(summary))
    check("summary includes plus one", any("Sam Test" in s for s in summary), str(summary))
    summary_text = " | ".join(summary)
    check("summary lists trip, sizes and song",
          all(x in summary_text for x in ["Oct 12", "Oct 14", "M", "L", "Golden"]), summary_text)
    page.screenshot(path=f"{SHOTS}/rsvp-done.png", full_page=True)
    if page.is_visible("[data-action=edit]"):
        page.click("[data-action=edit]")
    restored = (cards.nth(0).locator("input[value=yes]").is_checked()
                and cards.nth(0).locator(".plus-one input[type=text]").input_value() == "Sam Test"
                and cards.nth(1).locator("input[value=yes]").is_checked()
                and cards.nth(2).locator("input[value=no]").is_checked())
    check("'Change my answers' brings the answers back", restored)

    c = open_invite(page)
    check("answers persist after reload",
          c.nth(0).locator("input[value=yes]").is_checked()
          and c.nth(0).locator(".plus-one input[type=text]").input_value() == "Sam Test")
    check("details prefill on return",
          page.input_value("#shirt-size") == "M" and page.input_value("#fun-answer") == "Golden")
    ph = page.get_attribute("#email", "placeholder") or ""
    check("returning guest's email is masked, not filled in",
          page.input_value("#email") == "" and "a•••@b.co" in ph
          and "a@b.co" not in (page.content()), ph)
    page.click("#answers button[type=submit]")
    try:
        page.wait_for_selector("#done:not([hidden])", timeout=15000)
    except Exception:
        pass
    check("returning guest can send with contact boxes blank", page.is_visible("#done"), page.text_content("#status"))

    # Review Focus 1: the guest was deleted while the form was open (submit_rsvp returns -1)
    open_invite(page)
    page.route("**/rest/v1/rpc/submit_rsvp", lambda r: r.fulfill(
        status=200, content_type="application/json", body="-1"))
    before = len(errors)
    page.click("#answers button[type=submit]")
    status = wait_status(page, "did not go through")
    check("send to a deleted guest shows the failure message, no script error",
          status == "Your RSVP did not go through. Please try again." and len(errors) == before,
          f"{status} {errors[before:]}")
    page.unroute("**/rest/v1/rpc/submit_rsvp")

    # Review Focus 3 and 4: TEST02 has no plus-one option and an answer saved under an old wording
    c = open_invite(page, "Second Tester")
    c.nth(0).locator("input[value=yes]").check()
    check("no plus-one guest never sees plus-one shirt size",
          page.locator("#plus-shirt-wrap").count() == 1 and not page.is_visible("#plus-shirt-wrap")
          and page.is_visible("#shirt-size"))
    check("old-wording song answer is not prefilled",
          page.locator("#fun-answer").count() == 1 and page.input_value("#fun-answer") == "")
    ph = page.get_attribute("#email", "placeholder") or ""
    check("TEST02 email shows only a hint", page.input_value("#email") == ""
          and "s•••@example.com" in ph, ph)

    # ---- Couples: one invitation, either name finds it, partner is the plus one ----
    page.goto(f"{BASE}/rsvp.html")
    page.fill("#name", "sam tester")
    page.click("#lookup button[type=submit]")
    page.wait_for_selector("#confirm:not([hidden])", timeout=15000)
    check("partner's name finds the couple's invitation",
          page.text_content("#confirm-name") == "Pat & Sam Tester", page.text_content("#confirm-name"))
    page.click("[data-action=confirm-yes]")
    page.wait_for_selector("#answers:not([hidden]) .rsvp-event", timeout=15000)
    hello = page.text_content("#hello")
    check("couple greeting names both", hello == "Hello, Pat & Sam", hello)
    c = page.locator(".rsvp-event")
    c.nth(0).locator("input[value=yes]").check()
    plus = c.nth(0).locator(".plus-one")
    check("partner is ticked and filled in as the plus one",
          plus.locator("input[type=checkbox]").is_checked()
          and plus.locator("input[type=text]").input_value() == "Sam Tester"
          and "both coming" in plus.text_content(), plus.text_content())
    for i in range(1, 4):
        c.nth(i).locator("input[value=no]").check()
    page.fill("#email", "pat@example.com")
    page.click("#answers button[type=submit]")
    try:
        page.wait_for_selector("#done:not([hidden])", timeout=15000)
    except Exception:
        pass
    summary = " | ".join(page.locator("#summary li").all_text_contents())
    check("couple's RSVP saves the partner as the plus one", "+ Sam Tester" in summary, summary)
    # declined and sent, then changed to accept: the partner is ticked again
    if page.is_visible("[data-action=edit]"):
        page.click("[data-action=edit]")
    c = page.locator(".rsvp-event")
    c.nth(1).locator("input[value=yes]").check()
    plus = c.nth(1).locator(".plus-one")
    check("declined, then accepted: partner is ticked again",
          plus.locator("input[type=checkbox]").is_checked()
          and plus.locator("input[type=text]").input_value() == "Sam Tester")

    # ---- Phone width ---------------------------------------------------------
    m = browser.new_page(viewport={"width": 390, "height": 844})
    m.on("pageerror", lambda e: errors.append(str(e)))
    m.goto(f"{BASE}/rsvp.html")
    m.wait_for_load_state("networkidle")
    overflow = m.evaluate("document.documentElement.scrollWidth - document.documentElement.clientWidth")
    widths = m.evaluate("""() => {
        const row = document.querySelector('.name-row'), btn = row && row.querySelector('.btn');
        return row && btn ? [btn.getBoundingClientRect().width, row.getBoundingClientRect().width] : [0, 1];
    }""")
    check("390px: name row has no overflow and Find me is full width",
          overflow <= 0 and abs(widths[0] - widths[1]) < 1, f"overflow {overflow}, {widths}")
    m.screenshot(path=f"{SHOTS}/rsvp-390-lookup.png", full_page=True)
    overflow = m.evaluate("document.documentElement.scrollWidth - document.documentElement.clientWidth")
    check("390px: no horizontal overflow (lookup)", overflow <= 0, str(overflow))
    open_invite(m)
    overflow = m.evaluate("document.documentElement.scrollWidth - document.documentElement.clientWidth")
    check("390px: no horizontal overflow (answers)", overflow <= 0, str(overflow))
    m.locator(".rsvp-event").nth(0).locator("input[value=yes]").check()
    overflow = m.evaluate("""() => {
        const page = document.documentElement.scrollWidth - document.documentElement.clientWidth;
        const box = document.querySelector('.rsvp-details');
        if (!box) return 999;
        const r = box.getBoundingClientRect();
        let inner = 0;
        for (const e of box.querySelectorAll('input, select'))
            inner = Math.max(inner, e.getBoundingClientRect().right - r.right);
        return Math.max(page, inner);
    }""")
    check("390px: details section has no overflow", overflow <= 0, str(overflow))
    m.screenshot(path=f"{SHOTS}/rsvp-390-answers.png", full_page=True)

    # ---- Rate limit (last: uses up this machine's lookups) --------------------
    for i in range(10):
        page.goto(f"{BASE}/rsvp.html")
        page.fill("#name", f"Nobody Number {i:02d}")
        page.click("#lookup button[type=submit]")
        page.wait_for_function("document.getElementById('status').textContent.includes(\"couldn't find\")"
                               " || document.getElementById('status').textContent.includes('Too many')",
                               timeout=15000)
    page.goto(f"{BASE}/rsvp.html")
    page.fill("#name", "Test Guest")
    page.click("#lookup button[type=submit]")
    status = wait_status(page, "Too many")
    check("rate-limited name lookup shows wait message", status == RATE_LIMITED, status)

    check("no script errors during the run", not errors, "; ".join(errors))
    browser.close()

print(f"\n{sum(results)}/{len(results)} passed")
sys.exit(0 if all(results) else 1)
