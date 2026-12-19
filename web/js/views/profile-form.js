// Profile & goals form with a live preview of the calorie/macro targets.
// Used by onboarding and by Settings → Profile & goals.
import { esc, seg, segValue } from '../ui.js';
import { ACTIVITY, EXPERIENCE, EQUIPMENT, GOALS, plan, suggestedGoalType, calorieFloor } from '../nutrition.js';
import { parseNumber, kgFromDisplay, displayWeight, weightUnit, feetInchesFromCm, cmFromFeetInches, round, dayKey, addDays, formatWeight, WEEKDAY_SHORT, WEEKDAY_NAMES, dateFromKey } from '../units.js';

export const DEFAULT_PROFILE = {
  units: 'imperial', sex: 'male', age: '', heightCm: 175, weightKg: null, goalWeightKg: null,
  targetDate: dayKey(addDays(new Date(), 112)), activity: 'moderate', experience: 'beginner', equipment: 'gym',
  goalType: null, trainingWeekdays: [2, 4, 6], sessionMinutes: 45,
  addActiveCalories: true, eatBackFraction: 0.5, waterGoalGlasses: 8, waterGlassMl: 250,
  remindersEnabled: true, reminderTime: '18:00',
};

const opt = (value, label, selected) => `<option value="${esc(value)}" ${String(value) === String(selected) ? 'selected' : ''}>${esc(label)}</option>`;

export function formHTML(p) {
  const u = p.units;
  const w = (kg) => (kg == null ? '' : round(displayWeight(kg, u), 1));
  const fi = feetInchesFromCm(p.heightCm || 175);
  const tomorrow = dayKey(addDays(new Date(), 1));
  return `
  <div class="card">${seg('units', [['imperial', 'lb / ft'], ['metric', 'kg / cm']], u)}</div>

  <div class="section-title">About you</div>
  <div class="card flush">
    <label class="field"><span>Age</span><input name="age" inputmode="numeric" value="${esc(p.age)}" placeholder="Years" autocomplete="off"></label>
    <div class="field" style="display:block;padding:10px 16px;border-top:1px solid var(--line)">${seg('sex', [['male', 'Male'], ['female', 'Female']], p.sex)}</div>
    ${u === 'metric'
      ? `<label class="field"><span>Height</span><span><input name="heightCm" inputmode="numeric" value="${Math.round(p.heightCm || 175)}"> cm</span></label>`
      : `<label class="field"><span>Height</span><span class="row">
          <select name="feet" aria-label="Feet">${[4, 5, 6, 7].map((f) => opt(f, `${f} ft`, fi.feet)).join('')}</select>
          <select name="inches" aria-label="Inches">${Array.from({ length: 12 }, (_, i) => opt(i, `${i} in`, fi.inches)).join('')}</select>
        </span></label>`}
    <label class="field"><span>Current weight</span><span><input name="weight" inputmode="decimal" value="${w(p.weightKg)}" placeholder="${weightUnit(u)}"> ${weightUnit(u)}</span></label>
  </div>

  <div class="section-title">Goal</div>
  <div class="card flush">
    <label class="field"><span>Goal</span><select name="goalType">${opt('', 'Auto (from weights)', p.goalType ?? '')}${Object.entries(GOALS).map(([k, v]) => opt(k, v, p.goalType)).join('')}</select></label>
    <label class="field"><span>Goal weight</span><span><input name="goalWeight" inputmode="decimal" value="${w(p.goalWeightKg)}" placeholder="${weightUnit(u)}"> ${weightUnit(u)}</span></label>
    <label class="field"><span>Target date</span><input type="date" name="targetDate" min="${tomorrow}" value="${esc(p.targetDate)}"></label>
  </div>

  <div class="section-title">Activity</div>
  <div class="card flush">
    <label class="field"><span>Activity level</span><select name="activity">${Object.entries(ACTIVITY).map(([k, v]) => opt(k, `${v.label}: ${v.detail}`, p.activity)).join('')}</select></label>
    <div style="padding:10px 16px;border-top:1px solid var(--line)"><div class="small muted" style="margin-bottom:6px">Experience</div>${seg('experience', Object.entries(EXPERIENCE).map(([k, v]) => [k, v.label]), p.experience)}</div>
  </div>
  <p class="small muted" style="margin:6px 16px">Pick your activity outside of logged workouts. Exercise calories can be added back separately.</p>

  <div class="section-title">Training</div>
  <div class="card flush">
    <label class="field"><span>Equipment</span><select name="equipment">${Object.entries(EQUIPMENT).map(([k, v]) => opt(k, v, p.equipment)).join('')}</select></label>
    <div style="padding:10px 16px;border-top:1px solid var(--line)">
      <div class="small muted" style="margin-bottom:8px">Training days (<span data-daycount>${p.trainingWeekdays.length}</span>/week)</div>
      <div class="weekdays" data-weekdays>${[1, 2, 3, 4, 5, 6, 7].map((d) =>
        `<button type="button" data-day="${d}" aria-pressed="${p.trainingWeekdays.includes(d)}" aria-label="${WEEKDAY_NAMES[d - 1]}">${WEEKDAY_SHORT[d - 1].slice(0, 2)}</button>`).join('')}</div>
    </div>
    <label class="field"><span>Session length</span><span><input name="sessionMinutes" type="number" min="15" max="120" step="5" value="${p.sessionMinutes}"> min</span></label>
  </div>

  <div class="section-title">Your daily targets</div>
  <div class="card" data-preview></div>`;
}

/** Reads the form into a profile-shaped draft (metric) plus validation errors. */
export function readForm(root, base) {
  const units = segValue(root, 'units') || base.units;
  const val = (n) => root.querySelector(`[name="${n}"]`)?.value ?? '';
  const age = parseInt(val('age'), 10);
  const heightCm = units === 'metric' ? parseNumber(val('heightCm')) : cmFromFeetInches(Number(val('feet')), Number(val('inches')));
  const wv = parseNumber(val('weight'));
  const gv = parseNumber(val('goalWeight'));
  const weightKg = wv == null ? null : kgFromDisplay(wv, units);
  const goalWeightKg = gv == null ? null : kgFromDisplay(gv, units);
  const days = [...root.querySelectorAll('[data-day][aria-pressed="true"]')].map((b) => Number(b.dataset.day));
  const chosenGoal = val('goalType') || null;

  const errors = [];
  if (!(age >= 13 && age <= 100)) errors.push('Enter an age between 13 and 100.');
  if (!(heightCm >= 120 && heightCm <= 230)) errors.push('Enter a valid height.');
  if (!(weightKg >= 30 && weightKg <= 300)) errors.push('Enter your current weight.');
  if (!(goalWeightKg >= 30 && goalWeightKg <= 300)) errors.push('Enter your goal weight.');
  if (!days.length) errors.push('Pick at least one training day.');
  if (!val('targetDate')) errors.push('Pick a target date.');

  const draft = {
    ...base, units, sex: segValue(root, 'sex') || base.sex, age, heightCm, weightKg, goalWeightKg,
    targetDate: val('targetDate'), activity: val('activity'), experience: segValue(root, 'experience') || base.experience,
    equipment: val('equipment'), trainingWeekdays: days.sort((a, b) => a - b),
    sessionMinutes: Math.min(120, Math.max(15, parseInt(val('sessionMinutes'), 10) || 45)),
    goalTypeChoice: chosenGoal,
  };
  draft.goalType = chosenGoal || (weightKg && goalWeightKg ? suggestedGoalType(weightKg, goalWeightKg) : 'loseFat');
  return { draft, errors };
}

function warnings(p, result) {
  const u = p.units;
  const perWeek = (kg) => formatWeight(Math.abs(kg), u, 2);
  const list = [];
  if (result.goalDirectionMismatch) {
    list.push(p.goalType === 'loseFat'
      ? "Your goal weight isn't below your current weight. Pick a lower goal or a different goal type."
      : "Your goal weight isn't above your current weight. Pick a higher goal or a different goal type.");
  }
  if (result.targetDateInPast) list.push('Your target date is today or in the past.');
  if (result.isRateCapped) list.push(`Hitting your goal by this date needs ${perWeek(result.requestedKgPerWeek)}/week. The safe limit is ${perWeek(result.maxSafeKgPerWeek)}/week, so your target uses that instead.`);
  if (result.calorieFloorApplied) list.push(`Your calories are held at the ${calorieFloor(p.sex)} kcal minimum. That means about ${perWeek(result.plannedKgPerWeek)}/week.`);
  if (result.suggestedTargetDate) list.push(`At a safe pace you'd reach your goal around ${result.suggestedTargetDate.toLocaleDateString(undefined, { month: 'short', day: 'numeric', year: 'numeric' })}.`);
  return list;
}

export function previewHTML(draft, errors) {
  if (errors.length) return errors.map((e) => `<p class="muted small">${esc(e)}</p>`).join('');
  const r = plan(draft);
  const pace = Math.abs(r.plannedKgPerWeek) < 0.01 ? 'Maintain' : `${r.plannedKgPerWeek < 0 ? '−' : '+'}${formatWeight(Math.abs(r.plannedKgPerWeek), draft.units, 2)}/week`;
  const pill = (label, g, color) => `<div class="tile" style="text-align:center;background:color-mix(in srgb, ${color} 15%, transparent)"><div class="v num">${g}g</div><div class="small muted">${label}</div></div>`;
  const warns = warnings(draft, r);
  return `
    <div class="row between"><span>Daily calories</span><strong class="num" style="font-size:22px">${r.calorieTarget} kcal</strong></div>
    <div style="display:grid;grid-template-columns:repeat(3,1fr);gap:8px;margin:12px 0">
      ${pill('Protein', r.proteinG, 'var(--protein)')}${pill('Carbs', r.carbsG, 'var(--carbs)')}${pill('Fat', r.fatG, 'var(--fat)')}
    </div>
    <div class="row between small"><span class="muted">Planned pace</span><span>${pace}</span></div>
    <p class="small muted">Goal type: ${esc(GOALS[draft.goalType])}${draft.goalTypeChoice ? '' : ' (auto)'}</p>
    ${warns.length ? `<div style="margin-top:10px">${warns.map((w) => `<p class="small warn">⚠️ ${esc(w)}</p>`).join('')}
      ${r.suggestedTargetDate ? `<button type="button" class="link" data-suggest="${dayKey(r.suggestedTargetDate)}">Use suggested date</button>` : ''}</div>` : ''}
    <details><summary class="small">How this is calculated</summary>
      <p class="small muted">BMR (Mifflin-St Jeor): ${Math.round(r.bmr)} kcal. TDEE (× ${ACTIVITY[draft.activity].multiplier}): ${Math.round(r.tdee)} kcal.
      Weight change is capped at 1% of body weight per week when losing and 0.25–0.5% when gaining. Calories never go below ${calorieFloor(draft.sex)} kcal.
      Protein is 1.6–2.2 g/kg depending on your goal, fat is about 27% of calories, and carbs fill the rest.</p>
    </details>`;
}

/**
 * Wires the form inside `root` (which must contain a [data-form-host] holding formHTML).
 * Everything is delegated on `root`, so re-rendering the host on a unit switch keeps working.
 * Returns a getter for the current {draft, errors}.
 */
export function bindForm(root, initial, onValidityChange) {
  let base = { ...initial };
  const host = root.querySelector('[data-form-host]');
  const refresh = () => {
    const { draft, errors } = readForm(root, base);
    root.querySelector('[data-preview]').innerHTML = previewHTML(draft, errors);
    root.querySelector('[data-daycount]').textContent = draft.trainingWeekdays.length;
    onValidityChange?.(errors.length === 0);
    return { draft, errors };
  };

  root.addEventListener('input', refresh);
  root.addEventListener('change', refresh);
  root.addEventListener('click', (e) => {
    const day = e.target.closest('[data-day]');
    if (day) { day.setAttribute('aria-pressed', String(day.getAttribute('aria-pressed') !== 'true')); refresh(); return; }
    const s = e.target.closest('[data-suggest]');
    if (s) { root.querySelector('[name="targetDate"]').value = s.dataset.suggest; refresh(); return; }
    const b = e.target.closest('[data-seg] button[data-value]');
    if (!b || !host.contains(b)) return;
    const group = b.closest('[data-seg]');
    if (group.dataset.seg === 'units' && b.dataset.value !== segValue(root, 'units')) {
      // Read the values in the old units first, then re-render converted.
      const { draft } = readForm(root, base);
      base = { ...draft, units: b.dataset.value, goalType: draft.goalTypeChoice };
      host.innerHTML = formHTML(base);
    } else {
      group.querySelectorAll('button').forEach((x) => x.setAttribute('aria-pressed', String(x === b)));
    }
    refresh();
  });
  refresh();
  return () => readForm(root, base);
}

export { dateFromKey };
