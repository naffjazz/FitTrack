// Today: calorie/macro rings, daily goals checklist, streak, water, steps, active energy, workout.
import * as store from '../store.js';
import { dayKey, addDays, dateFromKey, weekdayNumber, parseNumber } from '../units.js';
import { esc, int, ring, bar, COLORS, openSheet, closeSheet, toast } from '../ui.js';
import { GOAL_KINDS, currentStreak, bestStreak, calorieBonus } from '../goals.js';

export function render(el, params) {
  const today = dayKey();
  const key = params[0] && /^\d{4}-\d{2}-\d{2}$/.test(params[0]) && params[0] <= today ? params[0] : today;
  const isToday = key === today;
  const p = store.state.profile;
  const log = store.dailyLog(key);
  const t = store.totals(store.entriesOn(key));
  const bonus = calorieBonus(log.activeKcal, p);
  const budget = p.calorieTarget + bonus;
  const left = budget - t.calories;
  const statuses = store.goalStatuses(key);
  const met = statuses.filter((s) => s.met).length;
  const days = store.metDays();
  const streak = currentStreak(days);
  const best = bestStreak(days);
  const training = p.trainingWeekdays.includes(weekdayNumber(dateFromKey(key)));
  const plan = store.activePlan();
  const planDay = plan?.plan.days.find((d) => d.weekday === weekdayNumber(dateFromKey(key)));
  const water = p.waterGoalGlasses || 8;
  const dateLabel = dateFromKey(key).toLocaleDateString(undefined, { weekday: 'long', month: 'short', day: 'numeric' });
  const prev = dayKey(addDays(dateFromKey(key), -1));
  const next = dayKey(addDays(dateFromKey(key), 1));

  const macro = (label, eaten, target, color) => `<div>
      ${ring(target ? eaten / target : 0, color, 76, 8, `<b class="num">${int(eaten)}</b><span class="tiny muted">/${int(target)}g</span>`)}
      <div class="small" style="margin-top:4px">${label}</div></div>`;

  el.innerHTML = `
    <div class="header">
      <h1>${isToday ? 'Today' : esc(dateLabel.split(',')[0])}</h1>
      <div class="actions">
        <a class="btn" href="#today/${prev}" aria-label="Previous day">‹</a>
        ${isToday ? '' : `<a class="btn" href="#today/${next === today ? '' : next}" aria-label="Next day">›</a>`}
      </div>
    </div>
    <p class="muted" style="margin-top:-6px">${esc(dateLabel)}${isToday ? '' : ' · <a href="#today">Back to today</a>'}</p>

    <div class="card">
      <div class="summary">
        ${ring(budget ? t.calories / budget : 0, COLORS.calories, 140, 14,
          `<span class="big num ${left < 0 ? 'over' : ''}">${int(Math.abs(left))}</span><span class="stat-label">${left < 0 ? 'kcal over' : 'kcal left'}</span>`)}
        <div class="grow stack">
          <div><div class="stat-label">Eaten</div><div class="stat-value num">${int(t.calories)} kcal</div></div>
          <div><div class="stat-label">Budget</div><div class="stat-value num">${int(budget)} kcal</div>
            ${bonus ? `<div class="tiny muted">${int(p.calorieTarget)} + ${int(bonus)} from activity</div>` : ''}</div>
        </div>
      </div>
      <div class="macro-rings">
        ${macro('Protein', t.protein, p.proteinTargetG, COLORS.protein)}
        ${macro('Carbs', t.carbs, p.carbTargetG, COLORS.carbs)}
        ${macro('Fat', t.fat, p.fatTargetG, COLORS.fat)}
      </div>
      <a class="btn primary block" style="margin-top:16px" href="#food/add${isToday ? '' : `/${key}`}">＋ Log food</a>
    </div>

    <div class="card">
      <div class="row between">
        <h2 style="margin:0">Daily goals</h2>
        <span class="small muted num">${met}/${statuses.length}</span>
      </div>
      <div class="row" style="margin:8px 0 4px">
        <span style="font-size:22px">🔥</span>
        <div><b class="num">${streak}-day streak</b><div class="tiny muted">Best: ${best} ${best === 1 ? 'day' : 'days'}. A day counts when every goal is met.</div></div>
      </div>
      ${statuses.length ? statuses.map((s) => `
        <div class="goal ${s.met ? 'done' : ''}">
          <button class="check ${s.met ? 'on' : ''}" data-goal="${s.goal.id}" aria-pressed="${s.met}" aria-label="${esc(s.goal.title)}">✓</button>
          <span aria-hidden="true">${GOAL_KINDS[s.goal.kind]?.icon ?? '✅'}</span>
          <div class="grow">
            <div class="goal-title">${esc(s.goal.title)}</div>
            ${s.detail ? `<div class="tiny muted">${esc(s.detail)}</div>` : ''}
            ${s.goal.kind !== 'custom' && s.goal.kind !== 'workout' && !s.met ? `<div style="margin-top:4px">${bar(s.progress, 'var(--accent)')}</div>` : ''}
          </div>
        </div>`).join('') : '<p class="muted">No goals turned on. Add some in Settings.</p>'}
      <p class="tiny muted" style="margin-top:8px">Goals check themselves from your logs. Tap a circle to check one off by hand.</p>
    </div>

    <div class="card">
      <div class="row between">
        <div><h3>💧 Water</h3><div class="small muted num">${log.water} / ${water} glasses</div></div>
        <div class="stepper">
          <button data-water="-1" aria-label="Remove a glass" ${log.water <= 0 ? 'disabled' : ''}>−</button>
          <button data-water="1" aria-label="Add a glass" class="primary">＋</button>
        </div>
      </div>
      <div style="margin-top:10px">${bar(log.water / water, COLORS.water)}</div>
    </div>

    <div class="card flush">
      <ul class="list">
        <li><span>🚶</span><div class="grow"><div class="title">Steps</div><div class="tiny muted">From your phone's Health app or watch</div></div>
          <button class="link num" data-edit="steps">${log.steps ? int(log.steps) : 'Add'}</button></li>
        <li><span>⚡️</span><div class="grow"><div class="title">Active calories</div>
          <div class="tiny muted">${p.addActiveCalories ? `${Math.round((p.eatBackFraction ?? 0.5) * 100)}% is added to your budget` : 'Not added to your budget (Settings)'}</div></div>
          <button class="link num" data-edit="activeKcal">${log.activeKcal ? `${int(log.activeKcal)} kcal` : 'Add'}</button></li>
      </ul>
    </div>

    <div class="card">
      <div class="row between">
        <div class="grow">
          <h3>🏋️ ${training ? 'Training day' : 'Rest day'}</h3>
          <div class="small muted">${store.workoutDone(log) ? 'Workout done ✓'
            : planDay ? esc(planDay.title) : training ? 'No plan yet. Generate one in Workouts.' : 'Recover well.'}</div>
        </div>
        ${isToday && planDay && !store.workoutDone(log) ? '<a class="btn primary" href="#workouts/today">Start</a>' : ''}
      </div>
      <label class="row between" style="margin-top:12px">
        <span class="small">I worked out ${isToday ? 'today' : 'this day'}</span>
        <span class="switch"><input type="checkbox" data-manual-workout ${log.manualWorkout || log.appWorkout ? 'checked' : ''} ${log.appWorkout ? 'disabled' : ''} aria-label="Mark workout done"><span></span></span>
      </label>
      ${log.appWorkout ? '<div class="tiny muted">Marked done by a logged session.</div>' : ''}
    </div>`;

  el.querySelectorAll('[data-goal]').forEach((b) => {
    b.onclick = () => {
      const id = b.dataset.goal;
      const ids = new Set(log.manualGoalIds);
      if (ids.has(id)) ids.delete(id); else if (b.getAttribute('aria-pressed') !== 'true') ids.add(id);
      else return toast('This goal is met from your logs.');
      store.updateDailyLog(key, { manualGoalIds: [...ids] });
    };
  });
  el.querySelectorAll('[data-water]').forEach((b) => {
    b.onclick = () => store.updateDailyLog(key, { water: Math.max(0, log.water + Number(b.dataset.water)) });
  });
  el.querySelector('[data-manual-workout]').onchange = (e) => store.updateDailyLog(key, { manualWorkout: e.target.checked });
  el.querySelectorAll('[data-edit]').forEach((b) => { b.onclick = () => editNumber(key, b.dataset.edit, log); });
}

function editNumber(key, field, log) {
  const steps = field === 'steps';
  openSheet({
    title: steps ? 'Steps' : 'Active calories',
    primary: 'Save',
    body: `<div class="card flush"><label class="field"><span>${steps ? 'Steps' : 'Active energy (kcal)'}</span>
      <input name="v" inputmode="numeric" value="${log[field] || ''}" autofocus></label></div>
      <p class="small muted">${steps ? 'Copy the number from the Health app (Browse → Activity → Steps).'
        : 'Copy “Active Energy” from the Health app or your watch. Only part of it is added to your budget, since trackers tend to overestimate.'}</p>`,
    onMount(d) {
      const input = d.querySelector('[name="v"]');
      const save = () => {
        const v = parseNumber(input.value) ?? 0;
        if (v < 0 || v > (steps ? 100000 : 5000)) return toast('That number looks off.');
        store.updateDailyLog(key, { [field]: Math.round(v) });
        closeSheet();
      };
      d.querySelector('[data-sheet-primary]').onclick = save;
      input.onkeydown = (e) => { if (e.key === 'Enter') save(); };
      setTimeout(() => input.focus(), 50);
    },
  });
}
