// RSVP form for The Oloruntimilehins wedding site.
// Talks to Supabase through database functions (see supabase/setup.sql):
//   find_invite_by_name(name)     -> { code, name } for exactly one matching guest, else null
//   get_invite(code)              -> guest name, plus-one rule, invited events + current answers
//   submit_rsvp(code, responses)  -> saves the answers
// Lookups that miss too often are refused for a while with the error 'rate_limited'.

// Pinned version: update deliberately, after testing the form.
import { createClient } from 'https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2.120.0/+esm';

// ---- Your project's values ---------------------------------------------------
// Supabase Dashboard -> Connect (or Project Settings -> API Keys).
// This is the PUBLISHABLE key (sb_publishable_...). It's safe in public code:
// the database only lets it call the RSVP functions.
// Never put the secret / service_role key here.
const SUPABASE_URL = 'https://bdyrulaypjeuwcimyjjd.supabase.co';
const SUPABASE_KEY = 'sb_publishable_ZtY9tQ-q8A4rknsijfH_4g_EZ4kGNWQ';
// ----------------------------------------------------------------------------

const configured = !SUPABASE_URL.includes('YOUR-PROJECT') && !SUPABASE_KEY.startsWith('YOUR-');
const db = configured
  ? createClient(SUPABASE_URL, SUPABASE_KEY, { auth: { persistSession: false } })
  : null;

const $ = (id) => document.getElementById(id);
const lookupForm = $('lookup');
const confirmPanel = $('confirm');
const answersForm = $('answers');
const donePanel = $('done');
const eventList = $('event-list');
const statusEl = $('status');

let code = '';
let invite = null;
let foundCode = '';   // the code behind a name match, used once the guest confirms

const NOT_FOUND = "We couldn't find that name. Try the name on your invitation, or use your code.";
const RATE_LIMITED = 'Too many tries. Please wait a few minutes or use the code on your invitation.';
const NOT_CONNECTED = 'RSVPs are not connected yet. Please check back soon.';

function isRateLimited(error) {
  return error?.message === 'rate_limited';
}

function setStatus(msg, isError = false) {
  statusEl.textContent = msg;
  statusEl.classList.toggle('error', isError);
}

function show(panel) {
  for (const p of [lookupForm, confirmPanel, answersForm, donePanel]) p.hidden = p !== panel;
}

function busy(form, on) {
  for (const b of form.querySelectorAll('button')) b.disabled = on;
}

function formatDate(iso) {
  const [y, m, d] = iso.split('-').map(Number);
  return new Date(y, m - 1, d).toLocaleDateString('en-US', { weekday: 'long', month: 'short', day: 'numeric' });
}

function el(tag, attrs = {}, ...children) {
  const node = document.createElement(tag);
  for (const [k, v] of Object.entries(attrs)) {
    if (k === 'class') node.className = v;
    else if (k in node && typeof v === 'boolean') node[k] = v;
    else node.setAttribute(k, v);
  }
  node.append(...children);
  return node;
}

// ---- Step 1: look up the invite ---------------------------------------------

async function lookup(rawCode) {
  if (!db) {
    setStatus(NOT_CONNECTED, true);
    return;
  }
  code = rawCode.trim().toUpperCase();
  if (!code) return;

  busy(lookupForm, true);
  busy(confirmPanel, true);
  setStatus('Finding your invitation…');
  const { data, error } = await db.rpc('get_invite', { p_code: code });
  busy(lookupForm, false);
  busy(confirmPanel, false);

  if (isRateLimited(error)) {
    show(lookupForm);
    setStatus(RATE_LIMITED, true);
    return;
  }
  if (error) {
    setStatus('Something went wrong. Please try again in a moment.', true);
    console.error(error);
    return;
  }
  if (!data) {
    setStatus("We couldn't find that code. Please check your invitation and try again.", true);
    return;
  }

  invite = data;
  renderEvents();
  setStatus('');
  show(answersForm);
  answersForm.scrollIntoView({ behavior: 'smooth', block: 'start' });
}

async function findByName(raw) {
  if (!db) {
    setStatus(NOT_CONNECTED, true);
    return;
  }
  const name = raw.trim();
  if (name.length < 3) {
    setStatus(NOT_FOUND, true);
    return;
  }

  busy(lookupForm, true);
  setStatus('Looking for your invitation…');
  const { data, error } = await db.rpc('find_invite_by_name', { p_name: name });
  busy(lookupForm, false);

  if (isRateLimited(error)) {
    setStatus(RATE_LIMITED, true);
    return;
  }
  if (error) {
    setStatus('Something went wrong. Please try again in a moment.', true);
    console.error(error);
    return;
  }
  if (!data) {
    setStatus(NOT_FOUND, true);
    return;
  }

  foundCode = data.code;
  $('confirm-name').textContent = data.name;
  setStatus('');
  show(confirmPanel);
  confirmPanel.querySelector('[data-action=confirm-yes]').focus();
}

function backToSearch() {
  invite = null;
  foundCode = '';
  $('name').value = '';
  setStatus('');
  show(lookupForm);
  $('name').focus();
}

function showCodeRow() {
  $('code-row').hidden = false;
  $('show-code').hidden = true;
}

// ---- Step 2: one block per event --------------------------------------------

function renderEvents() {
  const firstName = invite.name.split(' ')[0];
  $('hello').textContent = `Hello, ${firstName}`;
  eventList.replaceChildren();

  if (!invite.events.length) {
    eventList.append(el('p', { class: 'intro' }, "We don't have any events on your invitation yet. Please reach out to us."));
    return;
  }

  for (const ev of invite.events) {
    const group = `att-${ev.id}`;
    const yes = el('input', { type: 'radio', name: group, value: 'yes', checked: ev.attending === true });
    const no = el('input', { type: 'radio', name: group, value: 'no', checked: ev.attending === false });

    const block = el('fieldset', { class: 'rsvp-event', 'data-event': ev.id },
      el('legend', {},
        el('span', { class: 'ev-name' }, ev.name),
        el('span', { class: 'ev-date' }, formatDate(ev.date))),
      el('div', { class: 'choice' },
        el('label', {}, yes, 'Joyfully accepts'),
        el('label', {}, no, 'Regretfully declines')));

    if (invite.plus_one_allowed) {
      const plusBox = el('input', { type: 'checkbox', checked: ev.bringing_plus_one === true });
      const plusName = el('input', {
        type: 'text', maxlength: '120', placeholder: "Your guest's full name",
        'aria-label': `Plus one's name for ${ev.name}`,
      });
      plusName.value = ev.plus_one_name || '';
      plusName.hidden = !plusBox.checked;

      const plusWrap = el('div', { class: 'plus-one' },
        el('label', { class: 'check' }, plusBox, 'I’m bringing a plus one'),
        plusName);
      plusWrap.hidden = ev.attending !== true;

      plusBox.addEventListener('change', () => {
        plusName.hidden = !plusBox.checked;
        if (plusBox.checked) plusName.focus();
      });
      for (const r of [yes, no]) {
        r.addEventListener('change', () => { plusWrap.hidden = !yes.checked; });
      }
      block.append(plusWrap);
    }

    block.addEventListener('change', () => block.classList.remove('needs-answer'));
    eventList.append(block);
  }
}

function collectAnswers() {
  const responses = [];
  let firstProblem = null;

  for (const block of eventList.querySelectorAll('.rsvp-event')) {
    block.classList.remove('needs-answer');
    const picked = block.querySelector('input[type=radio]:checked');
    const box = block.querySelector('.plus-one input[type=checkbox]');
    const name = block.querySelector('.plus-one input[type=text]');
    const attending = picked ? picked.value === 'yes' : null;
    const bringing = Boolean(attending && box && box.checked);

    if (attending === null || (bringing && !name.value.trim())) {
      block.classList.add('needs-answer');
      firstProblem ??= block;
      continue;
    }
    responses.push({
      event_id: block.dataset.event,
      attending,
      bringing_plus_one: bringing,
      plus_one_name: bringing ? name.value.trim() : null,
    });
  }
  return { responses, firstProblem };
}

async function submit() {
  const { responses, firstProblem } = collectAnswers();
  if (firstProblem) {
    setStatus("Please answer every event (and add your plus one's name if you're bringing one).", true);
    firstProblem.scrollIntoView({ behavior: 'smooth', block: 'center' });
    return;
  }

  busy(answersForm, true);
  setStatus('Sending your RSVP…');
  const { error } = await db.rpc('submit_rsvp', { p_code: code, p_responses: responses });
  busy(answersForm, false);

  if (error) {
    setStatus('Your RSVP did not go through. Please try again.', true);
    console.error(error);
    return;
  }

  // keep the on-page copy in sync so "Change my answers" starts from what was sent
  for (const r of responses) {
    const ev = invite.events.find((e) => e.id === r.event_id);
    Object.assign(ev, { attending: r.attending, bringing_plus_one: r.bringing_plus_one, plus_one_name: r.plus_one_name });
  }
  showSummary(responses);
}

// ---- Step 3: thank you ------------------------------------------------------

function showSummary(responses) {
  const coming = responses.filter((r) => r.attending).length;
  $('done-msg').textContent = coming
    ? "We've got your RSVP and can't wait to celebrate with you in San Juan."
    : "We've got your RSVP. We'll miss you, and thank you for letting us know.";

  const list = $('summary');
  list.replaceChildren();
  for (const r of responses) {
    const ev = invite.events.find((e) => e.id === r.event_id);
    let answer = r.attending ? 'Attending' : 'Not attending';
    if (r.bringing_plus_one) answer += ` + ${r.plus_one_name}`;
    list.append(el('li', {}, el('span', { class: 'ev-name' }, ev.name), el('span', {}, answer)));
  }

  setStatus('');
  show(donePanel);
  donePanel.scrollIntoView({ behavior: 'smooth', block: 'start' });
}

// ---- Wiring -----------------------------------------------------------------

lookupForm.addEventListener('submit', (e) => {
  e.preventDefault();
  // Enter in a box submits with the form's first button, so the focused box decides too
  const byCode = e.submitter?.dataset.find === 'code' || document.activeElement === $('code');
  if (byCode) lookup($('code').value);
  else findByName($('name').value);
});
$('show-code').addEventListener('click', () => { showCodeRow(); $('code').focus(); });
answersForm.addEventListener('submit', (e) => { e.preventDefault(); submit(); });

document.addEventListener('click', (e) => {
  const action = e.target.closest('[data-action]')?.dataset.action;
  if (action === 'restart' || action === 'confirm-no') {
    $('code').value = '';
    backToSearch();
  } else if (action === 'confirm-yes') {
    lookup(foundCode);
  } else if (action === 'edit') {
    renderEvents();
    show(answersForm);
  }
});

// Invite links can carry the code: rsvp.html?code=ABC123
const linkCode = new URLSearchParams(location.search).get('code');
if (linkCode) {
  showCodeRow();
  $('code').value = linkCode;
  lookup(linkCode);
}
