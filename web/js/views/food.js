// Food: the day's log grouped by meal, and the add screen (favorites, recents, search, manual, Claude estimate).
import * as store from '../store.js';
import { dayKey, addDays, dateFromKey, parseNumber } from '../units.js';
import { esc, int, bar, COLORS, seg, bindSegs, segValue, toast, busy, errorText, openSheet, closeSheet } from '../ui.js';
import { MEALS, suggestedMeal } from '../nutrition.js';
import { estimateMeal, getApiKey } from '../claude.js';

const MEAL_LABEL = { breakfast: 'Breakfast', lunch: 'Lunch', dinner: 'Dinner', snack: 'Snacks' };
const validKey = (k) => (k && /^\d{4}-\d{2}-\d{2}$/.test(k) && k <= dayKey() ? k : null);

/** A Date on the given day: now for today, otherwise midday so it can't slip into a neighbouring day. */
function dateFor(key) {
  if (key === dayKey()) return new Date();
  const d = dateFromKey(key);
  d.setHours(12, 0, 0, 0);
  return d;
}

export function render(el, params) {
  if (params[0] === 'add') return renderAdd(el, validKey(params[1]) ?? dayKey());
  return renderLog(el, validKey(params[0]) ?? dayKey());
}

// ---------------- Day log ----------------
function renderLog(el, key) {
  const p = store.state.profile;
  const today = dayKey();
  const entries = store.entriesOn(key);
  const t = store.totals(entries);
  const prev = dayKey(addDays(dateFromKey(key), -1));
  const next = dayKey(addDays(dateFromKey(key), 1));
  const label = key === today ? 'Today' : dateFromKey(key).toLocaleDateString(undefined, { weekday: 'short', month: 'short', day: 'numeric' });
  const macroBar = (name, v, target, color) => `<div><div class="row between tiny"><span>${name}</span><span class="num muted">${int(v)} / ${int(target)} g</span></div>${bar(target ? v / target : 0, color)}</div>`;

  el.innerHTML = `
    <div class="header"><h1>Food</h1><a class="btn primary" href="#food/add/${key}">＋ Add</a></div>
    <div class="row between" style="margin-bottom:10px">
      <a class="btn" href="#food/${prev}" aria-label="Previous day">‹</a>
      <b>${esc(label)}</b>
      ${key === today ? '<span style="width:44px"></span>' : `<a class="btn" href="#food/${next === today ? '' : next}" aria-label="Next day">›</a>`}
    </div>
    <div class="card stack">
      <div class="row between"><span>Calories</span><b class="num">${int(t.calories)} / ${int(p.calorieTarget)} kcal</b></div>
      ${bar(p.calorieTarget ? t.calories / p.calorieTarget : 0, COLORS.calories)}
      ${macroBar('Protein', t.protein, p.proteinTargetG, COLORS.protein)}
      ${macroBar('Carbs', t.carbs, p.carbTargetG, COLORS.carbs)}
      ${macroBar('Fat', t.fat, p.fatTargetG, COLORS.fat)}
    </div>
    ${MEALS.map((m) => {
      const list = entries.filter((e) => e.meal === m);
      const kcal = list.reduce((a, e) => a + e.calories, 0);
      return `<div class="section-title row between"><span>${MEAL_LABEL[m]}</span><span class="num">${list.length ? `${int(kcal)} kcal` : ''}</span></div>
        <div class="card flush"><ul class="list">
          ${list.map((e) => `<li>
            <div class="grow"><div class="title">${esc(e.name)} ${e.source === 'claude' ? '<span class="badge">✨ estimate</span>' : ''}</div>
              <div class="tiny muted num">P ${int(e.protein)} · C ${int(e.carbs)} · F ${int(e.fat)}</div></div>
            <span class="num">${int(e.calories)}</span>
            <button class="icon" data-del="${e.id}" aria-label="Delete ${esc(e.name)}">✕</button></li>`).join('')}
          <li><a href="#food/add/${key}/${m}" class="small" style="text-decoration:none">＋ Add to ${MEAL_LABEL[m].toLowerCase()}</a></li>
        </ul></div>`;
    }).join('')}`;

  el.querySelectorAll('[data-del]').forEach((b) => {
    b.onclick = async () => {
      const entry = store.state.foodEntries.find((e) => e.id === b.dataset.del);
      await store.deleteEntry(b.dataset.del);
      toast(`Deleted ${entry.name}`, { label: 'Undo', run: () => restore(entry) });
    };
  });
}

async function restore(entry) {
  const { put } = await import('../db.js');
  store.state.foodEntries.push(entry);
  await put('foodEntries', entry);
  await store.updateDailyLog(entry.day, {});
}

// ---------------- Add screen ----------------
function chip(item) {
  return `<button class="chip" data-quick="${item.id}"><b>${item.favorite ? '★ ' : ''}${esc(item.name)}</b><small class="num">${int(item.calories)} kcal · P ${int(item.protein)}</small></button>`;
}

function manualForm(v = {}) {
  const f = (name, label, value, mode = 'decimal') => `<label class="field"><span>${label}</span><input name="${name}" inputmode="${mode}" value="${value ?? ''}" placeholder="0" autocomplete="off"></label>`;
  return `<div class="card flush">
      <label class="field"><span>Name</span><input name="name" value="${esc(v.name ?? '')}" placeholder="e.g. Greek yogurt" autocomplete="off" style="text-align:right"></label>
      ${f('calories', 'Calories', v.calories != null ? Math.round(v.calories) : '', 'numeric')}
      ${f('protein', 'Protein (g)', v.protein != null ? Math.round(v.protein) : '')}
      ${f('carbs', 'Carbs (g)', v.carbs != null ? Math.round(v.carbs) : '')}
      ${f('fat', 'Fat (g)', v.fat != null ? Math.round(v.fat) : '')}
      <label class="field"><span>Save as favorite</span><span class="switch"><input type="checkbox" name="favorite" aria-label="Save as favorite"><span></span></span></label>
    </div>`;
}

function readManual(root) {
  const n = (k) => parseNumber(root.querySelector(`[name="${k}"]`).value) ?? 0;
  return {
    name: root.querySelector('[name="name"]').value, calories: Math.round(n('calories')),
    protein: n('protein'), carbs: n('carbs'), fat: n('fat'), favorite: root.querySelector('[name="favorite"]').checked,
  };
}

function renderAdd(el, key, presetMeal) {
  const meal0 = MEALS.includes(location.hash.split('/')[3]) ? location.hash.split('/')[3] : presetMeal ?? suggestedMeal(dateFor(key));
  const favs = store.favorites();
  const rec = store.recents();
  const isToday = key === dayKey();
  const back = () => { location.hash = isToday ? '#food' : `#food/${key}`; };

  el.innerHTML = `
    <a class="back" href="${isToday ? '#food' : `#food/${key}`}">‹ Food</a>
    <h1>Add food</h1>
    ${isToday ? '' : `<p class="muted" style="margin-top:-6px">For ${esc(dateFromKey(key).toLocaleDateString(undefined, { weekday: 'long', month: 'short', day: 'numeric' }))}</p>`}
    <div class="card">${seg('meal', MEALS.map((m) => [m, MEAL_LABEL[m]]), meal0)}</div>

    <input type="search" name="search" placeholder="Search your foods" aria-label="Search your foods" style="width:100%" autocomplete="off">
    <div data-results></div>

    ${favs.length ? `<div class="section-title">Favorites</div><div class="chips">${favs.map(chip).join('')}</div>` : ''}
    ${rec.length ? `<div class="section-title">Recent</div><div class="chips">${rec.map(chip).join('')}</div>` : ''}
    ${!favs.length && !rec.length ? '<p class="small muted" style="margin:12px 4px">Foods you log show up here for one-tap logging next time.</p>' : ''}

    <div class="section-title">✨ Describe your meal</div>
    <div class="card">
      <textarea name="describe" placeholder="e.g. Chipotle chicken burrito bowl with rice, black beans, cheese and guac" aria-label="Describe your meal"></textarea>
      <button class="block" data-estimate style="margin-top:8px">Estimate with Claude</button>
      ${getApiKey() ? '' : '<p class="tiny muted" style="margin-top:6px">Needs your API key in <a href="#settings">Settings</a>.</p>'}
    </div>

    <div class="section-title">Enter manually</div>
    <div data-manual>${manualForm()}</div>
    <button class="primary block" data-log>Log food</button>
    <div style="height:24px"></div>`;

  const meal = () => segValue(el, 'meal') || meal0;
  bindSegs(el, () => {});
  const done = (entry) => {
    toast(`Logged ${entry.name}`, { label: 'Undo', run: () => store.deleteEntry(entry.id) });
    back();
  };

  el.addEventListener('click', async (e) => {
    const q = e.target.closest('[data-quick]');
    if (!q) return;
    const item = store.state.savedFoods.find((f) => f.id === q.dataset.quick);
    if (item) done(await store.quickLog(item, meal(), dateFor(key)));
  });

  const search = el.querySelector('[name="search"]');
  const results = el.querySelector('[data-results]');
  search.oninput = () => {
    const term = search.value.trim().toLowerCase();
    if (!term) { results.innerHTML = ''; return; }
    const hits = store.state.savedFoods.filter((f) => f.key.includes(term)).sort((a, b) => b.uses - a.uses).slice(0, 8);
    results.innerHTML = `<div class="card flush" style="margin-top:8px"><ul class="list">${hits.map((f) => `
        <li><button class="link grow" style="text-align:left;justify-content:flex-start" data-quick="${f.id}">${esc(f.name)}</button>
        <span class="small muted num">${int(f.calories)} kcal</span></li>`).join('')
      || `<li class="small muted">No saved food matches. Fill in the form below to add “${esc(search.value.trim())}”.</li>`}</ul></div>`;
    if (!hits.length) el.querySelector('[name="name"]').value = search.value.trim();
  };

  el.querySelector('[data-log]').onclick = async () => {
    const v = readManual(el);
    if (!v.calories && !v.protein && !v.carbs && !v.fat) return toast('Enter calories or macros first.');
    done(await store.logFood({ ...v, meal: meal(), date: dateFor(key) }));
  };

  el.querySelector('[data-estimate]').onclick = async () => {
    const text = el.querySelector('[name="describe"]').value.trim();
    if (text.length < 3) return toast('Describe what you ate first.');
    busy(true, 'Estimating…');
    try {
      const est = await estimateMeal(text);
      busy(false);
      reviewEstimate(est, meal(), key, done);
    } catch (err) {
      busy(false);
      toast(errorText(err));
    }
  };
}

/** Shows Claude's estimate for review; nothing is saved until the user taps Log. */
function reviewEstimate(est, meal, key, done) {
  openSheet({
    title: 'Review estimate',
    primary: 'Log',
    body: `
      <p class="small muted">Confidence: <b>${esc(est.confidence)}</b>. ${esc(est.notes)}</p>
      <div class="card flush"><ul class="list">${est.items.map((i) => `<li><div class="grow"><div class="title">${esc(i.name)}</div><div class="tiny muted">${esc(i.portion)}</div></div><span class="num small">${int(i.calories)} kcal</span></li>`).join('')}</ul></div>
      <p class="small muted">Adjust anything that looks off before logging.</p>
      ${manualForm({ name: est.mealName, calories: est.calories, protein: est.proteinG, carbs: est.carbsG, fat: est.fatG })}`,
    onMount(d) {
      d.querySelector('[data-sheet-primary]').onclick = async () => {
        const v = readManual(d);
        if (!v.calories) return toast('Calories are needed.');
        closeSheet();
        done(await store.logFood({ ...v, meal, date: dateFor(key), source: 'claude' }));
      };
    },
  });
}
