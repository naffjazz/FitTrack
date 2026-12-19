// Small UI helpers shared by the views.
const ESC = { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' };
/** Escapes text for safe insertion into HTML (user input and Claude output always go through this). */
export const esc = (v) => String(v ?? '').replace(/[&<>"']/g, (c) => ESC[c]);

export const int = (n) => Math.round(n || 0).toLocaleString();

export const COLORS = { calories: 'var(--cal)', protein: 'var(--protein)', carbs: 'var(--carbs)', fat: 'var(--fat)', water: 'var(--water)' };

/** SVG progress ring. Over 100% draws a second, darker lap. */
export function ring(progress, color, size = 140, width = 14, center = '') {
  const r = (size - width) / 2;
  const c = 2 * Math.PI * r;
  const p = Math.max(0, progress || 0);
  const first = Math.min(p, 1);
  const second = p > 1 ? Math.min(p - 1, 1) : 0;
  const circle = (frac, extra = '') => `<circle cx="${size / 2}" cy="${size / 2}" r="${r}" fill="none" stroke="${color}" stroke-width="${width}" stroke-linecap="round" stroke-dasharray="${c}" stroke-dashoffset="${c * (1 - frac)}" ${extra}/>`;
  return `<div class="ring" style="width:${size}px;height:${size}px">
    <svg width="${size}" height="${size}" viewBox="0 0 ${size} ${size}" aria-hidden="true">
      <circle cx="${size / 2}" cy="${size / 2}" r="${r}" fill="none" stroke="${color}" stroke-opacity=".18" stroke-width="${width}"/>
      ${first > 0 ? circle(first) : ''}
      ${second > 0 ? circle(second, 'style="filter:brightness(.7)"') : ''}
    </svg>
    <div class="center">${center}</div>
  </div>`;
}

export function bar(progress, color) {
  const pct = Math.min(Math.max(progress || 0, 0), 1) * 100;
  return `<div class="bar" role="progressbar" aria-valuenow="${Math.round(pct)}" aria-valuemin="0" aria-valuemax="100"><i style="width:${pct}%;background:${color}"></i></div>`;
}

export function seg(name, options, value) {
  return `<div class="seg" role="group" data-seg="${esc(name)}">${options.map(([v, label]) =>
    `<button type="button" data-value="${esc(v)}" aria-pressed="${String(v) === String(value)}">${esc(label)}</button>`).join('')}</div>`;
}

export function toggle(name, checked, label) {
  return `<label class="switch"><input type="checkbox" name="${esc(name)}" ${checked ? 'checked' : ''} aria-label="${esc(label)}"><span></span></label>`;
}

/** Wires up segmented controls inside `root`: clicking sets aria-pressed and calls onChange(name, value). */
export function bindSegs(root, onChange) {
  root.querySelectorAll('[data-seg]').forEach((g) => {
    g.addEventListener('click', (e) => {
      const b = e.target.closest('button[data-value]');
      if (!b) return;
      g.querySelectorAll('button').forEach((x) => x.setAttribute('aria-pressed', String(x === b)));
      onChange(g.dataset.seg, b.dataset.value);
    });
  });
}

export const segValue = (root, name) => root.querySelector(`[data-seg="${name}"] button[aria-pressed="true"]`)?.dataset.value;

// ---- Toast ----
let toastTimer;
export function toast(message, action) {
  const el = document.getElementById('toast');
  el.innerHTML = `<span>${esc(message)}</span>${action ? `<button type="button">${esc(action.label)}</button>` : ''}`;
  el.hidden = false;
  if (action) el.querySelector('button').onclick = () => { el.hidden = true; action.run(); };
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => { el.hidden = true; }, action ? 5000 : 2500);
}

// ---- Sheet (modal dialog) ----
export function openSheet({ title, body, primary, onMount, onClose }) {
  const d = document.getElementById('sheet');
  d.innerHTML = `<div class="sheet-head">
      <button type="button" class="link" data-sheet-close>Close</button>
      <strong>${esc(title)}</strong>
      ${primary ? `<button type="button" class="link" data-sheet-primary><b>${esc(primary)}</b></button>` : '<span style="width:56px"></span>'}
    </div><div class="sheet-body">${body}</div>`;
  d.querySelector('[data-sheet-close]').onclick = () => closeSheet();
  d.onclose = () => onClose?.();
  if (!d.open) d.showModal();
  onMount?.(d);
  return d;
}
export const closeSheet = () => { const d = document.getElementById('sheet'); if (d.open) d.close(); };

// ---- Busy overlay ----
export function busy(on, text = 'Working…') {
  document.getElementById('overlay').hidden = !on;
  document.getElementById('overlay-text').textContent = text;
}

export const errorText = (e) => e?.message || String(e);

export function download(filename, text) {
  const a = document.createElement('a');
  a.href = URL.createObjectURL(new Blob([text], { type: 'application/json' }));
  a.download = filename;
  a.click();
  setTimeout(() => URL.revokeObjectURL(a.href), 1000);
}
