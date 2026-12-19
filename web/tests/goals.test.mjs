import { test } from 'node:test';
import assert from 'node:assert/strict';
import { evaluate, currentStreak, bestStreak, calorieBonus, allMet } from '../js/goals.js';
import { dayKey, addDays } from '../js/units.js';

const day = (o = {}) => ({
  eaten: { calories: 1900, protein: 150 }, targets: { protein: 160 }, calorieBudget: 2000, steps: 9000, waterGlasses: 8,
  workoutDone: false, isTrainingDay: true, mealsLogged: new Set(['breakfast', 'lunch']), manualGoalIds: new Set(), ...o,
});
const goal = (kind, target = 0) => ({ id: kind, kind, title: kind, target, enabled: true, order: 0 });

test('protein met at 95%', () => {
  assert.equal(evaluate(goal('protein'), day()).met, false); // 150/160 = 93.75%
  assert.equal(evaluate(goal('protein'), day({ eaten: { calories: 0, protein: 152 } })).met, true);
});

test('calories met within 90–105%', () => {
  assert.equal(evaluate(goal('calories'), day()).met, true);
  assert.equal(evaluate(goal('calories'), day({ eaten: { calories: 2200, protein: 0 } })).met, false);
  assert.equal(evaluate(goal('calories'), day({ eaten: { calories: 1700, protein: 0 } })).met, false);
});

test('workout counts as met on rest days', () => {
  assert.equal(evaluate(goal('workout'), day()).met, false);
  assert.equal(evaluate(goal('workout'), day({ isTrainingDay: false })).met, true);
  assert.equal(evaluate(goal('workout'), day({ workoutDone: true })).met, true);
});

test('log meals needs breakfast, lunch and dinner', () => {
  assert.equal(evaluate(goal('logMeals'), day()).met, false);
  assert.equal(evaluate(goal('logMeals'), day({ mealsLogged: new Set(['breakfast', 'lunch', 'dinner']) })).met, true);
});

test('manual check overrides', () => {
  assert.equal(evaluate(goal('steps', 10000), day({ manualGoalIds: new Set(['steps']) })).met, true);
  assert.equal(evaluate(goal('custom'), day()).met, false);
});

test('streaks', () => {
  const today = new Date(2026, 2, 10);
  const keys = (offsets) => new Set(offsets.map((o) => dayKey(addDays(today, o))));
  assert.equal(currentStreak(keys([0, -1, -2]), today), 3);
  assert.equal(currentStreak(keys([-1, -2]), today), 2); // today not done yet
  assert.equal(currentStreak(keys([-2, -3]), today), 0);
  assert.equal(bestStreak(keys([-10, -9, -8, -8, -3, -2])), 3);
  assert.equal(allMet([]), false);
});

test('streak survives a DST change', () => {
  const today = new Date(2026, 2, 10); // spans the US DST switch on March 8
  const s = new Set(Array.from({ length: 5 }, (_, i) => dayKey(addDays(today, -i))));
  assert.equal(currentStreak(s, today), 5);
});

test('active calorie add-back', () => {
  assert.equal(calorieBonus(400, { addActiveCalories: true, eatBackFraction: 0.5 }), 200);
  assert.equal(calorieBonus(400, { addActiveCalories: false, eatBackFraction: 0.5 }), 0);
});
