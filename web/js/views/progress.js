// Progress: weight chart (daily readings, 7-day average, goal path) and the weekly summary.
import * as store from '../store.js';
import { dayKey, dateFromKey, addDays, startOfDay, displayWeight, kgFromDisplay, weightUnit, formatWeight, parseNumber, round } from '../units.js';
import { dailyAverages, movingAverage, goalLine, weeklyRate } from '../weight.js';
import { esc, int, seg, bindSegs, toast, openSheet, closeSheet } from '../ui.js';

const RANGES = [['30', '1M'], ['90', '3M'], ['180', '6M'], ['all', 'All']];
let range = '90';

export function render(el) {
  const p = store.state.profile;
  const u = p.units;
  const readings = store.state.weights.map((w) => ({ date: new Date(w.time), kg: w.kg }));
  const daily = dailyAverages(readings);
  const avg = movingAverage(daily);
  const latestAvg = avg.at(-1);
  const rate = weeklyRate(avg);
  const toGo = latestAvg ? p.goalWeightKg - latestAvg.kg : null;
  const w = store.weeklySummary();
  const signed = (kg, d = 1) => `${kg > 0 ? '+' : kg < 0 ? '−' : ''}${formatWeight(Math.abs(kg), u, d)}`;
  const recent = [...store.state.weights].sort((a, b) => b.time - a.time).slice(0, 10);

  el.innerHTML = `
    <div class="header"><h1>Progress</h1><button class="primary" data-log-weight>＋ Weight</button></div>

    <div class="card">
      <div class="tiles" style="grid-template-columns:repeat(3,1fr);margin-bottom:12px">
        <div><div class="stat-label">7-day avg</div><div class="stat-value num">${latestAvg ? formatWeight(latestAvg.kg, u) : '—'}</div></div>
        <div><div class="stat-label">Per week</div><div class="stat-value num">${rate == null ? '—' : signed(rate, 2)}</div></div>
        <div><div class="stat-label">To goal</div><div class="stat-value num">${toGo == null ? '—' : Math.abs(toGo) < 0.25 ? 'There! 🎉' : signed(toGo)}</div></div>
      </div>
      ${seg('range', RANGES, range)}
      <div data-chart style="position:relative;margin-top:12px"></div>
      <div class="legend">
        <span><i style="background:var(--text-2);height:6px;width:6px;border-radius:50%"></i>Daily</span>
        <span><i style="background:var(--accent)"></i>7-day average</span>
        <span><i style="background:repeating-linear-gradient(90deg,var(--purple) 0 4px,transparent 4px 7px)"></i>Goal path</span>
      </div>
    </div>

    <div class="section-title">Last 7 days</div>
    <div class="card">
      <div class="tiles">
        <div class="tile"><div class="v num">${w.avgCalories == null ? '—' : int(w.avgCalories)}</div><div class="small muted">Avg kcal (${w.daysLogged} days logged)</div></div>
        <div class="tile"><div class="v num">${w.targetDays}/${w.daysLogged || 0}</div><div class="small muted">Days within ±10% of budget</div></div>
        <div class="tile"><div class="v num">${w.workoutsCompleted}/${w.workoutsPlanned}</div><div class="small muted">Workouts done / planned</div></div>
        <div class="tile"><div class="v num">${w.allGoalsDays}/7</div><div class="small muted">Days all goals met</div></div>
        <div class="tile" style="grid-column:1/-1"><div class="v num">${w.weightChangeKg == null ? '—' : signed(w.weightChangeKg)}</div><div class="small muted">Change in 7-day average weight</div></div>
      </div>
      <p class="small muted" style="margin-top:10px">${esc(insight(w, p))}</p>
    </div>

    <div class="section-title">Weigh-ins</div>
    <div class="card flush"><ul class="list">
      ${recent.length ? recent.map((r) => `<li><div class="grow">${new Date(r.time).toLocaleDateString(undefined, { weekday: 'short', month: 'short', day: 'numeric' })}</div>
        <span class="num">${formatWeight(r.kg, u)}</span><button class="icon" data-delw="${r.id}" aria-label="Delete weigh-in">✕</button></li>`).join('')
        : '<li class="muted">No weigh-ins yet.</li>'}
    </ul></div>
    <p class="tiny muted" style="margin:8px 16px">Weigh yourself in the morning, after the bathroom, before eating. Daily numbers bounce around; the 7-day average is what matters.</p>`;

  bindSegs(el, (name, value) => { range = value; drawChart(el.querySelector('[data-chart]'), daily, avg, p); });
  drawChart(el.querySelector('[data-chart]'), daily, avg, p);
  el.querySelector('[data-log-weight]').onclick = () => logWeightSheet(p);
  el.querySelectorAll('[data-delw]').forEach((b) => {
    b.onclick = async () => {
      const row = store.state.weights.find((x) => x.id === b.dataset.delw);
      await store.deleteWeight(b.dataset.delw);
      toast('Weigh-in deleted', { label: 'Undo', run: () => store.logWeight(row.kg, new Date(row.time)) });
    };
  });
}

function insight(w, p) {
  if (!w.daysLogged) return 'Log food this week to see how your intake compares with your budget.';
  const parts = [];
  if (w.workoutsPlanned) parts.push(w.workoutsCompleted >= w.workoutsPlanned ? 'You hit every planned workout.' : `You did ${w.workoutsCompleted} of ${w.workoutsPlanned} planned workouts.`);
  if (w.avgCalories != null) {
    const diff = w.avgCalories - p.calorieTarget;
    parts.push(Math.abs(diff) <= p.calorieTarget * 0.05 ? 'Your average intake was right on target.'
      : `Your average intake was ${int(Math.abs(diff))} kcal ${diff > 0 ? 'above' : 'below'} your base target.`);
  }
  return parts.join(' ');
}

function logWeightSheet(p) {
  const u = p.units;
  const last = [...store.state.weights].sort((a, b) => b.time - a.time)[0];
  openSheet({
    title: 'Log weight',
    primary: 'Save',
    body: `<div class="card flush">
      <label class="field"><span>Weight (${weightUnit(u)})</span><input name="w" inputmode="decimal" value="${last ? round(displayWeight(last.kg, u), 1) : ''}"></label>
      <label class="field"><span>Date</span><input type="date" name="d" value="${dayKey()}" max="${dayKey()}"></label></div>`,
    onMount(d) {
      const input = d.querySelector('[name="w"]');
      setTimeout(() => { input.focus(); input.select(); }, 50);
      const save = async () => {
        const v = parseNumber(input.value);
        const kg = v == null ? null : kgFromDisplay(v, u);
        if (!(kg >= 30 && kg <= 300)) return toast('Enter a valid weight.');
        const key = d.querySelector('[name="d"]').value || dayKey();
        const date = key === dayKey() ? new Date() : (() => { const x = dateFromKey(key); x.setHours(8); return x; })();
        closeSheet();
        await store.logWeight(kg, date);
        toast(`Logged ${formatWeight(kg, u)}`);
      };
      d.querySelector('[data-sheet-primary]').onclick = save;
      input.onkeydown = (e) => { if (e.key === 'Enter') save(); };
    },
  });
}

// ---------------- Chart ----------------
const SVGNS = 'http://www.w3.org/2000/svg';

function drawChart(host, daily, avg, p) {
  const u = p.units;
  const today = startOfDay();
  if (daily.length < 2) {
    host.innerHTML = `<div class="empty muted small" style="padding:36px 0;text-align:center">Log at least two weigh-ins to see your trend.</div>`;
    return;
  }
  const first = daily[0].date;
  const from = range === 'all' ? first : new Date(Math.max(first, addDays(today, -Number(range))));
  const to = today;
  const inRange = (pt) => pt.date >= from && pt.date <= to;
  const d = daily.filter(inRange);
  const a = avg.filter(inRange);
  if (!a.length) {
    host.innerHTML = '<div class="empty muted small" style="padding:36px 0;text-align:center">No weigh-ins in this range.</div>';
    return;
  }

  // Goal path from the first average point to the target date, clipped to the visible range.
  const line = goalLine(avg[0], p.goalWeightKg, p.targetDate);
  const goalAt = (date) => {
    if (line.length < 2) return null;
    const [s, e] = line;
    if (date < s.date) return null;
    if (date >= e.date) return e.kg;
    return s.kg + ((e.kg - s.kg) * (date - s.date)) / (e.date - s.date);
  };
  const gStart = line.length ? new Date(Math.max(line[0].date, from)) : null;
  const goalPts = gStart && gStart <= to ? [{ date: gStart, kg: goalAt(gStart) }, { date: to, kg: goalAt(to) }] : [];

  const W = Math.max(280, host.clientWidth || 320);
  const H = 220;
  const m = { l: 40, r: 10, t: 10, b: 24 };
  const vals = [...d, ...a, ...goalPts].map((x) => displayWeight(x.kg, u));
  let lo = Math.min(...vals); let hi = Math.max(...vals);
  const pad = Math.max((hi - lo) * 0.12, u === 'metric' ? 0.5 : 1);
  lo -= pad; hi += pad;
  const span = Math.max(to - from, 86_400_000);
  const x = (date) => m.l + ((date - from) / span) * (W - m.l - m.r);
  const y = (kg) => m.t + (1 - (displayWeight(kg, u) - lo) / (hi - lo)) * (H - m.t - m.b);
  const path = (pts) => pts.map((pt, i) => `${i ? 'L' : 'M'}${x(pt.date).toFixed(1)},${y(pt.kg).toFixed(1)}`).join('');

  // Nice ticks
  const step = niceStep((hi - lo) / 4);
  const yTicks = [];
  for (let v = Math.ceil(lo / step) * step; v <= hi; v += step) yTicks.push(v);
  const days = span / 86_400_000;
  const xTicks = [];
  const every = days <= 35 ? 7 : days <= 100 ? 14 : days <= 200 ? 30 : 60;
  for (let t = new Date(to); t >= from; t = addDays(t, -every)) xTicks.push(new Date(t));
  const fmtX = (t) => t.toLocaleDateString(undefined, { month: 'short', day: 'numeric' });
  const yPx = (v) => m.t + (1 - (v - lo) / (hi - lo)) * (H - m.t - m.b);

  host.innerHTML = `<svg class="chart" viewBox="0 0 ${W} ${H}" width="${W}" height="${H}" role="img" aria-label="Weight trend chart">
    ${yTicks.map((v) => `<line x1="${m.l}" x2="${W - m.r}" y1="${yPx(v)}" y2="${yPx(v)}" stroke="var(--line)" stroke-width="1"/>
      <text x="${m.l - 6}" y="${yPx(v) + 4}" text-anchor="end">${round(v, step < 1 ? 1 : 0)}</text>`).join('')}
    ${xTicks.map((t) => `<text x="${x(t)}" y="${H - 6}" text-anchor="${x(t) > W - 30 ? 'end' : 'middle'}">${fmtX(t)}</text>`).join('')}
    ${goalPts.length ? `<path d="${path(goalPts)}" fill="none" stroke="var(--purple)" stroke-width="2" stroke-dasharray="5 4"/>` : ''}
    ${d.map((pt) => `<circle cx="${x(pt.date)}" cy="${y(pt.kg)}" r="2.5" fill="var(--text-2)" opacity=".55"/>`).join('')}
    <path d="${path(a)}" fill="none" stroke="var(--accent)" stroke-width="2" stroke-linejoin="round" stroke-linecap="round"/>
    <g data-cross visibility="hidden">
      <line data-cl y1="${m.t}" y2="${H - m.b}" stroke="var(--text-2)" stroke-width="1"/>
      <circle data-cd r="4" fill="var(--accent)" stroke="var(--card)" stroke-width="2"/>
    </g>
    <rect data-hit x="${m.l}" y="0" width="${W - m.l - m.r}" height="${H}" fill="transparent"/>
  </svg><div class="tooltip" data-tip hidden></div>`;

  const svg = host.querySelector('svg');
  const cross = svg.querySelector('[data-cross]');
  const tip = host.querySelector('[data-tip]');
  const move = (ev) => {
    const r = svg.getBoundingClientRect();
    const px = ((ev.clientX - r.left) / r.width) * W;
    let best = a[0];
    for (const pt of a) if (Math.abs(x(pt.date) - px) < Math.abs(x(best.date) - px)) best = pt;
    const raw = d.find((pt) => pt.key === best.key);
    const cx = x(best.date);
    cross.setAttribute('visibility', 'visible');
    cross.querySelector('[data-cl]').setAttribute('x1', cx);
    cross.querySelector('[data-cl]').setAttribute('x2', cx);
    cross.querySelector('[data-cd]').setAttribute('cx', cx);
    cross.querySelector('[data-cd]').setAttribute('cy', y(best.kg));
    const goal = goalAt(best.date);
    tip.innerHTML = `<b>${fmtX(best.date)}</b><br>Avg ${formatWeight(best.kg, u)}${raw ? ` · Weighed ${formatWeight(raw.kg, u)}` : ''}${goal != null ? `<br><span class="muted">Goal path ${formatWeight(goal, u)}</span>` : ''}`;
    tip.hidden = false;
    const scale = r.width / W;
    const left = Math.min(Math.max(cx * scale - tip.offsetWidth / 2, 0), r.width - tip.offsetWidth);
    tip.style.left = `${left}px`;
    tip.style.top = `${Math.max(0, y(best.kg) * scale - tip.offsetHeight - 12)}px`;
  };
  const hide = () => { cross.setAttribute('visibility', 'hidden'); tip.hidden = true; };
  const hit = svg.querySelector('[data-hit]');
  hit.addEventListener('pointermove', move);
  hit.addEventListener('pointerdown', move);
  hit.addEventListener('pointerleave', hide);
}

function niceStep(raw) {
  const pow = 10 ** Math.floor(Math.log10(raw || 1));
  const n = raw / pow;
  return (n <= 1 ? 1 : n <= 2 ? 2 : n <= 5 ? 5 : 10) * pow;
}
