// Settings: profile, units, goals, calories, reminders, Claude API key, saved foods, backup, appearance.
import * as store from '../store.js';
import { formHTML, bindForm } from './profile-form.js';
import { esc, int, seg, bindSegs, toggle, toast, busy, errorText, download, openSheet, closeSheet } from '../ui.js';
import { getApiKey, setApiKey, clearApiKey, maskedKey, testConnection, MODEL } from '../claude.js';
import { GOAL_KINDS } from '../goals.js';
import { GOALS } from '../nutrition.js';
import { formatWeight, formatHeight, dateFromKey, dayKey, parseNumber } from '../units.js';

// ---- Theme (applied as soon as the module loads) ----
const THEME_KEY = 'fittrack.theme';
const getTheme = () => { try { return localStorage.getItem(THEME_KEY) || 'system'; } catch { return 'system'; } };
function applyTheme(t) {
  if (t === 'system') document.documentElement.removeAttribute('data-theme');
  else document.documentElement.setAttribute('data-theme', t);
}
applyTheme(getTheme());

export function render(el, params) {
  if (params[0] === 'profile') return renderProfile(el);
  if (params[0] === 'goals') return renderGoals(el);
  if (params[0] === 'foods') return renderFoods(el);
  return renderMain(el);
}

function renderMain(el) {
  const p = store.state.profile;
  const key = maskedKey();
  const notif = 'Notification' in window ? Notification.permission : 'unsupported';
  el.innerHTML = `
    <h1>Settings</h1>

    <div class="section-title">Profile & targets</div>
    <a class="card row" href="#settings/profile" style="text-decoration:none;color:inherit">
      <div class="grow">
        <div class="title"><b>${esc(GOALS[p.goalType])}</b>: ${formatWeight(p.weightKg, p.units)} → ${formatWeight(p.goalWeightKg, p.units)}</div>
        <div class="small muted">${int(p.calorieTarget)} kcal · P ${p.proteinTargetG} g · C ${p.carbTargetG} g · F ${p.fatTargetG} g</div>
        <div class="tiny muted">${p.age} y · ${formatHeight(p.heightCm, p.units)} · by ${dateFromKey(p.targetDate).toLocaleDateString(undefined, { month: 'short', day: 'numeric', year: 'numeric' })}</div>
      </div><span class="muted">›</span></a>

    <div class="card flush">
      <div style="padding:12px 16px"><div class="small muted" style="margin-bottom:6px">Units</div>${seg('units', [['imperial', 'lb / ft'], ['metric', 'kg / cm']], p.units)}</div>
      <div style="padding:12px 16px;border-top:1px solid var(--line)"><div class="small muted" style="margin-bottom:6px">Appearance</div>${seg('theme', [['system', 'System'], ['light', 'Light'], ['dark', 'Dark']], getTheme())}</div>
    </div>

    <div class="section-title">Goals</div>
    <div class="card flush"><ul class="list">
      <li><a href="#settings/goals" class="grow" style="text-decoration:none;color:inherit">Daily goals checklist</a><span class="muted small">${store.state.goals.filter((g) => g.enabled).length} on ›</span></li>
      <li><div class="grow">Water goal<div class="tiny muted">250 ml glasses</div></div>
        <div class="stepper"><button data-water="-1" aria-label="Fewer glasses">−</button><b class="num" style="min-width:28px;text-align:center">${p.waterGoalGlasses ?? 8}</b><button data-water="1" aria-label="More glasses">＋</button></div></li>
    </ul></div>

    <div class="section-title">Calorie budget</div>
    <div class="card flush">
      <label class="field"><span>Add back active calories</span>${toggle('addActive', p.addActiveCalories, 'Add back active calories')}</label>
      <div style="padding:12px 16px;border-top:1px solid var(--line)" ${p.addActiveCalories ? '' : 'hidden'}>
        <div class="small muted" style="margin-bottom:6px">Share added to your budget</div>
        ${seg('eatBack', [['0.25', '25%'], ['0.5', '50%'], ['0.75', '75%'], ['1', '100%']], String(p.eatBackFraction ?? 0.5))}
      </div>
    </div>
    <p class="tiny muted" style="margin:6px 16px">Watches tend to overestimate exercise calories, so 50% is a sensible default.</p>

    <div class="section-title">Workout reminder</div>
    <div class="card flush">
      <label class="field"><span>Remind me on training days</span>${toggle('reminders', p.remindersEnabled, 'Workout reminders')}</label>
      <label class="field"><span>If no workout by</span><input type="time" name="reminderTime" value="${esc(p.reminderTime || '18:00')}"></label>
      ${notif === 'default' ? '<div style="padding:10px 16px;border-top:1px solid var(--line)"><button class="block" data-notif>Allow notifications</button></div>' : ''}
    </div>
    <p class="tiny muted" style="margin:6px 16px">Web apps can't schedule background alarms, so the reminder shows when FitTrack is open or reopened after that time.
      ${notif === 'denied' ? 'Notifications are blocked for this site in your settings.' : ''}${notif === 'unsupported' ? 'On iPhone, notifications need the app added to your Home Screen.' : ''}</p>

    <div class="section-title">Claude API</div>
    <div class="card">
      ${key ? `<div class="row between"><div><div class="small muted">Saved key</div><code>${esc(key)}</code></div>
          <div class="row"><button data-test>Test</button><button class="danger" data-remove>Remove</button></div></div>`
        : `<label class="small muted" for="apikey">Paste your Anthropic API key</label>
          <div class="row" style="margin-top:6px"><input id="apikey" type="password" name="apikey" placeholder="sk-ant-…" autocomplete="off" class="grow" style="width:auto;text-align:left">
          <button class="primary" data-save-key>Save</button></div>`}
      <p class="tiny muted" style="margin-top:10px">Used for workout plans and meal estimates (model ${esc(MODEL)}). The key is stored only in this browser on this device and is sent only to api.anthropic.com. Use a key with a spending limit set in the Anthropic Console.</p>
    </div>

    <div class="section-title">Food</div>
    <div class="card flush"><ul class="list">
      <li><a href="#settings/foods" class="grow" style="text-decoration:none;color:inherit">Saved foods</a><span class="muted small">${store.state.savedFoods.length} ›</span></li>
    </ul></div>

    <div class="section-title">Your data</div>
    <div class="card flush"><ul class="list">
      <li><button class="link" data-export>Export backup (JSON)</button></li>
      <li><label class="link" style="color:var(--accent);cursor:pointer;padding:6px 8px">Restore from backup…<input type="file" accept="application/json,.json" data-import hidden></label></li>
      <li><button class="link danger" data-reset style="color:var(--danger)">Delete all data</button></li>
    </ul></div>
    <p class="tiny muted" style="margin:6px 16px">Everything is stored on this device. Safari may clear website data that hasn't been used for a while, so export a backup now and then.</p>
    <p class="tiny muted" style="margin:16px;text-align:center">FitTrack web · works offline</p>`;

  bindSegs(el, async (name, value) => {
    if (name === 'theme') { try { localStorage.setItem(THEME_KEY, value); } catch { /* private mode */ } applyTheme(value); return; }
    if (name === 'units') await store.updateProfile({ units: value });
    if (name === 'eatBack') await store.updateProfile({ eatBackFraction: Number(value) });
  });
  el.querySelectorAll('[data-water]').forEach((b) => {
    b.onclick = async () => {
      const n = Math.min(20, Math.max(1, (p.waterGoalGlasses ?? 8) + Number(b.dataset.water)));
      const goal = store.state.goals.find((g) => g.kind === 'water');
      if (goal) await store.saveGoal({ ...goal, target: n });
      await store.updateProfile({ waterGoalGlasses: n });
    };
  });
  el.querySelector('[name="addActive"]').onchange = (e) => store.updateProfile({ addActiveCalories: e.target.checked });
  el.querySelector('[name="reminders"]').onchange = (e) => store.updateProfile({ remindersEnabled: e.target.checked });
  el.querySelector('[name="reminderTime"]').onchange = (e) => { if (e.target.value) store.updateProfile({ reminderTime: e.target.value }); };
  el.querySelector('[data-notif]')?.addEventListener('click', async () => {
    const r = await Notification.requestPermission();
    toast(r === 'granted' ? 'Notifications allowed.' : 'Notifications not allowed.');
    renderMain(replace(el));
  });

  el.querySelector('[data-save-key]')?.addEventListener('click', async () => {
    const v = el.querySelector('[name="apikey"]').value.trim();
    if (!v.startsWith('sk-ant-')) return toast('That doesn’t look like an Anthropic API key (sk-ant-…).');
    setApiKey(v);
    renderMain(replace(el));
    await runTest();
  });
  el.querySelector('[data-test]')?.addEventListener('click', runTest);
  el.querySelector('[data-remove]')?.addEventListener('click', () => {
    if (!confirm('Remove the saved API key from this device?')) return;
    clearApiKey();
    renderMain(replace(el));
  });

  el.querySelector('[data-export]').onclick = async () => {
    download(`fittrack-backup-${dayKey()}.json`, JSON.stringify(await store.exportData(), null, 1));
    toast('Backup downloaded.');
  };
  el.querySelector('[data-import]').onchange = async (e) => {
    const file = e.target.files[0];
    if (!file) return;
    if (!confirm('Replace everything on this device with the backup?')) return;
    try {
      await store.importData(JSON.parse(await file.text()));
      toast('Backup restored.');
    } catch (err) { toast(errorText(err)); }
  };
  el.querySelector('[data-reset]').onclick = async () => {
    if (!confirm('Delete all FitTrack data on this device? This cannot be undone. (Your API key stays unless you remove it.)')) return;
    await store.resetAll();
    location.hash = '#today';
  };
}

async function runTest() {
  busy(true, 'Testing connection…');
  try { await testConnection(); busy(false); toast('Connected to Claude ✓'); } catch (e) { busy(false); toast(errorText(e)); }
}

const replace = (el) => { const n = document.createElement('div'); el.replaceWith(n); return n; };

// ---------------- Profile ----------------
function renderProfile(el) {
  const p = store.state.profile;
  const base = { ...p, goalType: p.goalTypeAuto ? '' : p.goalType };
  el.innerHTML = `
    <a class="back" href="#settings">‹ Settings</a>
    <h1>Profile & goals</h1>
    <div data-form-host>${formHTML(base)}</div>
    <button class="primary block" data-save>Save</button>
    <div style="height:24px"></div>`;
  const save = el.querySelector('[data-save]');
  const get = bindForm(el, base, (ok) => { save.disabled = !ok; });
  save.onclick = async () => {
    const { draft, errors } = get();
    if (errors.length) return toast(errors[0]);
    const { goalTypeChoice, ...profile } = draft;
    profile.goalTypeAuto = !goalTypeChoice;
    const weightChanged = Math.abs(profile.weightKg - p.weightKg) > 0.05;
    const daysChanged = JSON.stringify(profile.trainingWeekdays) !== JSON.stringify(p.trainingWeekdays);
    await store.saveProfile(profile);
    if (weightChanged) await store.logWeight(profile.weightKg, new Date());
    toast(daysChanged && store.activePlan() ? 'Saved. Regenerate your plan to match the new training days.' : 'Saved.');
    location.hash = '#settings';
  };
}

// ---------------- Goals editor ----------------
function renderGoals(el) {
  const goals = [...store.state.goals].sort((a, b) => a.order - b.order);
  el.innerHTML = `
    <a class="back" href="#settings">‹ Settings</a>
    <div class="header"><h1>Daily goals</h1><button class="primary" data-add>＋ Add</button></div>
    <p class="small muted">Your streak grows on days when every goal that's on is met.</p>
    <div class="card flush"><ul class="list">
      ${goals.map((g, i) => `<li>
        <span aria-hidden="true">${GOAL_KINDS[g.kind]?.icon ?? '✅'}</span>
        <button class="link grow" style="justify-content:flex-start;text-align:left;color:var(--text)" data-edit="${g.id}">
          <span><span class="title">${esc(g.title)}</span>${g.target ? `<br><span class="tiny muted num">${int(g.target)} ${esc(GOAL_KINDS[g.kind]?.unit?.split(' ')[0] ?? '')}</span>` : ''}</span></button>
        <button class="icon" data-move="${g.id}:-1" aria-label="Move up" ${i === 0 ? 'disabled' : ''}>↑</button>
        <button class="icon" data-move="${g.id}:1" aria-label="Move down" ${i === goals.length - 1 ? 'disabled' : ''}>↓</button>
        ${toggle(`on-${g.id}`, g.enabled, `${g.title} on`)}
      </li>`).join('')}
    </ul></div>`;
  el.querySelectorAll('[data-move]').forEach((b) => { b.onclick = () => { const [id, d] = b.dataset.move.split(':'); store.moveGoal(id, Number(d)); }; });
  el.querySelectorAll('input[name^="on-"]').forEach((inp) => {
    inp.onchange = () => { const g = store.state.goals.find((x) => `on-${x.id}` === inp.name); store.saveGoal({ ...g, enabled: inp.checked }); };
  });
  el.querySelectorAll('[data-edit]').forEach((b) => { b.onclick = () => editGoal(store.state.goals.find((g) => g.id === b.dataset.edit)); });
  el.querySelector('[data-add]').onclick = () => editGoal(null);
}

function editGoal(goal) {
  const isNew = !goal;
  const g = goal ?? { id: crypto.randomUUID(), kind: 'custom', title: '', target: 0, enabled: true, order: store.state.goals.length };
  const needsTarget = (k) => ['protein', 'steps', 'water'].includes(k);
  openSheet({
    title: isNew ? 'New goal' : 'Edit goal',
    primary: 'Save',
    body: `<div class="card flush">
        <label class="field"><span>Type</span><select name="kind" ${isNew ? '' : 'disabled'}>${Object.entries(GOAL_KINDS).map(([k, v]) => `<option value="${k}" ${k === g.kind ? 'selected' : ''}>${v.icon} ${esc(v.title)}</option>`).join('')}</select></label>
        <label class="field"><span>Title</span><input name="title" value="${esc(g.title)}" placeholder="e.g. Stretch 10 min" style="text-align:right"></label>
        <label class="field" data-target-row><span>Target</span><span><input name="target" inputmode="numeric" value="${g.target || ''}" placeholder="0"> <span class="tiny muted" data-unit></span></span></label>
      </div>
      <p class="small muted" data-help></p>
      ${isNew ? '' : '<button class="danger block" data-delete>Delete goal</button>'}`,
    onMount(d) {
      const kind = d.querySelector('[name="kind"]');
      const sync = () => {
        const k = kind.value;
        d.querySelector('[data-target-row]').hidden = !needsTarget(k);
        d.querySelector('[data-unit]').textContent = GOAL_KINDS[k].unit ?? '';
        d.querySelector('[data-help]').textContent = k === 'custom' ? 'Custom goals are checked off by hand on the Today screen.'
          : k === 'calories' ? 'Met when you eat 90–105% of your calorie budget.'
          : k === 'workout' ? 'Met when you log a workout; rest days count automatically.'
          : k === 'logMeals' ? 'Met when breakfast, lunch and dinner are all logged.' : 'Checked automatically from your logs.';
        const t = d.querySelector('[name="title"]');
        if (isNew && (!t.value || Object.values(GOAL_KINDS).some((v) => v.title === t.value))) t.value = k === 'custom' ? '' : GOAL_KINDS[k].title;
      };
      kind.onchange = sync;
      sync();
      d.querySelector('[data-sheet-primary]').onclick = async () => {
        const title = d.querySelector('[name="title"]').value.trim();
        if (!title) return toast('Give the goal a title.');
        const target = needsTarget(kind.value) ? Math.round(parseNumber(d.querySelector('[name="target"]').value) ?? 0) : 0;
        if (['steps', 'water'].includes(kind.value) && target <= 0) return toast('Set a target.');
        closeSheet();
        await store.saveGoal({ ...g, kind: kind.value, title, target });
      };
      d.querySelector('[data-delete]')?.addEventListener('click', async () => {
        if (!confirm(`Delete “${g.title}”?`)) return;
        closeSheet();
        await store.deleteGoal(g.id);
      });
    },
  });
}

// ---------------- Saved foods ----------------
function renderFoods(el) {
  const foods = [...store.state.savedFoods].sort((a, b) => (b.favorite - a.favorite) || a.name.localeCompare(b.name));
  el.innerHTML = `
    <a class="back" href="#settings">‹ Settings</a>
    <h1>Saved foods</h1>
    <p class="small muted">Foods are saved when you log them. Star a food to pin it to Favorites.</p>
    <div class="card flush"><ul class="list">
      ${foods.length ? foods.map((f) => `<li>
        <button class="icon" data-fav="${f.id}" aria-pressed="${f.favorite}" aria-label="Favorite ${esc(f.name)}" style="color:${f.favorite ? 'var(--warn)' : 'var(--text-2)'}">${f.favorite ? '★' : '☆'}</button>
        <div class="grow"><div class="title">${esc(f.name)}</div><div class="tiny muted num">${int(f.calories)} kcal · P ${int(f.protein)} · C ${int(f.carbs)} · F ${int(f.fat)} · used ${f.uses}×</div></div>
        <button class="icon" data-del="${f.id}" aria-label="Delete ${esc(f.name)}">✕</button></li>`).join('')
        : '<li class="muted">Nothing saved yet.</li>'}
    </ul></div>`;
  el.querySelectorAll('[data-fav]').forEach((b) => { b.onclick = () => store.toggleFavorite(b.dataset.fav); });
  el.querySelectorAll('[data-del]').forEach((b) => { b.onclick = () => { if (confirm('Delete this saved food? Logged entries stay.')) store.deleteSaved(b.dataset.del); }; });
}
