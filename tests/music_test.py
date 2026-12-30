"""Browser checks for the background music player (music.js). No database needed.

Serve the repo:  python -m http.server 8000 --bind 127.0.0.1
Run (with Playwright for Python and the installed Chrome):
    python tests/music_test.py http://127.0.0.1:8000
The browser maps wedding-test.example to the local server: YouTube refuses label music on
localhost, and these checks only need the player to exist, not to play.
Passes when it prints N/N passed and exits 0.
"""
import sys
from urllib.parse import urlsplit
from playwright.sync_api import sync_playwright

port = urlsplit(sys.argv[1]).port or 80
BASE = f'http://wedding-test.example:{port}/'
results = []


def check(name, ok, detail=""):
    results.append(bool(ok))
    print(("PASS " if ok else "FAIL ") + name + (f"  [{detail}]" if detail else ""))


def launch(p):
    return p.chromium.launch(channel='chrome', chromium_sandbox=False,
                             args=['--host-resolver-rules=MAP wedding-test.example 127.0.0.1'])


SHEETS_NOW = "[...document.head.querySelectorAll('link[rel=stylesheet]')].map(l => l.href).sort()"
SHEETS_OF = """async (page) => {
  const doc = new DOMParser().parseFromString(await (await fetch(page)).text(), 'text/html');
  return [...doc.head.querySelectorAll('link[rel=stylesheet]')]
    .map(l => new URL(l.getAttribute('href'), location.href).href).sort();
}"""
RSVP_ALIGN = "getComputedStyle(document.querySelector('.rsvp')).textAlign"
RSVP_READY = "document.getElementById('fun-label')?.textContent.length > 0"  # rsvp.js has run


def nav(pg, href):
    pg.click(f'.cover-nav a[href="{href}"]')
    pg.wait_for_url('**/' + href)
    pg.wait_for_load_state()
    pg.wait_for_timeout(500)


with sync_playwright() as p:
    br = launch(p)
    errors = []

    pg = br.new_page()
    pg.goto(BASE + 'index.html')
    nav(pg, 'faqs.html')
    check('no music, normal load',
          pg.evaluate("performance.getEntriesByType('navigation').length") == 1
          and not pg.query_selector('.music iframe'))

    pg = br.new_page()
    pg.on('pageerror', lambda e: errors.append(e.stack or str(e)))
    pg.goto(BASE + 'index.html')
    label = pg.evaluate("document.querySelector('.music button').textContent")
    check('button says Click for a surprise', label == 'Click for a surprise', label)
    pg.click('.music button')
    pg.wait_for_selector('.music iframe')
    size = pg.evaluate("(f => [f.clientWidth, f.clientHeight])(document.querySelector('.music iframe'))")
    check('video area at least 200x200 inside the frame', min(size) >= 200, size)  # YouTube's minimum
    pg.evaluate("document.querySelector('.music iframe').dataset.mark = 'same'")

    nav(pg, 'rsvp.html')
    pg.wait_for_function(RSVP_READY, timeout=20000)  # leave only after rsvp.js ran (its CDN import is slow)
    check('Home->RSVP rsvp.css applied', pg.evaluate(RSVP_ALIGN) == 'left', pg.evaluate(RSVP_ALIGN))
    check('RSVP head stylesheets match', pg.evaluate(SHEETS_NOW) == pg.evaluate(SHEETS_OF, 'rsvp.html'))

    nav(pg, 'details.html')
    check('RSVP->Details stylesheets match', pg.evaluate(SHEETS_NOW) == pg.evaluate(SHEETS_OF, 'details.html'))

    pg.go_back(); pg.wait_for_url('**/rsvp.html')
    pg.wait_for_function(RSVP_READY, timeout=20000)
    check('back restores RSVP styles', pg.evaluate(RSVP_ALIGN) == 'left', pg.evaluate(RSVP_ALIGN))

    check('player kept', pg.evaluate("document.querySelector('.music iframe')?.dataset.mark") == 'same'
          and pg.evaluate("document.querySelectorAll('.music').length") == 1)
    check('no page errors', not errors, '; '.join(errors))

    # A link low on the page (Details' RSVP button) must open the new page at its top at once
    # (html is smooth-scrolled, so a plain scrollTo glides up in view).
    nav(pg, 'details.html')
    btn = pg.locator('main a.btn[href="rsvp.html"]')
    btn.scroll_into_view_if_needed(); pg.wait_for_timeout(800)
    btn.click()
    pg.wait_for_selector('#lookup')
    y = pg.evaluate('scrollY')
    check('swap opens the new page at its top', y == 0, f'scrollY {y}')

    # Phone: scrolled to the bottom, the footer's last line ends above the fixed music box.
    GAP = """() => { scrollTo({ top: document.body.scrollHeight, behavior: 'instant' });  // html is smooth-scrolled
      const ps = document.querySelectorAll('footer p');
      return Math.round(document.querySelector('.music').getBoundingClientRect().top
                        - ps[ps.length - 1].getBoundingClientRect().bottom); }"""
    pg = br.new_page(viewport={'width': 390, 'height': 844})
    pg.goto(BASE + 'rsvp.html')
    gap = pg.evaluate(GAP)
    check('phone, button only: footer clear', gap >= 0, f'gap {gap}px')
    pg.click('.music button')
    pg.wait_for_selector('.music iframe')
    gap = pg.evaluate(GAP)
    check('phone, player on: footer clear', gap >= 0, f'gap {gap}px')
    br.close()

print(f"{sum(results)}/{len(results)} passed")
sys.exit(0 if all(results) else 1)
