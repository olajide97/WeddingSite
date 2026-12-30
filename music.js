// Background music, on every page. A tap shows a small YouTube player in the corner.
// While it plays, links to our own pages swap the page in place instead of loading
// a new page, so the player is never torn down. Stop the music and links work normally.
const VIDEO = '2HbXMlCMwmY';   // BAILE INoLVIDABLE instrumental (REY ACAPELLAS). YouTube blocks label music on localhost/127.0.0.1, so test on the real site.
const PLAY = 'Click for a surprise';

const box = document.createElement('div');
box.className = 'music';
box.innerHTML = `<button type="button">${PLAY}</button>`;
document.body.append(box);
const btn = box.querySelector('button');
let player = null;               // the YouTube iframe while music is on
let shown = location.pathname;   // the page on screen

btn.addEventListener('click', () => {
  if (player) { player.remove(); player = null; btn.textContent = PLAY; return; }
  player = document.createElement('iframe');
  // YouTube's own player, visible, as its terms require; loop needs playlist=<same id>.
  player.src = `https://www.youtube-nocookie.com/embed/${VIDEO}?autoplay=1&start=40&loop=1&playlist=${VIDEO}`;
  player.title = 'Our song';
  player.allow = 'autoplay; encrypted-media';
  box.prepend(player);
  btn.textContent = 'Stop music';
});

async function go(href, push) {
  const url = new URL(href);
  let html;
  try {
    const res = await fetch(url);
    if (!res.ok) throw 0;
    html = await res.text();
  } catch { location.href = url; return; }   // fall back to a normal page load
  const doc = new DOMParser().parseFromString(html, 'text/html');
  // Bring the new page's stylesheets (rsvp.css, its font set) and wait for them,
  // so the page never shows unstyled; drop the old page's as the body is swapped.
  const sheets = (d) => [...d.head.querySelectorAll('link[rel=stylesheet]')];
  const want = sheets(doc).map((l) => new URL(l.getAttribute('href'), url).href);
  const have = sheets(document);
  await Promise.all(want.filter((h) => !have.some((l) => l.href === h)).map((h) => new Promise((done) => {
    const l = Object.assign(document.createElement('link'), { rel: 'stylesheet', href: h, onload: done, onerror: done });
    document.head.append(l);
  })));
  if (push) history.pushState(null, '', url);
  shown = url.pathname;
  for (const l of have) if (!want.includes(l.href)) l.remove();
  document.title = doc.title;
  document.body.className = doc.body.className;
  for (const n of [...document.body.childNodes]) if (n !== box) n.remove();
  box.before(...doc.body.childNodes);
  // Parsed scripts never run, so swap in fresh ones. As modules each visit gets its own
  // scope (budget.js's consts would clash otherwise); ?v= makes rsvp.js run again.
  for (const old of document.body.querySelectorAll('script')) {
    if (old.src.includes('music.js')) { old.remove(); continue; }
    const s = document.createElement('script');
    s.type = 'module';
    if (old.src) s.src = old.src + '?v=' + Date.now(); else s.textContent = old.textContent;
    old.replaceWith(s);
  }
  const target = url.hash && document.getElementById(url.hash.slice(1));
  // 'instant': html is smooth-scrolled, which would glide the new page up in view
  if (target) target.scrollIntoView({ behavior: 'instant' }); else scrollTo({ top: 0, behavior: 'instant' });
  const h1 = document.querySelector('h1');   // tell screen readers the page changed
  if (h1) { h1.tabIndex = -1; h1.focus({ preventScroll: true }); }
}

document.addEventListener('click', (e) => {
  const a = e.target.closest('a[href]');
  if (!player || !a || e.defaultPrevented || e.button || e.ctrlKey || e.metaKey || e.shiftKey || e.altKey || a.target) return;
  const url = new URL(a.href);
  if (url.origin !== location.origin || !/(\.html|\/)$/.test(url.pathname)) return;
  if (url.pathname === shown && url.hash) return;   // anchor on this page
  e.preventDefault();
  go(url.href, true);
});

addEventListener('popstate', () => { if (location.pathname !== shown) go(location.href, false); });
