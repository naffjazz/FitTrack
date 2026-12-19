// Workout plan JSON schema, validator and prompts (ported from the iOS app).
import { WEEKDAY_NAMES } from './units.js';
import { EQUIPMENT } from './nutrition.js';

export const CATEGORIES = ['compound', 'isolation', 'core', 'conditioning', 'mobility'];
export const GOAL_FOCUSES = ['fat_loss', 'muscle_gain', 'recomp', 'maintenance'];

/** Strict JSON schema sent as output_config.format; the API guarantees replies match it. */
export function planSchema(allowedWeekdays) {
  const string = { type: 'string' };
  const integer = { type: 'integer' };
  const exercise = {
    type: 'object',
    additionalProperties: false,
    required: ['name', 'category', 'sets', 'repsLow', 'repsHigh', 'restSeconds', 'targetWeightKg', 'rir', 'notes'],
    properties: {
      name: string,
      category: { type: 'string', enum: CATEGORIES },
      sets: integer, repsLow: integer, repsHigh: integer, restSeconds: integer,
      targetWeightKg: { anyOf: [{ type: 'number' }, { type: 'null' }] },
      rir: integer,
      notes: string,
    },
  };
  const conditioning = {
    anyOf: [
      { type: 'object', additionalProperties: false, required: ['type', 'durationMinutes', 'details'],
        properties: { type: string, durationMinutes: integer, details: string } },
      { type: 'null' },
    ],
  };
  const day = {
    type: 'object',
    additionalProperties: false,
    required: ['weekday', 'title', 'focus', 'estimatedMinutes', 'warmup', 'exercises', 'conditioning'],
    properties: {
      weekday: { type: 'integer', enum: [...allowedWeekdays].sort((a, b) => a - b) },
      title: string, focus: string, estimatedMinutes: integer, warmup: string,
      exercises: { type: 'array', items: exercise },
      conditioning,
    },
  };
  return {
    type: 'object',
    additionalProperties: false,
    required: ['planName', 'goalFocus', 'summary', 'progressionNotes', 'changesFromLastWeek', 'days'],
    properties: {
      planName: string,
      goalFocus: { type: 'string', enum: GOAL_FOCUSES },
      summary: string, progressionNotes: string, changesFromLastWeek: string,
      days: { type: 'array', items: day },
    },
  };
}

const inRange = (v, lo, hi) => Number.isFinite(v) && v >= lo && v <= hi;

/** Rules the schema can't express. Returns a list of problems (empty = valid). */
export function planProblems(plan, profile) {
  const issues = [];
  const expected = [...profile.trainingWeekdays].sort((a, b) => a - b);
  const got = plan.days.map((d) => d.weekday);
  if (JSON.stringify([...new Set(got)].sort((a, b) => a - b)) !== JSON.stringify(expected)) {
    issues.push(`days must cover exactly weekdays ${JSON.stringify(expected)} (got ${JSON.stringify(got)})`);
  }
  if (new Set(got).size !== got.length) issues.push('each weekday may appear only once');
  if (!plan.planName?.trim()) issues.push('planName is empty');
  if (!GOAL_FOCUSES.includes(plan.goalFocus)) issues.push('goalFocus is invalid');

  for (const day of plan.days) {
    const label = WEEKDAY_NAMES[(day.weekday - 1 + 7) % 7] ?? `day ${day.weekday}`;
    if (!day.exercises.length || day.exercises.length > 12) issues.push(`${label}: needs 1–12 exercises (has ${day.exercises.length})`);
    if (day.estimatedMinutes <= 0 || day.estimatedMinutes > profile.sessionMinutes * 1.25) {
      issues.push(`${label}: estimatedMinutes ${day.estimatedMinutes} exceeds the ${profile.sessionMinutes}-minute session`);
    }
    if (day.conditioning && !inRange(day.conditioning.durationMinutes, 1, 60)) issues.push(`${label}: conditioning duration must be 1–60 minutes`);
    for (const ex of day.exercises) {
      const name = ex.name?.trim() ?? '';
      if (!name) issues.push(`${label}: an exercise has no name`);
      if (!inRange(ex.sets, 1, 10)) issues.push(`${label} ${name}: sets must be 1–10`);
      if (!inRange(ex.repsLow, 1, 100) || !inRange(ex.repsHigh, 1, 100) || ex.repsLow > ex.repsHigh) {
        issues.push(`${label} ${name}: reps range ${ex.repsLow}–${ex.repsHigh} is invalid`);
      }
      if (!inRange(ex.restSeconds, 0, 600)) issues.push(`${label} ${name}: rest must be 0–600 s`);
      if (!inRange(ex.rir, 0, 5)) issues.push(`${label} ${name}: rir must be 0–5`);
      if (ex.targetWeightKg !== null && !inRange(ex.targetWeightKg, 0, 500)) issues.push(`${label} ${name}: targetWeightKg out of range`);
      if (profile.equipment === 'bodyweight' && ex.targetWeightKg > 0) issues.push(`${label} ${name}: bodyweight-only plan can't use external weight`);
    }
    const names = day.exercises.map((e) => e.name.toLowerCase());
    if (new Set(names).size !== names.length) issues.push(`${label}: exercise names must be unique within a day`);
  }
  return issues;
}

export const SYSTEM_PROMPT = `You are an experienced strength and conditioning coach writing a one-week training plan for a single person who will follow it in a phone app. Your answer must be a plan that is safe, realistic for their experience and equipment, and fits the session length.

Programming rules by goal:
- fat_loss: resistance training to keep muscle (mostly compound lifts, moderate volume, 1–3 reps in reserve) plus conditioning: a short finisher (intervals or steady cardio, 8–20 minutes) on most days. Use the conditioning field for it.
- muscle_gain: hypertrophy with progressive overload. About 10–20 hard sets per muscle group per week, compounds at 5–10 reps and accessories at 8–15 reps, 0–3 reps in reserve. Conditioning is optional and short.
- recomp: hypertrophy-focused resistance training like muscle_gain, at slightly lower volume, plus 1–2 short conditioning pieces in the week.
- maintenance: balanced full-body strength with light conditioning.

General rules:
- Use only the equipment available. "Bodyweight only" means no external load: targetWeightKg must be null. "Home equipment" means dumbbells, bands, a bench and a pull-up bar.
- Beginners: simple, stable exercise variations, full-body or upper/lower splits, 2–4 sets. Advanced lifters can handle more volume and specialization.
- Fit each session in the stated time, including warm-up and rest. Count roughly 2–3 minutes per working set including rest.
- Rest: 120–180 s for heavy compounds, 60–90 s for accessories, 30–60 s for core.
- targetWeightKg: base it on the person's logged weights when available (progress using double progression: if every set reached the top of the rep range, add about 2.5–5%; if they missed the bottom of the range, keep or reduce by about 5%). With no history, use null and say in notes how to choose a starting weight (e.g. "pick a weight you could lift 2 more times").
- Weekdays are numbers: 1 = Sunday, 2 = Monday, … 7 = Saturday. Create exactly one day for each training weekday given, and avoid hard sessions on the same muscles on back-to-back days.
- Keep notes short and practical (form cues, tempo, substitutions).
- changesFromLastWeek: for a first plan, write "First week". For an adjustment, list the main changes and why, in two to four short sentences.`;

const GOAL_FOCUS_FOR = { loseFat: 'fat_loss', gainMuscle: 'muscle_gain', recomp: 'recomp', maintain: 'maintenance' };

function profileBlock(p) {
  const days = [...p.trainingWeekdays].sort((a, b) => a - b).map((d) => `${d} (${WEEKDAY_NAMES[d - 1]})`).join(', ');
  return `About me:
- ${p.age}-year-old ${p.sex}, ${Math.round(p.heightCm)} cm, ${p.weightKg.toFixed(1)} kg; goal weight ${p.goalWeightKg.toFixed(1)} kg
- Goal: ${GOAL_FOCUS_FOR[p.goalType]}
- Training experience: ${p.experience}
- Equipment: ${EQUIPMENT[p.equipment]}
- Training weekdays: ${days}
- Session length: ${p.sessionMinutes} minutes
- Nutrition: ${p.calorieTarget} kcal/day, ${p.proteinTargetG} g protein`;
}

function historyBlock(h) {
  let t = 'Recent training (last 14 days):\n';
  t += h.lines.length ? h.lines.map((l) => `- ${l}`).join('\n') + '\n' : '- No workouts logged in the app yet.\n';
  if (h.planned > 0) t += `- Adherence last 7 days: ${h.completed}/${h.planned} planned sessions (${Math.round((h.completed / h.planned) * 100)}%)\n`;
  if (h.weightTrend) t += `- Body weight trend: ${h.weightTrend}\n`;
  return t;
}

export const generationPrompt = (profile, history) =>
  `Write my training plan for this week.\n\n${profileBlock(profile)}\n\n${historyBlock(history)}`;

export const adjustmentPrompt = (profile, currentPlan, history) =>
  `It's time for my weekly check-in. Adjust last week's plan for the coming week using what I actually did. Apply progressive overload where I hit my targets, ease off where I struggled, and if my adherence was low, make the plan easier to stick to (fewer exercises or shorter sessions) rather than harder. Keep the same overall structure unless there's a good reason.

${profileBlock(profile)}

${historyBlock(history)}
Last week's plan:
${JSON.stringify(currentPlan, null, 2)}`;

export const repairPrompt = (original, plan, problems) =>
  `${original}

A previous draft of this plan broke these rules:
${problems.map((p) => `- ${p}`).join('\n')}

Previous draft:
${JSON.stringify(plan, null, 2)}

Return a corrected plan that fixes every problem above.`;

export const repsText = (ex) => (ex.repsLow === ex.repsHigh ? `${ex.repsLow}` : `${ex.repsLow}–${ex.repsHigh}`);
export const formatRest = (s) => (s >= 60 ? `${Math.floor(s / 60)}:${String(s % 60).padStart(2, '0')}` : `${s}s`);
export const prescription = (ex) => `${ex.sets} × ${repsText(ex)} · rest ${formatRest(ex.restSeconds)}`;
