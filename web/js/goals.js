// Daily goals checklist rules and streaks, ported from the iOS app.
import { dayKey, addDays, dateFromKey } from './units.js';

export const GOAL_KINDS = {
  protein: { title: 'Hit protein', icon: '🍗', unit: 'g (0 = my target)' },
  calories: { title: 'Stay within calories', icon: '🔥' },
  steps: { title: 'Steps', icon: '🚶', unit: 'steps' },
  water: { title: 'Drink water', icon: '💧', unit: 'glasses' },
  workout: { title: 'Workout done', icon: '🏋️' },
  logMeals: { title: 'Log all meals', icon: '🍽️' },
  custom: { title: 'Custom goal', icon: '✅' },
};

export function defaultGoals(waterGlasses = 8) {
  const mk = (kind, extra = {}) => ({ id: crypto.randomUUID(), kind, title: GOAL_KINDS[kind].title, target: 0, enabled: true, ...extra });
  return [
    mk('protein', { order: 0 }),
    mk('steps', { title: '8k steps', target: 8000, order: 1 }),
    mk('water', { target: waterGlasses, order: 2 }),
    mk('workout', { order: 3 }),
    mk('logMeals', { order: 4 }),
    mk('calories', { enabled: false, order: 5 }),
  ];
}

/**
 * day: {eaten:{calories,protein}, targets:{protein}, calorieBudget, steps, waterGlasses,
 *       workoutDone, isTrainingDay, mealsLogged:Set, manualGoalIds:Set}
 */
export function evaluate(goal, day) {
  const manual = day.manualGoalIds.has(goal.id);
  let met = false;
  let progress = 0;
  let detail = '';

  switch (goal.kind) {
    case 'protein': {
      const target = goal.target > 0 ? goal.target : day.targets.protein;
      progress = target > 0 ? day.eaten.protein / target : 0;
      met = progress >= 0.95;
      detail = `${Math.round(day.eaten.protein)} / ${Math.round(target)} g`;
      break;
    }
    case 'calories': {
      progress = day.calorieBudget > 0 ? day.eaten.calories / day.calorieBudget : 0;
      met = progress >= 0.9 && progress <= 1.05;
      detail = `${Math.round(day.eaten.calories)} / ${Math.round(day.calorieBudget)} kcal`;
      break;
    }
    case 'steps': {
      const target = Math.max(goal.target, 1);
      progress = day.steps / target;
      met = day.steps >= target;
      detail = `${Math.round(day.steps).toLocaleString()} / ${target.toLocaleString()}`;
      break;
    }
    case 'water': {
      const target = Math.max(goal.target, 1);
      progress = day.waterGlasses / target;
      met = day.waterGlasses >= target;
      detail = `${day.waterGlasses} / ${target} glasses`;
      break;
    }
    case 'workout':
      if (!day.isTrainingDay && !day.workoutDone) { met = true; progress = 1; detail = 'Rest day'; }
      else { met = day.workoutDone; progress = met ? 1 : 0; detail = met ? 'Done' : 'Scheduled today'; }
      break;
    case 'logMeals': {
      const n = ['breakfast', 'lunch', 'dinner'].filter((m) => day.mealsLogged.has(m)).length;
      progress = n / 3; met = n === 3; detail = `${n} / 3 meals`;
      break;
    }
    default:
      progress = manual ? 1 : 0;
  }
  if (manual) {
    met = true;
    progress = Math.max(progress, 1);
    if (goal.kind !== 'custom') detail += detail ? ' · checked off' : 'Checked off';
  }
  return { goal, met, progress: Math.min(Math.max(progress, 0), 1), detail };
}

export function evaluateAll(goals, day) {
  return goals.filter((g) => g.enabled).sort((a, b) => a.order - b.order).map((g) => evaluate(g, day));
}

export const allMet = (statuses) => statuses.length > 0 && statuses.every((s) => s.met);

/** Consecutive met days ending today (or yesterday if today isn't done yet). metDays: Set of day keys. */
export function currentStreak(metDays, today = new Date()) {
  let d = metDays.has(dayKey(today)) ? today : addDays(today, -1);
  let n = 0;
  while (metDays.has(dayKey(d))) { n += 1; d = addDays(d, -1); }
  return n;
}

export function bestStreak(metDays) {
  const keys = [...metDays].sort();
  let best = 0; let run = 0; let prev = null;
  for (const k of keys) {
    run = prev && dayKey(addDays(dateFromKey(prev), 1)) === k ? run + 1 : 1;
    best = Math.max(best, run);
    prev = k;
  }
  return best;
}

/** Calories added to the budget from manually entered active energy. */
export function calorieBonus(activeKcal, profile) {
  if (!profile.addActiveCalories) return 0;
  return Math.round((activeKcal || 0) * (profile.eatBackFraction ?? 0.5));
}
