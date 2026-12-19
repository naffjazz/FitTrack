import { test } from 'node:test';
import assert from 'node:assert/strict';
import { planProblems, planSchema, prescription } from '../js/plan.js';

const profile = { trainingWeekdays: [2, 4, 6], sessionMinutes: 45, equipment: 'gym' };
const ex = (name, o = {}) => ({ name, category: 'compound', sets: 3, repsLow: 8, repsHigh: 12, restSeconds: 90, targetWeightKg: null, rir: 2, notes: '', ...o });
const day = (weekday, o = {}) => ({ weekday, title: 'Full body', focus: 'x', estimatedMinutes: 45, warmup: 'x', exercises: [ex('Squat'), ex('Row')], conditioning: null, ...o });
const valid = () => ({ planName: 'P', goalFocus: 'fat_loss', summary: '', progressionNotes: '', changesFromLastWeek: 'First week', days: [day(2), day(4), day(6)] });

test('valid plan has no problems', () => assert.deepEqual(planProblems(valid(), profile), []));

test('catches wrong weekdays, long sessions, bad reps and duplicates', () => {
  const p = valid();
  p.days[2].weekday = 7;
  p.days[0].estimatedMinutes = 90;
  p.days[1].exercises = [ex('Squat', { repsLow: 12, repsHigh: 8 }), ex('squat')];
  const issues = planProblems(p, profile);
  assert.ok(issues.some((i) => i.includes('weekdays')));
  assert.ok(issues.some((i) => i.includes('estimatedMinutes')));
  assert.ok(issues.some((i) => i.includes('reps range')));
  assert.ok(issues.some((i) => i.includes('unique')));
});

test('bodyweight plans cannot use external load', () => {
  const p = valid();
  p.days[0].exercises[0].targetWeightKg = 20;
  assert.ok(planProblems(p, { ...profile, equipment: 'bodyweight' }).some((i) => i.includes('bodyweight')));
});

test('schema restricts weekdays and is strict', () => {
  const s = planSchema([6, 2, 4]);
  assert.deepEqual(s.properties.days.items.properties.weekday.enum, [2, 4, 6]);
  assert.equal(s.additionalProperties, false);
  const json = JSON.stringify(s);
  for (const banned of ['minimum', 'maximum', 'minItems', 'maxItems']) assert.ok(!json.includes(banned), banned);
});

test('prescription text', () => assert.equal(prescription(ex('Squat', { restSeconds: 150 })), '3 × 8–12 · rest 2:30'));
