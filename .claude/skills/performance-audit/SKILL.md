---
name: performance-audit
description: Measure and improve how fast the wedding site loads and responds, covering image weight, fonts, render-blocking files, the RSVP script's CDN load, layout shift and Core Web Vitals. Use for "the site is slow", "optimize images", "speed up loading", or before launch.
---

# Performance audit for the wedding site

Static files on GitHub Pages, with no build step, so fixes are in the files themselves.
Measure before and after; never report a speed-up you didn't measure.

## Known starting points (as of 2026-12-18)

- `images/cover.jpg` is about 1.1 MB, and it's what has to load first on Home.
  The README says it was resized to 2400px.
- Every page links Google Fonts CSS in `<head>`, and the page waits for it before drawing.
  `fonts/Splatink.otf` is preloaded and uses `font-display:block`.
- `rsvp.js` imports supabase-js from jsdelivr, which is slow on a first visit.
- The Details thumbnails are 240x240 JPEGs of 10–23 KB. The room photos on Travel have
  `width`/`height` and `loading="lazy"`.

## Workflow

1. **Measure.** Start the local server, then use Playwright with Chrome:
   - Read `performance.getEntriesByType('navigation')` and `'resource'` for sizes and timings.
   - Use a `PerformanceObserver` for `largest-contentful-paint` and `layout-shift` on each page.
   - Repeat with network throttling (a CDP session `Network.emulateNetworkConditions`) to see a
     phone-like connection.
   - List image file sizes with PowerShell `Get-ChildItem images -Recurse`.
2. **Rank** by bytes and by how much they delay the first view. The top item is usually the
   cover photo.
3. **Fix the smallest thing first**, with no new tooling.
   - Re-encode or resize images. Pillow, if it's installed, is fine as a one-off; keep the same
     file names.
   - Add `width`/`height`, `loading="lazy"` or `fetchpriority="high"` to images.
   - Use `preconnect` for font hosts, and trim unused font weights from the Google Fonts URL.
   - Ask the owner before switching image formats, self-hosting fonts, or anything that changes
     how the site looks.
4. **Measure again** and report before and after numbers.

## Quality standards

- No visible change unless the owner approved it: compare screenshots before and after.
- No build step and no new runtime dependency.

## Validation

- `python tests/run_browser_tests.py` passes.
- Screenshots at 390x844 and 1280x800 match, apart from approved changes.
- The report gives before and after numbers and the method used, and notes that local numbers
  are not real-world numbers. For field data, use PageSpeed Insights on the live URL.
