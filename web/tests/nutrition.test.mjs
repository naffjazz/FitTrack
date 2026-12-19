import { test } from 'node:test';
import assert from 'node:assert/strict';
import { bmr, plan, macroSplit, suggestedGoalType } from '../js/nutrition.js';
import { dayKey, addDays } from '../js/units.js';

const today = new Date(2026, 0, 5, 9);
const base = {
  sex: 'male', age: 30, heightCm: 180, weightKg: 90, goalWeightKg: 80, activity: 'moderate',
  experience: 'beginner', goalType: 'loseFat', targetDate: dayKey(addDays(today, 84)),
};

test('Mifflin-St Jeor BMR', () => {
  assert.equal(bmr(base), 1880);
  assert.equal(bmr({ ...base, sex: 'female' }), 1714);
});

test('reachable goal uses the requested pace', () => {
  const r = plan(base, today);
  assert.equal(Math.round(r.tdee), 2914);
  assert.equal(r.isRateCapped, false);
  assert.equal(r.calorieTarget, 2000);
  assert.equal(r.suggestedTargetDate, null);
});

test('aggressive goal is capped at 1% body weight per week and suggests a later date', () => {
  const r = plan({ ...base, targetDate: dayKey(addDays(today, 28)) }, today);
  assert.equal(r.isRateCapped, true);
  assert.ok(Math.abs(r.plannedKgPerWeek + 0.9) < 0.02);
  assert.equal(r.calorieTarget, 1920);
  const days = Math.round((r.suggestedTargetDate - addDays(new Date(2026, 0, 5), 0)) / 86_400_000);
  assert.ok(days >= 77 && days <= 80, `suggested ${days} days`);
});

test('calorie floor holds at 1,200 for women', () => {
  const r = plan({ sex: 'female', age: 60, heightCm: 155, weightKg: 50, goalWeightKg: 45, activity: 'sedentary', experience: 'beginner', goalType: 'loseFat', targetDate: dayKey(addDays(today, 14)) }, today);
  assert.equal(r.calorieFloorApplied, true);
  assert.equal(r.calorieTarget, 1200);
});

test('calorie floor holds at 1,500 for men', () => {
  const r = plan({ ...base, weightKg: 55, goalWeightKg: 50, heightCm: 160, age: 70, activity: 'sedentary', targetDate: dayKey(addDays(today, 7)) }, today);
  assert.equal(r.calorieTarget, 1500);
});

test('goal direction mismatch is flagged', () => {
  const r = plan({ ...base, goalWeightKg: 95 }, today);
  assert.equal(r.goalDirectionMismatch, true);
});

test('muscle gain is capped by experience', () => {
  const r = plan({ ...base, goalType: 'gainMuscle', goalWeightKg: 100, targetDate: dayKey(addDays(today, 30)) }, today);
  assert.equal(r.isRateCapped, true);
  assert.ok(Math.abs(r.plannedKgPerWeek - 0.45) < 0.02);
});

test('macros add up to the calorie target', () => {
  for (const goalType of ['loseFat', 'maintain', 'recomp', 'gainMuscle']) {
    const m = macroSplit(2000, { ...base, goalType });
    const kcal = m.proteinG * 4 + m.carbsG * 4 + m.fatG * 9;
    assert.ok(Math.abs(kcal - 2000) <= 15, `${goalType}: ${kcal}`);
    assert.ok(m.carbsG >= 50);
  }
  assert.equal(macroSplit(2000, base).proteinG, 176); // 2.2 g/kg of goal weight (80 kg)
});

test('suggested goal type', () => {
  assert.equal(suggestedGoalType(90, 80), 'loseFat');
  assert.equal(suggestedGoalType(70, 75), 'gainMuscle');
  assert.equal(suggestedGoalType(70, 70.5), 'maintain');
});
