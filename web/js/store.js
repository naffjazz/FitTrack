// App state: loaded from IndexedDB once, kept in memory, written through on every change.
import * as db from './db.js';
import { dayKey, addDays, startOfDay, weekdayNumber, dateFromKey } from './units.js';
import { applyTargets } from './nutrition.js';
import { defaultGoals, evaluateAll, allMet, calorieBonus } from './goals.js';
import { dailyAverages, movingAverage, valueOn, trendSummary } from './weight.js';

export const state = {
  profile: null,
  foodEntries: [], savedFoods: [], goals: [], dailyLogs: new Map(),
  plans: [], sessions: [], weights: [],
};

const listeners = new Set();
export const subscribe = (fn) => listeners.add(fn);
const changed = () => listeners.forEach((fn) => fn());

export async function load() {
  const [kv, foods, saved, goals, logs, plans, sessions, weights] = await Promise.all(db.STORES.map((s) => db.getAll(s)));
  state.profile = kv.find((r) => r.id === 'profile')?.value ?? null;
  state.foodEntries = foods;
  state.savedFoods = saved;
  state.goals = goals;
  state.dailyLogs = new Map(logs.map((l) => [l.id, l]));
  state.plans = plans;
  state.sessions = sessions;
  state.weights = weights;
}

// ---------------- Profile ----------------
export async function saveProfile(profile) {
  applyTargets(profile);
  state.profile = profile;
  await db.put('kv', { id: 'profile', value: profile });
  if (!state.goals.length) {
    state.goals = defaultGoals(profile.waterGoalGlasses ?? 8);
    await db.putMany('goals', state.goals);
  }
  changed();
}

export async function updateProfile(patch) {
  Object.assign(state.profile, patch);
  await saveProfile(state.profile);
}

// ---------------- Food ----------------
export const normalize = (name) => name.trim().toLowerCase();
export const entriesOn = (key) => state.foodEntries.filter((e) => e.day === key).sort((a, b) => a.time - b.time);

export function totals(entries) {
  return entries.reduce((t, e) => ({
    calories: t.calories + e.calories, protein: t.protein + e.protein, carbs: t.carbs + e.carbs, fat: t.fat + e.fat,
  }), { calories: 0, protein: 0, carbs: 0, fat: 0 });
}

export async function logFood({ name, calories, protein, carbs, fat, meal, date, favorite = false, source = 'manual' }) {
  const trimmed = (name || '').trim();
  const entry = {
    id: crypto.randomUUID(), name: trimmed || 'Quick add', calories, protein, carbs, fat, meal,
    day: dayKey(date), time: new Date(date).getTime(), source,
  };
  state.foodEntries.push(entry);
  await db.put('foodEntries', entry);
  if (trimmed) await upsertSaved({ name: trimmed, calories, protein, carbs, fat, meal, favorite });
  changed();
  return entry;
}

async function upsertSaved({ name, calories, protein, carbs, fat, meal, favorite }) {
  const key = normalize(name);
  let item = state.savedFoods.find((f) => f.key === key);
  if (item) {
    Object.assign(item, { name, calories, protein, carbs, fat, meal, lastUsed: Date.now(), uses: item.uses + 1 });
    if (favorite) item.favorite = true;
  } else {
    item = { id: crypto.randomUUID(), key, name, calories, protein, carbs, fat, meal, favorite, lastUsed: Date.now(), uses: 1 };
    state.savedFoods.push(item);
  }
  await db.put('savedFoods', item);
}

export async function quickLog(item, meal, date) {
  const entry = {
    id: crypto.randomUUID(), name: item.name, calories: item.calories, protein: item.protein, carbs: item.carbs,
    fat: item.fat, meal, day: dayKey(date), time: new Date(date).getTime(), source: 'quick',
  };
  state.foodEntries.push(entry);
  item.lastUsed = Date.now();
  item.uses += 1;
  await Promise.all([db.put('foodEntries', entry), db.put('savedFoods', item)]);
  changed();
  return entry;
}

export async function deleteEntry(id) {
  state.foodEntries = state.foodEntries.filter((e) => e.id !== id);
  await db.del('foodEntries', id);
  changed();
}

export async function toggleFavorite(id) {
  const item = state.savedFoods.find((f) => f.id === id);
  if (!item) return;
  item.favorite = !item.favorite;
  await db.put('savedFoods', item);
  changed();
}

export async function deleteSaved(id) {
  state.savedFoods = state.savedFoods.filter((f) => f.id !== id);
  await db.del('savedFoods', id);
  changed();
}

export const favorites = () => state.savedFoods.filter((f) => f.favorite).sort((a, b) => b.lastUsed - a.lastUsed);
export const recents = () => state.savedFoods.filter((f) => !f.favorite).sort((a, b) => b.lastUsed - a.lastUsed).slice(0, 15);

// ---------------- Daily logs & goals ----------------
export function dailyLog(key) {
  return state.dailyLogs.get(key) ?? {
    id: key, water: 0, steps: 0, activeKcal: 0, manualWorkout: false, appWorkout: false, manualGoalIds: [], allMet: false,
  };
}

export async function updateDailyLog(key, patch) {
  const log = { ...dailyLog(key), ...patch };
  state.dailyLogs.set(key, log);
  await db.put('dailyLogs', log);
  await refreshAllMet(key);
  changed();
  return log;
}

export const workoutDone = (log) => log.manualWorkout || log.appWorkout;

export function dayContext(key) {
  const p = state.profile;
  const log = dailyLog(key);
  const entries = entriesOn(key);
  const t = totals(entries);
  return {
    eaten: t,
    targets: { protein: p.proteinTargetG },
    calorieBudget: p.calorieTarget + calorieBonus(log.activeKcal, p),
    steps: log.steps,
    waterGlasses: log.water,
    workoutDone: workoutDone(log),
    isTrainingDay: p.trainingWeekdays.includes(weekdayNumber(dateFromKey(key))),
    mealsLogged: new Set(entries.map((e) => e.meal)),
    manualGoalIds: new Set(log.manualGoalIds),
  };
}

export const goalStatuses = (key) => evaluateAll(state.goals, dayContext(key));

/** Caches whether every goal was met, for the streak. */
export async function refreshAllMet(key) {
  if (!state.profile) return;
  const met = allMet(goalStatuses(key));
  const log = dailyLog(key);
  if (log.allMet !== met || !state.dailyLogs.has(key)) {
    log.allMet = met;
    state.dailyLogs.set(key, log);
    await db.put('dailyLogs', log);
  }
}

export const metDays = () => new Set([...state.dailyLogs.values()].filter((l) => l.allMet).map((l) => l.id));

export async function saveGoal(goal) {
  const i = state.goals.findIndex((g) => g.id === goal.id);
  if (i >= 0) state.goals[i] = goal; else state.goals.push(goal);
  await db.put('goals', goal);
  changed();
}

export async function deleteGoal(id) {
  state.goals = state.goals.filter((g) => g.id !== id);
  await db.del('goals', id);
  changed();
}

export async function moveGoal(id, delta) {
  const sorted = [...state.goals].sort((a, b) => a.order - b.order);
  const i = sorted.findIndex((g) => g.id === id);
  const j = i + delta;
  if (i < 0 || j < 0 || j >= sorted.length) return;
  [sorted[i], sorted[j]] = [sorted[j], sorted[i]];
  sorted.forEach((g, n) => { g.order = n; });
  await db.putMany('goals', sorted);
  changed();
}

// ---------------- Plans & sessions ----------------
export const activePlan = () => state.plans.filter((p) => p.active).sort((a, b) => b.createdAt - a.createdAt)[0] ?? null;
export const isDueForAdjustment = (stored) => Date.now() - stored.createdAt >= 7 * 86_400_000;

export async function activatePlan(plan, source) {
  state.plans.forEach((p) => { p.active = false; });
  const stored = { id: crypto.randomUUID(), createdAt: Date.now(), active: true, source, plan };
  state.plans.push(stored);
  await db.putMany('plans', state.plans);
  changed();
  return stored;
}

export function lastPerformance(name, before = Date.now()) {
  const key = name.toLowerCase();
  const done = state.sessions.filter((s) => s.completedAt && s.startedAt < before).sort((a, b) => b.startedAt - a.startedAt);
  for (const s of done) {
    const ex = s.exercises.find((e) => e.name.toLowerCase() === key && e.sets.some((x) => x.done));
    if (ex) return ex;
  }
  return null;
}

export function performedSummary(ex) {
  const done = ex.sets.filter((s) => s.done);
  if (!done.length) return 'not done';
  return done.map((s) => `${s.weightKg != null ? `${Math.round(s.weightKg * 10) / 10}kg` : 'BW'}×${s.reps ?? 0}`).join(', ');
}

export async function startSession(day, stored) {
  const exercises = day.exercises.map((ex) => {
    const last = lastPerformance(ex.name);
    const lastWeight = last ? Math.max(...last.sets.filter((s) => s.done && s.weightKg != null).map((s) => s.weightKg), -Infinity) : null;
    const weight = ex.targetWeightKg ?? (Number.isFinite(lastWeight) ? lastWeight : null);
    return {
      id: crypto.randomUUID(), name: ex.name, targetSets: ex.sets, repsLow: ex.repsLow, repsHigh: ex.repsHigh,
      restSeconds: ex.restSeconds, notes: ex.notes,
      sets: Array.from({ length: ex.sets }, () => ({ id: crypto.randomUUID(), weightKg: weight, reps: null, done: false })),
    };
  });
  const session = { id: crypto.randomUUID(), planId: stored?.id ?? null, weekday: day.weekday, title: day.title, startedAt: Date.now(), completedAt: null, exercises };
  state.sessions.push(session);
  await db.put('sessions', session);
  changed();
  return session;
}

export async function saveSession(session) {
  await db.put('sessions', session);
}

export async function finishSession(session) {
  session.completedAt = Date.now();
  await db.put('sessions', session);
  await updateDailyLog(dayKey(new Date(session.startedAt)), { appWorkout: true });
}

export async function deleteSession(id) {
  state.sessions = state.sessions.filter((s) => s.id !== id);
  await db.del('sessions', id);
  changed();
}

/** Summary of the last 14 days for Claude. */
export function historySummary() {
  const now = new Date();
  const twoWeeks = addDays(now, -14).getTime();
  const lines = [];
  for (const s of state.sessions.filter((x) => x.completedAt && x.startedAt >= twoWeeks).sort((a, b) => a.startedAt - b.startedAt)) {
    const date = new Date(s.startedAt).toLocaleDateString(undefined, { month: 'short', day: 'numeric' });
    for (const ex of s.exercises) lines.push(`${date} ${s.title} – ${ex.name} (target ${ex.targetSets}×${ex.repsLow}-${ex.repsHigh}): ${performedSummary(ex)}`);
  }
  let planned = 0;
  let completed = 0;
  for (let i = 7; i >= 1; i--) {
    const d = addDays(startOfDay(now), -i);
    if (state.profile.trainingWeekdays.includes(weekdayNumber(d))) planned += 1;
    if (workoutDone(dailyLog(dayKey(d)))) completed += 1;
  }
  return { lines: lines.slice(-80), planned, completed, weightTrend: trendSummary(state.weights.map((w) => ({ date: new Date(w.time), kg: w.kg }))) };
}

export const planSnapshot = () => ({ ...state.profile, weightKg: state.profile.weightKg });

// ---------------- Weights ----------------
export async function logWeight(kg, date) {
  const w = { id: crypto.randomUUID(), time: new Date(date).getTime(), kg };
  state.weights.push(w);
  await db.put('weights', w);
  await syncProfileWeight();
  changed();
}

export async function deleteWeight(id) {
  state.weights = state.weights.filter((w) => w.id !== id);
  await db.del('weights', id);
  await syncProfileWeight();
  changed();
}

/** Keeps the profile weight (and so the calorie targets) in step with the latest weigh-in. */
async function syncProfileWeight() {
  const latest = [...state.weights].sort((a, b) => b.time - a.time)[0];
  if (latest && Math.abs(latest.kg - state.profile.weightKg) > 0.05) {
    state.profile.weightKg = latest.kg;
    applyTargets(state.profile);
    await db.put('kv', { id: 'profile', value: state.profile });
  }
}

export function weeklySummary() {
  const p = state.profile;
  const today = startOfDay();
  const start = addDays(today, -6);
  const keys = Array.from({ length: 7 }, (_, i) => dayKey(addDays(start, i)));
  const caloriesByDay = keys.map((k) => ({ k, kcal: totals(entriesOn(k)).calories, n: entriesOn(k).length })).filter((d) => d.n > 0);
  const avgCalories = caloriesByDay.length ? caloriesByDay.reduce((a, d) => a + d.kcal, 0) / caloriesByDay.length : null;
  const targetDays = caloriesByDay.filter((d) => {
    const budget = p.calorieTarget + calorieBonus(dailyLog(d.k).activeKcal, p);
    return d.kcal >= budget * 0.9 && d.kcal <= budget * 1.1;
  }).length;
  const planned = keys.filter((k) => p.trainingWeekdays.includes(weekdayNumber(dateFromKey(k)))).length;
  const avg = movingAverage(dailyAverages(state.weights.map((w) => ({ date: new Date(w.time), kg: w.kg }))));
  const now = valueOn(new Date(), avg);
  const before = valueOn(start, avg);
  return {
    start, end: today, avgCalories, daysLogged: caloriesByDay.length, targetDays,
    allGoalsDays: keys.filter((k) => dailyLog(k).allMet).length,
    workoutsCompleted: keys.filter((k) => workoutDone(dailyLog(k))).length, workoutsPlanned: planned,
    weightChangeKg: now != null && before != null ? now - before : null,
  };
}

// ---------------- Backup ----------------
export async function exportData() {
  return {
    app: 'FitTrack', version: 1, exportedAt: new Date().toISOString(),
    profile: state.profile, foodEntries: state.foodEntries, savedFoods: state.savedFoods, goals: state.goals,
    dailyLogs: [...state.dailyLogs.values()], plans: state.plans, sessions: state.sessions, weights: state.weights,
  };
}

export async function importData(data) {
  if (data?.app !== 'FitTrack' || !data.profile) throw new Error("This file isn't a FitTrack backup.");
  for (const s of db.STORES) await db.clear(s);
  await db.put('kv', { id: 'profile', value: data.profile });
  const map = { foodEntries: data.foodEntries, savedFoods: data.savedFoods, goals: data.goals, dailyLogs: data.dailyLogs, plans: data.plans, sessions: data.sessions, weights: data.weights };
  for (const [store, rows] of Object.entries(map)) if (rows?.length) await db.putMany(store, rows);
  await load();
  changed();
}

export async function resetAll() {
  for (const s of db.STORES) await db.clear(s);
  await load();
  changed();
}
