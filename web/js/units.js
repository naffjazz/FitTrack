// Conversions and formatting. Everything is stored in metric; units only affect display.
export const LB_PER_KG = 2.2046226218;
export const CM_PER_INCH = 2.54;

export const kgFromDisplay = (value, units) => (units === 'metric' ? value : value / LB_PER_KG);
export const displayWeight = (kg, units) => (units === 'metric' ? kg : kg * LB_PER_KG);
export const weightUnit = (units) => (units === 'metric' ? 'kg' : 'lb');

export function formatWeight(kg, units, decimals = 1) {
  const v = displayWeight(kg, units);
  return `${round(v, decimals)} ${weightUnit(units)}`;
}

export const cmFromFeetInches = (feet, inches) => (feet * 12 + inches) * CM_PER_INCH;

export function feetInchesFromCm(cm) {
  const total = Math.round(cm / CM_PER_INCH);
  return { feet: Math.floor(total / 12), inches: total % 12 };
}

export function formatHeight(cm, units) {
  if (units === 'metric') return `${Math.round(cm)} cm`;
  const { feet, inches } = feetInchesFromCm(cm);
  return `${feet}′ ${inches}″`;
}

/** Parses user-entered numbers, accepting "," or "." as decimal separator. Returns null if invalid. */
export function parseNumber(text) {
  if (text === null || text === undefined) return null;
  const cleaned = String(text).trim().replace(',', '.');
  if (cleaned === '') return null;
  const v = Number(cleaned);
  return Number.isFinite(v) ? v : null;
}

export function round(value, decimals = 1) {
  const f = 10 ** decimals;
  return Math.round(value * f) / f;
}

// ---- Dates (local time; days are keyed as YYYY-MM-DD) ----
export function dayKey(date = new Date()) {
  const d = new Date(date);
  const m = String(d.getMonth() + 1).padStart(2, '0');
  const day = String(d.getDate()).padStart(2, '0');
  return `${d.getFullYear()}-${m}-${day}`;
}

export function dateFromKey(key) {
  const [y, m, d] = key.split('-').map(Number);
  return new Date(y, m - 1, d);
}

export function addDays(date, n) {
  const d = new Date(date);
  d.setDate(d.getDate() + n);
  return d;
}

export function startOfDay(date = new Date()) {
  const d = new Date(date);
  d.setHours(0, 0, 0, 0);
  return d;
}

/** Whole calendar days from a to b (b - a), DST-safe. */
export function daysBetween(a, b) {
  const ua = Date.UTC(a.getFullYear(), a.getMonth(), a.getDate());
  const ub = Date.UTC(b.getFullYear(), b.getMonth(), b.getDate());
  return Math.round((ub - ua) / 86_400_000);
}

/** 1 = Sunday … 7 = Saturday (same numbering as the iOS app). */
export const weekdayNumber = (date) => new Date(date).getDay() + 1;

export const WEEKDAY_NAMES = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'];
export const WEEKDAY_SHORT = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
