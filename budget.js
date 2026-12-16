// Travel budget calculator on travel.html. All the estimates live here; change them in one place.
const NIGHTLY = { terra: 217, habitat: 322 };       // room per night, taxes and fees included
const AIRFARE = { dfw: 450, hou: 400, nyc: 325 };   // round trip: the middle of each range on the page
const PER_NIGHT = {                                 // per person, per night
  budget:      { dining: 45, transport: 12, leisure: 30 },
  comfortable: { dining: 72, transport: 20, leisure: 40 },
  treat:       { dining: 90, transport: 20, leisure: 40 },
};
const SAVING_MONTHS = 9;                            // January–September 2027

const form = document.getElementById('budget');
const money = (n) => '$' + n.toLocaleString('en-US');
const show = (id, n) => { document.getElementById(id).textContent = money(n); };

function update() {
  const v = Object.fromEntries(new FormData(form));
  const nights = Number(v.nights);
  const sharing = v.traveling === 'shared';
  const rates = PER_NIGHT[v.style];
  const lines = {
    'b-hotel': Math.round((NIGHTLY[v.room] * nights) / (sharing ? 2 : 1)),
    'b-airfare': AIRFARE[v.city],
    'b-dining': rates.dining * nights,
    'b-transport': rates.transport * nights,
    'b-leisure': rates.leisure * nights,
  };
  let total = 0;
  for (const [id, n] of Object.entries(lines)) { show(id, n); total += n; }
  show('b-total', total);
  show('b-pair', total * 2);
  document.getElementById('b-pair-row').hidden = !sharing;
  show('b-monthly', Math.round(total / SAVING_MONTHS));
}

form.addEventListener('change', update);
form.addEventListener('submit', (e) => e.preventDefault());
update();
