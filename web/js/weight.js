// Weight analytics: daily averages, 7-day moving average, goal line, weekly rate.
import { dayKey, dateFromKey, addDays } from './units.js';

/** readings: [{date, kg}] → [{date(Date at local midnight), key, kg}] sorted. */
export function dailyAverages(readings) {
  const groups = new Map();
  for (const r of readings) {
    const k = dayKey(r.date);
    if (!groups.has(k)) groups.set(k, []);
    groups.get(k).push(r.kg);
  }
  return [...groups.entries()]
    .map(([key, vals]) => ({ key, date: dateFromKey(key), kg: vals.reduce((a, b) => a + b, 0) / vals.length }))
    .sort((a, b) => a.date - b.date);
}

export function movingAverage(daily, windowDays = 7) {
  return daily.map((p) => {
    const start = addDays(p.date, -(windowDays - 1));
    const win = daily.filter((q) => q.date >= start && q.date <= p.date);
    return { ...p, kg: win.reduce((a, q) => a + q.kg, 0) / win.length };
  });
}

export function goalLine(start, goalKg, targetDate) {
  const end = typeof targetDate === 'string' ? dateFromKey(targetDate) : new Date(targetDate);
  if (!start || end <= start.date) return [];
  return [start, { date: end, kg: goalKg }];
}

/** kg/week change in the moving average over the last `days` days. */
export function weeklyRate(avg, days = 14) {
  if (avg.length < 2) return null;
  const last = avg[avg.length - 1];
  const cutoff = addDays(last.date, -days);
  const first = avg.find((p) => p.date >= cutoff);
  if (!first || last.date <= first.date) return null;
  const weeks = (last.date - first.date) / (7 * 86_400_000);
  if (weeks < 0.5) return null;
  return (last.kg - first.kg) / weeks;
}

export function valueOn(date, avg) {
  const before = avg.filter((p) => p.date <= date);
  return before.length ? before[before.length - 1].kg : null;
}

export function trendSummary(entries) {
  const avg = movingAverage(dailyAverages(entries));
  if (!avg.length) return null;
  const latest = avg[avg.length - 1];
  const rate = weeklyRate(avg);
  let text = `7-day average ${latest.kg.toFixed(1)} kg`;
  text += rate === null ? ' (not enough data for a trend yet)' : `, changing ${rate >= 0 ? '+' : ''}${rate.toFixed(2)} kg/week over the last 2 weeks`;
  return text;
}
