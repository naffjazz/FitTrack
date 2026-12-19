// Workouts: Claude weekly plan, day details, session logging with a rest timer, weekly check-in.
import * as store from '../store.js';
import { dayKey, addDays, startOfDay, weekdayNumber, WEEKDAY_NAMES, displayWeight, kgFromDisplay, weightUnit, parseNumber, round } from '../units.js';
import { esc, toast, busy, errorText, openSheet, closeSheet } from '../ui.js';
import { generatePlan, getApiKey } from '../claude.js';
import { generationPrompt, adjustmentPrompt, prescription, formatRest, repsText } from '../plan.js';

const units = () => store.state.profile.units;
const fmtW = (kg) => (kg == null ? '' : round(displayWeight(kg, units()), 1));

export function render(el, params) {
  const [sub, arg] = params;
  if (sub === 'day') return renderDay(el, Number(arg));
  if (sub === 'today') return startToday(el);
  if (sub === 'session') return renderSession(el, arg);
  return renderPlan(el);
}

// ---------------- Plan overview ----------------
function weekDone(weekday) {
  // Whether the most recent date with this weekday (within the last 7 days, including today) has a workout.
  const today = startOfDay();
  for (let i = 0; i < 7; i++) {
    const d = addDays(today, -i);
    if (weekdayNumber(d) === weekday) return store.workoutDone(store.dailyLog(dayKey(d)));
  }
  return false;
}

function renderPlan(el) {
  const stored = store.activePlan();
  const p = store.state.profile;
  const todayNum = weekdayNumber(new Date());
  const history = store.state.sessions.filter((s) => s.completedAt).sort((a, b) => b.startedAt - a.startedAt).slice(0, 8);
  const open = store.state.sessions.find((s) => !s.completedAt && dayKey(new Date(s.startedAt)) === dayKey());

  if (!stored) {
    el.innerHTML = `
      <h1>Workouts</h1>
      <div class="card empty" style="text-align:center">
        <div class="big-icon" style="font-size:44px">🏋️</div>
        <h2>No plan yet</h2>
        <p class="muted">Claude writes a one-week plan for your goal (${esc(p.goalType)}), ${p.trainingWeekdays.length} days a week, ${p.sessionMinutes} minutes, using your equipment.</p>
        <button class="primary block" data-generate>✨ Generate my plan</button>
        ${getApiKey() ? '' : '<p class="tiny muted" style="margin-top:8px">Add your API key in <a href="#settings">Settings</a> first.</p>'}
      </div>
      ${historyHTML(history)}`;
    el.querySelector('[data-generate]').onclick = () => generate('new');
    return;
  }

  const plan = stored.plan;
  const due = store.isDueForAdjustment(stored);
  const days = [...plan.days].sort((a, b) => a.weekday - b.weekday);
  el.innerHTML = `
    <div class="header"><h1>Workouts</h1><button class="link" data-regenerate>↻ Regenerate</button></div>
    ${open ? `<a class="card row" href="#workouts/session/${open.id}" style="text-decoration:none;color:inherit;border:2px solid var(--accent)">
      <span style="font-size:24px">⏱️</span><div class="grow"><b>Resume ${esc(open.title)}</b><div class="small muted">Session in progress</div></div><span>›</span></a>` : ''}
    ${due ? `<div class="card" style="border:2px solid var(--purple)">
      <h3>📅 Weekly check-in</h3>
      <p class="small muted">Your plan is a week old. Claude can adjust it based on what you logged, your adherence and your weight trend. You review the changes before anything is replaced.</p>
      <button class="primary block" data-adjust>Review adjustments</button></div>` : ''}
    <div class="card">
      <h2>${esc(plan.planName)}</h2>
      <p class="small muted">${esc(plan.summary)}</p>
      ${plan.changesFromLastWeek && plan.changesFromLastWeek !== 'First week' ? `<p class="small"><b>This week:</b> ${esc(plan.changesFromLastWeek)}</p>` : ''}
      <details><summary class="small">Progression</summary><p class="small muted">${esc(plan.progressionNotes)}</p></details>
      <p class="tiny muted">Created ${new Date(stored.createdAt).toLocaleDateString(undefined, { month: 'short', day: 'numeric' })}${stored.source === 'adjusted' ? ' · weekly adjustment' : ''}</p>
    </div>
    <div class="card flush"><ul class="list">
      ${days.map((d) => `<li>
        <span class="day-badge ${d.weekday === todayNum ? 'today' : ''}">${WEEKDAY_NAMES[d.weekday - 1].slice(0, 3)}</span>
        <a class="grow" href="#workouts/day/${d.weekday}" style="text-decoration:none;color:inherit">
          <div class="title">${esc(d.title)}</div>
          <div class="tiny muted">${d.exercises.length} exercises · ~${d.estimatedMinutes} min${d.conditioning ? ' · conditioning' : ''}</div></a>
        ${weekDone(d.weekday) ? '<span title="Done this week">✅</span>' : '<span class="muted">›</span>'}
      </li>`).join('')}
    </ul></div>
    ${days.some((d) => d.weekday === todayNum) && !open && !store.workoutDone(store.dailyLog(dayKey())) ? '<a class="btn primary block" href="#workouts/today">Start today\'s workout</a>' : ''}
    ${historyHTML(history)}`;

  el.querySelector('[data-regenerate]').onclick = () => {
    if (confirm('Replace your current plan with a new one from Claude?')) generate('new');
  };
  el.querySelector('[data-adjust]')?.addEventListener('click', () => generate('adjust'));
}

function historyHTML(history) {
  if (!history.length) return '';
  return `<div class="section-title">Recent sessions</div><div class="card flush"><ul class="list">
    ${history.map((s) => {
      const sets = s.exercises.reduce((a, e) => a + e.sets.filter((x) => x.done).length, 0);
      return `<li><a class="grow" href="#workouts/session/${s.id}" style="text-decoration:none;color:inherit">
        <div class="title">${esc(s.title)}</div>
        <div class="tiny muted">${new Date(s.startedAt).toLocaleDateString(undefined, { weekday: 'short', month: 'short', day: 'numeric' })} · ${sets} sets</div></a><span class="muted">›</span></li>`;
    }).join('')}</ul></div>`;
}

async function generate(mode) {
  const p = store.planSnapshot();
  const history = store.historySummary();
  const current = store.activePlan();
  busy(true, mode === 'adjust' ? 'Reviewing your week…' : 'Writing your plan…');
  try {
    const prompt = mode === 'adjust' ? adjustmentPrompt(p, current.plan, history) : generationPrompt(p, history);
    const plan = await generatePlan(prompt, p);
    busy(false);
    if (mode === 'adjust') proposeAdjustment(plan);
    else { await store.activatePlan(plan, 'generated'); toast('New plan ready.'); }
  } catch (e) {
    busy(false);
    toast(errorText(e));
  }
}

function proposeAdjustment(plan) {
  openSheet({
    title: 'Proposed plan',
    primary: 'Accept',
    body: `<div class="card"><h3>What changed</h3><p class="small">${esc(plan.changesFromLastWeek)}</p></div>
      ${[...plan.days].sort((a, b) => a.weekday - b.weekday).map((d) => `<div class="section-title">${WEEKDAY_NAMES[d.weekday - 1]} · ${esc(d.title)}</div>
        <div class="card flush"><ul class="list">${d.exercises.map((ex) => `<li><div class="grow"><div class="title">${esc(ex.name)}</div>
          <div class="tiny muted">${prescription(ex)}${ex.targetWeightKg != null ? ` · ${fmtW(ex.targetWeightKg)} ${weightUnit(units())}` : ''}</div></div></li>`).join('')}</ul></div>`).join('')}
      <button class="block" data-keep style="margin-top:8px">Keep my current plan</button>`,
    onMount(d) {
      d.querySelector('[data-sheet-primary]').onclick = async () => { closeSheet(); await store.activatePlan(plan, 'adjusted'); toast('Plan updated for this week.'); };
      d.querySelector('[data-keep]').onclick = async () => {
        // Keep the current plan but restart its week so the check-in doesn't nag again today.
        const cur = store.activePlan();
        closeSheet();
        await store.activatePlan(cur.plan, cur.source);
        toast('Kept your current plan.');
      };
    },
  });
}

// ---------------- Day detail ----------------
function renderDay(el, weekday) {
  const stored = store.activePlan();
  const day = stored?.plan.days.find((d) => d.weekday === weekday);
  if (!day) { location.hash = '#workouts'; return; }
  const isToday = weekday === weekdayNumber(new Date());
  el.innerHTML = `
    <a class="back" href="#workouts">‹ Plan</a>
    <h1>${esc(day.title)}</h1>
    <p class="muted">${WEEKDAY_NAMES[weekday - 1]} · ${esc(day.focus)} · ~${day.estimatedMinutes} min</p>
    <div class="card"><h3>Warm-up</h3><p class="small">${esc(day.warmup)}</p></div>
    <div class="card flush"><ul class="list">
      ${day.exercises.map((ex) => {
        const last = store.lastPerformance(ex.name);
        return `<li><div class="grow">
          <div class="title">${esc(ex.name)}</div>
          <div class="small muted">${prescription(ex)} · ${ex.rir} RIR${ex.targetWeightKg != null ? ` · ${fmtW(ex.targetWeightKg)} ${weightUnit(units())}` : ''}</div>
          ${ex.notes ? `<div class="tiny muted">${esc(ex.notes)}</div>` : ''}
          ${last ? `<div class="tiny" style="color:var(--purple)">Last time: ${esc(lastText(last))}</div>` : ''}
        </div></li>`;
      }).join('')}
    </ul></div>
    ${day.conditioning ? `<div class="card"><h3>Conditioning · ${day.conditioning.durationMinutes} min</h3><p class="small"><b>${esc(day.conditioning.type)}</b>: ${esc(day.conditioning.details)}</p></div>` : ''}
    <button class="primary block" data-start>${isToday ? 'Start workout' : 'Start this workout now'}</button>
    <div style="height:16px"></div>`;
  el.querySelector('[data-start]').onclick = async () => {
    const s = await store.startSession(day, stored);
    location.hash = `#workouts/session/${s.id}`;
  };
}

const lastText = (ex) => ex.sets.filter((s) => s.done).map((s) => `${s.weightKg != null ? fmtW(s.weightKg) : 'BW'}×${s.reps ?? 0}`).join(', ');

async function startToday(el) {
  const open = store.state.sessions.find((s) => !s.completedAt && dayKey(new Date(s.startedAt)) === dayKey());
  if (open) { location.replace(`#workouts/session/${open.id}`); return; }
  const stored = store.activePlan();
  const day = stored?.plan.days.find((d) => d.weekday === weekdayNumber(new Date()));
  if (!day) { location.replace('#workouts'); return; }
  el.innerHTML = '<p class="muted">Starting…</p>';
  const s = await store.startSession(day, stored);
  location.replace(`#workouts/session/${s.id}`);
}

// ---------------- Session ----------------
let rest = { end: 0, total: 0, timer: null };

function renderSession(el, id) {
  const s = store.state.sessions.find((x) => x.id === id);
  if (!s) { location.hash = '#workouts'; return; }
  const finished = !!s.completedAt;
  const u = weightUnit(units());
  const doneSets = () => s.exercises.reduce((a, e) => a + e.sets.filter((x) => x.done).length, 0);
  const totalSets = s.exercises.reduce((a, e) => a + e.sets.length, 0);

  el.innerHTML = `
    <a class="back" href="#workouts">‹ Plan</a>
    <div class="header"><h1>${esc(s.title)}</h1></div>
    <p class="muted">${new Date(s.startedAt).toLocaleDateString(undefined, { weekday: 'long', month: 'short', day: 'numeric' })}
      · <span data-progress>${doneSets()}/${totalSets}</span> sets${finished ? ' · finished' : ''}</p>
    ${s.exercises.map((ex, ei) => {
      const last = store.lastPerformance(ex.name, s.startedAt);
      return `<div class="card">
        <div class="row between"><h3>${esc(ex.name)}</h3><span class="tiny muted">rest ${formatRest(ex.restSeconds)}</span></div>
        <div class="small muted">Target ${ex.targetSets} × ${repsText(ex)}${ex.notes ? ` · ${esc(ex.notes)}` : ''}</div>
        ${last ? `<div class="tiny" style="color:var(--purple);margin-top:2px">Last time: ${esc(lastText(last))}</div>` : ''}
        <div class="row tiny muted" style="margin-top:10px;padding:0 4px"><span style="width:28px">Set</span><span style="flex:1;text-align:center">${u}</span><span style="flex:1;text-align:center">Reps</span><span style="width:44px"></span></div>
        ${ex.sets.map((set, si) => `<div class="set-row ${set.done ? 'done' : ''}" data-set="${ei}.${si}">
          <span style="width:28px" class="num">${si + 1}</span>
          <input inputmode="decimal" data-w aria-label="Weight, set ${si + 1}" value="${fmtW(set.weightKg)}" placeholder="BW">
          <input inputmode="numeric" data-r aria-label="Reps, set ${si + 1}" value="${set.reps ?? ''}" placeholder="${ex.repsHigh}">
          <button class="set-check ${set.done ? 'on' : ''}" data-done aria-pressed="${set.done}" aria-label="Set ${si + 1} done">✓</button>
        </div>`).join('')}
        <div class="row" style="margin-top:6px"><button class="link small" data-addset="${ei}">＋ Add set</button></div>
      </div>`;
    }).join('')}
    ${finished
      ? '<button class="danger block" data-delete>Delete session</button>'
      : '<button class="primary block" data-finish>Finish workout</button><button class="link block" data-discard style="margin-top:6px">Discard session</button>'}
    <div class="rest-bar" data-rest hidden>
      <div class="grow"><div class="tiny muted">Rest</div><div class="rest-time num" data-rest-time>0:00</div></div>
      <button data-rest-add>+30s</button><button class="primary" data-rest-skip>Skip</button>
    </div>
    <div style="height:90px"></div>`;

  const setAt = (row) => { const [ei, si] = row.dataset.set.split('.').map(Number); return [s.exercises[ei], s.exercises[ei].sets[si], si]; };

  el.addEventListener('change', (e) => {
    const row = e.target.closest('[data-set]');
    if (!row) return;
    const [ex, set, si] = setAt(row);
    if (e.target.matches('[data-w]')) {
      const v = parseNumber(e.target.value);
      set.weightKg = v == null ? null : kgFromDisplay(v, units());
      // Carry a new weight forward to later sets that haven't been done yet.
      ex.sets.slice(si + 1).forEach((x, i) => {
        if (!x.done) { x.weightKg = set.weightKg; const inp = el.querySelector(`[data-set="${row.dataset.set.split('.')[0]}.${si + 1 + i}"] [data-w]`); if (inp) inp.value = fmtW(set.weightKg); }
      });
    }
    if (e.target.matches('[data-r]')) { const v = parseInt(e.target.value, 10); set.reps = Number.isFinite(v) && v >= 0 ? v : null; }
    store.saveSession(s);
  });

  el.addEventListener('click', async (e) => {
    const doneBtn = e.target.closest('[data-done]');
    if (doneBtn) {
      const row = doneBtn.closest('[data-set]');
      const [ex, set] = setAt(row);
      set.done = !set.done;
      if (set.done && set.reps == null) { set.reps = ex.repsHigh; row.querySelector('[data-r]').value = ex.repsHigh; }
      row.classList.toggle('done', set.done);
      doneBtn.classList.toggle('on', set.done);
      doneBtn.setAttribute('aria-pressed', String(set.done));
      el.querySelector('[data-progress]').textContent = `${doneSets()}/${totalSets}`;
      store.saveSession(s);
      if (set.done && !finished && ex.restSeconds > 0) startRest(el, ex.restSeconds);
      return;
    }
    const add = e.target.closest('[data-addset]');
    if (add) {
      const ex = s.exercises[Number(add.dataset.addset)];
      const prev = ex.sets[ex.sets.length - 1];
      ex.sets.push({ id: crypto.randomUUID(), weightKg: prev?.weightKg ?? null, reps: null, done: false });
      await store.saveSession(s);
      renderSession(freshIn(el), id);
    }
  });

  el.querySelector('[data-finish]')?.addEventListener('click', async () => {
    if (!doneSets() && !confirm('No sets are checked off. Finish anyway?')) return;
    stopRest(el);
    await store.finishSession(s);
    toast('Workout logged. Nice work! 💪');
    location.hash = '#workouts';
  });
  el.querySelector('[data-discard]')?.addEventListener('click', async () => {
    if (!confirm('Discard this session? Logged sets will be lost.')) return;
    stopRest(el);
    await store.deleteSession(s.id);
    location.hash = '#workouts';
  });
  el.querySelector('[data-delete]')?.addEventListener('click', async () => {
    if (!confirm('Delete this session from your history?')) return;
    await store.deleteSession(s.id);
    location.hash = '#workouts';
  });
  el.querySelector('[data-rest-add]').onclick = () => { rest.end += 30000; rest.total += 30; tick(el); };
  el.querySelector('[data-rest-skip]').onclick = () => stopRest(el);
  if (rest.end > Date.now()) startRest(el, 0);
}

/** Replaces `el` with an empty sibling so the session can re-render without stacking listeners. */
function freshIn(el) {
  const next = document.createElement('div');
  el.replaceWith(next);
  return next;
}

function startRest(el, seconds) {
  if (seconds) { rest.end = Date.now() + seconds * 1000; rest.total = seconds; }
  clearInterval(rest.timer);
  rest.timer = setInterval(() => tick(el), 250);
  tick(el);
}

function tick(el) {
  const bar = el.querySelector('[data-rest]');
  if (!bar || !el.isConnected) { clearInterval(rest.timer); return; }
  const left = Math.max(0, Math.ceil((rest.end - Date.now()) / 1000));
  bar.hidden = false;
  el.querySelector('[data-rest-time]').textContent = formatRest(left);
  if (left <= 0) {
    stopRest(el);
    navigator.vibrate?.([200, 100, 200]);
    toast('Rest over. Next set!');
  }
}

function stopRest(el) {
  clearInterval(rest.timer);
  rest.end = 0;
  const bar = el.querySelector('[data-rest]');
  if (bar) bar.hidden = true;
}
