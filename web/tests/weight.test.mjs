import { test } from 'node:test';
import assert from 'node:assert/strict';
import { dailyAverages, movingAverage, weeklyRate, goalLine } from '../js/weight.js';

const d = (day, h = 8) => new Date(2026, 0, day, h);

test('daily averages merge same-day readings', () => {
  const r = dailyAverages([{ date: d(1), kg: 80 }, { date: d(1, 20), kg: 81 }, { date: d(2), kg: 79 }]);
  assert.equal(r.length, 2);
  assert.equal(r[0].kg, 80.5);
});

test('7-day moving average is trailing', () => {
  const daily = dailyAverages(Array.from({ length: 10 }, (_, i) => ({ date: d(i + 1), kg: 80 - i * 0.1 })));
  const avg = movingAverage(daily);
  assert.equal(avg[0].kg, 80);
  assert.ok(Math.abs(avg[9].kg - (80 - 0.6)) < 1e-9); // mean of days 4..10
});

test('weekly rate', () => {
  const daily = dailyAverages(Array.from({ length: 15 }, (_, i) => ({ date: d(i + 1), kg: 80 - i * (0.5 / 7) })));
  assert.ok(Math.abs(weeklyRate(daily) + 0.5) < 0.01);
  assert.equal(weeklyRate(daily.slice(0, 1)), null);
});

test('goal line accepts a date key', () => {
  const line = goalLine({ date: d(1), kg: 80 }, 75, '2026-03-01');
  assert.equal(line.length, 2);
  assert.equal(line[1].date.getDate(), 1);
  assert.equal(line[1].date.getMonth(), 2);
  assert.deepEqual(goalLine({ date: d(1), kg: 80 }, 75, '2025-12-01'), []);
});
