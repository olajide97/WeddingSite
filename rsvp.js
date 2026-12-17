// RSVP form for The Oloruntimilehins wedding site.
// Talks to Supabase through database functions (see supabase/setup.sql):
//   find_invite_by_name(name)     -> { code, name } for exactly one matching guest, else null
//   get_invite(code)              -> guest name, plus-one rule, invited events + current answers
//   submit_rsvp(code, responses, details) -> saves the answers and the guest's details (-1: unknown code)
// Guests only ever type their name; the code comes back from the name search and is never shown.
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

// The fun question on the form. Change the wording here (the only place it lives).
// Each answer is saved with the wording it was given under, and a guest's old answer
// only comes back into the box if the wording still matches.
const FUN_QUESTION = 'What song will get you on the dance floor?';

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

const NOT_FOUND = "We couldn't find that name. Try it exactly as it is on your invitation.";
const RATE_LIMITED = 'Too many tries. Please wait a few minutes and try again.';
const NOT_CONNECTED = 'RSVPs are not connected yet. Please check back soon.';
const NO_CONTACT = 'Please add a phone number or email so we can reach you.';
const BAD_EMAIL = 'Please check your email address.';
const BAD_PHONE = 'Please check your phone number.';
const DATES_REVERSED = 'Your leave date is before your arrival date.';
const DATES_OUTSIDE = 'Please pick trip dates in October 2027.';
// The database checks the same rules; its messages map back to the same copy.
const SERVER_COPY = {
  'Phone or email required': NO_CONTACT,
  'Invalid email': BAD_EMAIL,
  'Invalid phone': BAD_PHONE,
};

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

function shortDate(iso) {
  const [y, m, d] = iso.split('-').map(Number);
  return new Date(y, m - 1, d).toLocaleDateString('en-US', { month: 'short', day: 'numeric' });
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
  if (!data) {   // the guest was removed between the name search and "Yes, that's me"
    show(lookupForm);
    setStatus(NOT_FOUND, true);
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

// ---- Step 2: one block per event --------------------------------------------

function renderEvents() {
  const first = (name) => name.split(' ')[0];
  const partner = invite.partner_name;   // a couple's other person, filled in as the plus one
  $('hello').textContent = partner
    ? `Hello, ${first(invite.name)} & ${first(partner)}`
    : `Hello, ${first(invite.name)}`;
  eventList.replaceChildren();
  fillDetails(invite.details);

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
        el('label', {}, yes, 'You already know, yes'),
        el('label', {}, no, 'Nah')));

    if (invite.plus_one_allowed) {
      // a couple's partner is ticked unless they saved "attending without the partner"
      const plusBox = el('input', { type: 'checkbox', checked: ev.attending === true ? ev.bringing_plus_one : Boolean(partner) });
      const plusName = el('input', {
        type: 'text', maxlength: '120', placeholder: "Your guest's full name",
        'aria-label': `Plus one's name for ${ev.name}`,
      });
      plusName.value = ev.plus_one_name || partner || '';
      plusName.hidden = !plusBox.checked;

      const plusWrap = el('div', { class: 'plus-one' },
        el('label', { class: 'check' }, plusBox, partner ? 'We’re both coming' : 'I’m bringing a plus one'),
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
  updateShirts();
}

// ---- About you: contact, trip, shirts, song ---------------------------------

// Saved phone and email never come back from the database in full (anyone who knows
// a guest's name can open their invite), only as hints. A box left blank keeps the
// saved value; typing replaces it.
function maskPhone(phone) {
  return '•••• ' + phone.replace(/\D/g, '').slice(-4);
}
function maskEmail(email) {
  return email.slice(0, 1) + '•••' + email.slice(email.indexOf('@'));
}
function hasSavedContact() {
  return Boolean(invite?.details?.phone_hint || invite?.details?.email_hint);
}

function fillDetails(d) {
  d ??= {};
  for (const [id, hint] of [['phone', d.phone_hint], ['email', d.email_hint]]) {
    $(id).value = '';
    $(id).placeholder = hint ? `Saved: ${hint}` : '';
  }
  $('contact-hint').textContent = d.phone_hint || d.email_hint
    ? "We have these saved. Leave a box blank to keep it, or type a new one."
    : 'A phone number or an email, so we can send you updates.';
  $('arrive').value = d.arrival_date || '';
  $('leave').value = d.departure_date || '';
  $('shirt-size').value = d.shirt_size || '';
  $('plus-shirt-size').value = d.plus_one_shirt_size || '';
  // like phone and email, a saved answer never comes back (it can be health details)
  $('dietary').value = '';
  $('dietary').placeholder = d.has_dietary
    ? 'Saved. Leave blank to keep it, or type a new answer.'
    : 'e.g. vegetarian, nut allergy';
  // an answer given under different wording belongs to a different question
  $('fun-answer').value = d.fun_question === FUN_QUESTION ? d.fun_answer || '' : '';
}

// Shirt sizes only matter for guests who are coming; the plus one's size only
// when a plus one is coming to at least one accepted event.
function updateShirts() {
  let coming = false;
  let bringing = false;
  for (const block of eventList.querySelectorAll('.rsvp-event')) {
    if (!block.querySelector('input[value=yes]')?.checked) continue;
    coming = true;
    if (block.querySelector('.plus-one input[type=checkbox]')?.checked) bringing = true;
  }
  $('shirts').hidden = !coming;
  $('plus-shirt-wrap').hidden = !bringing;
}

function collectDetails() {
  const phone = $('phone').value.trim();
  const email = $('email').value.trim();
  const arrive = $('arrive');
  const leave = $('leave');
  const fail = (problem, field) => ({ details: null, problem, field });

  if (!phone && !email && !hasSavedContact()) return fail(NO_CONTACT, $('phone'));
  if (email && !email.includes('@')) return fail(BAD_EMAIL, $('email'));
  if (phone && phone.replace(/\D/g, '').length < 7) return fail(BAD_PHONE, $('phone'));
  for (const box of [arrive, leave]) {
    if (box.validity.badInput || box.validity.rangeUnderflow || box.validity.rangeOverflow) {
      return fail(DATES_OUTSIDE, box);
    }
  }
  if (arrive.value && leave.value && leave.value < arrive.value) return fail(DATES_REVERSED, leave);

  const shirtsShown = !$('shirts').hidden;
  const plusShown = shirtsShown && !$('plus-shirt-wrap').hidden;
  return {
    details: {
      phone: phone || null,
      email: email || null,
      arrival_date: arrive.value || null,
      departure_date: leave.value || null,
      shirt_size: shirtsShown ? $('shirt-size').value || null : null,
      plus_one_shirt_size: plusShown ? $('plus-shirt-size').value || null : null,
      dietary: $('dietary').value.trim() || null,
      fun_question: FUN_QUESTION,
      fun_answer: $('fun-answer').value.trim() || null,
    },
    problem: null,
    field: null,
  };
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
  const { details, problem, field } = collectDetails();
  if (problem) {
    setStatus(problem, true);
    field.focus();
    return;
  }

  busy(answersForm, true);
  setStatus('Sending your RSVP…');
  const { data, error } = await db.rpc('submit_rsvp', { p_code: code, p_responses: responses, p_details: details });
  busy(answersForm, false);

  if (isRateLimited(error)) {
    setStatus(RATE_LIMITED, true);
    return;
  }
  if (error || data === -1) {   // -1: the code is no longer on the guest list
    setStatus(SERVER_COPY[error?.message] || 'Your RSVP did not go through. Please try again.', true);
    console.error(error);
    return;
  }
  // keep the on-page copy masked too, so "Change my answers" shows hints, not values
  const saved = invite.details || {};
  invite.details = {
    ...details,
    phone: undefined,
    email: undefined,
    dietary: undefined,
    has_dietary: Boolean(details.dietary || saved.has_dietary),
    phone_hint: details.phone ? maskPhone(details.phone) : saved.phone_hint || null,
    email_hint: details.email ? maskEmail(details.email) : saved.email_hint || null,
  };

  // keep the on-page copy in sync so "Change my answers" starts from what was sent
  for (const r of responses) {
    const ev = invite.events.find((e) => e.id === r.event_id);
    Object.assign(ev, { attending: r.attending, bringing_plus_one: r.bringing_plus_one, plus_one_name: r.plus_one_name });
  }
  showSummary(responses, details);
}

// ---- Step 3: thank you ------------------------------------------------------

function showSummary(responses, details) {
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

  const row = (label, value) => list.append(el('li', { class: 'about' }, el('span', {}, label), el('span', {}, value)));
  const { arrival_date: a, departure_date: d } = details;
  if (a && d) row('Your trip', `${shortDate(a)} to ${shortDate(d)}`);
  else if (a) row('Your trip', `Arriving ${shortDate(a)}`);
  else if (d) row('Your trip', `Leaving ${shortDate(d)}`);
  if (details.shirt_size || details.plus_one_shirt_size) {
    const sizes = [details.shirt_size && `You: ${details.shirt_size}`,
                   details.plus_one_shirt_size && `Plus one: ${details.plus_one_shirt_size}`];
    row('Shirt size', sizes.filter(Boolean).join(', '));
  }
  if (details.dietary) row('Dietary needs', details.dietary);
  if (details.fun_answer) row('Song', details.fun_answer);

  setStatus('');
  show(donePanel);
  donePanel.scrollIntoView({ behavior: 'smooth', block: 'start' });
}

// ---- Wiring -----------------------------------------------------------------

$('fun-label').textContent = FUN_QUESTION;
eventList.addEventListener('change', updateShirts);

lookupForm.addEventListener('submit', (e) => { e.preventDefault(); findByName($('name').value); });
answersForm.addEventListener('submit', (e) => { e.preventDefault(); submit(); });

document.addEventListener('click', (e) => {
  if (!lookupForm.isConnected) return;   // an old copy after music.js swapped the page
  const action = e.target.closest('[data-action]')?.dataset.action;
  if (action === 'restart' || action === 'confirm-no') {
    backToSearch();
  } else if (action === 'confirm-yes') {
    lookup(foundCode);
  } else if (action === 'edit') {
    renderEvents();
    show(answersForm);
  }
});
