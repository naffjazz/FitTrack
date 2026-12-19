// Every Claude API call goes through this module.
// Messages API called directly from the browser (CORS is allowed when the
// `anthropic-dangerous-direct-browser-access` header is set). Uses structured outputs
// (output_config.format) so replies always match a JSON schema.
import { planSchema, planProblems, SYSTEM_PROMPT, repairPrompt } from './plan.js';

export const MODEL = 'claude-sonnet-5-5';
const ENDPOINT = 'https://api.anthropic.com/v1/messages';
const API_VERSION = '2026-10-21';
const FALLBACK_BETA = 'server-side-fallback-2026-07-01';
const KEY_STORAGE = 'fittrack.anthropicKey';

export class ClaudeError extends Error {
  constructor(code, message) { super(message); this.code = code; }
}

// ---- API key (browser storage: localStorage on this device only) ----
export const getApiKey = () => { try { return localStorage.getItem(KEY_STORAGE) || ''; } catch { return ''; } };
export const setApiKey = (k) => localStorage.setItem(KEY_STORAGE, k.trim());
export const clearApiKey = () => localStorage.removeItem(KEY_STORAGE);
export const maskedKey = () => { const k = getApiKey(); return k ? `${k.slice(0, 7)}…${k.slice(-4)}` : null; };

// ---- Loading state ----
let active = 0;
const listeners = new Set();
export const onLoadingChange = (fn) => listeners.add(fn);
export const isLoading = () => active > 0;
const setActive = (d) => { active += d; listeners.forEach((fn) => fn(active > 0)); };

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

function errorFromStatus(status, message) {
  if (status === 401 || status === 403) return new ClaudeError('invalid_key', 'Your API key was rejected. Check it in Settings → Claude API.');
  if (status === 429) return new ClaudeError('rate_limited', 'Too many requests right now. Try again in a minute.');
  if (status === 529) return new ClaudeError('overloaded', 'Claude is busy right now. Try again shortly.');
  return new ClaudeError('server', `Claude API error (${status}): ${message}`);
}

/** Sends one request with structured output and returns the parsed JSON. */
export async function sendStructured({ system, user, schema, effort = 'medium', maxTokens = 16000, fetchImpl = fetch }) {
  const key = getApiKey();
  if (!key) throw new ClaudeError('missing_key', 'Add your Anthropic API key in Settings → Claude API.');
  if (typeof navigator !== 'undefined' && navigator.onLine === false) {
    throw new ClaudeError('offline', "You're offline. Claude features need an internet connection.");
  }

  const body = {
    model: MODEL,
    max_tokens: maxTokens,
    system,
    messages: [{ role: 'user', content: user }],
    output_config: { effort, format: { type: 'json_schema', schema } },
    fallbacks: 'default',
  };

  setActive(1);
  try {
    for (let attempt = 1; ; attempt++) {
      let res;
      try {
        res = await fetchImpl(ENDPOINT, {
          method: 'POST',
          headers: {
            'content-type': 'application/json',
            'x-api-key': key,
            'anthropic-version': API_VERSION,
            'anthropic-beta': FALLBACK_BETA,
            'anthropic-dangerous-direct-browser-access': 'true',
          },
          body: JSON.stringify(body),
        });
      } catch (e) {
        if (attempt < 3) { await sleep(2000 * attempt); continue; }
        throw new ClaudeError('network', `Network problem: ${e.message}`);
      }

      if (res.ok) {
        const data = await res.json();
        if (data.stop_reason === 'refusal') throw new ClaudeError('refusal', 'Claude declined this request. Try rewording it.');
        if (data.stop_reason === 'max_tokens') throw new ClaudeError('truncated', 'The response was cut off. Please try again.');
        const text = (data.content || []).filter((b) => b.type === 'text').map((b) => b.text).join('');
        if (!text) throw new ClaudeError('empty', 'Claude returned an empty response.');
        try { return JSON.parse(text); } catch { throw new ClaudeError('decoding', "Couldn't read Claude's response."); }
      }

      let message = res.statusText;
      try { message = (await res.json())?.error?.message || message; } catch { /* keep statusText */ }
      const retryable = res.status === 429 || res.status >= 500;
      if (retryable && attempt < 3 && res.headers.get('x-should-retry') !== 'false') {
        const after = Number(res.headers.get('retry-after'));
        await sleep(Math.min(Number.isFinite(after) && after > 0 ? after : 2 * attempt, 20) * 1000);
        continue;
      }
      throw errorFromStatus(res.status, message);
    }
  } finally {
    setActive(-1);
  }
}

/** Generates (or adjusts) a weekly plan and validates it, with one repair attempt. */
export async function generatePlan(prompt, profile, opts = {}) {
  const schema = planSchema(profile.trainingWeekdays);
  let plan = await sendStructured({ system: SYSTEM_PROMPT, user: prompt, schema, effort: 'medium', ...opts });
  let problems = planProblems(plan, profile);
  if (problems.length) {
    plan = await sendStructured({ system: SYSTEM_PROMPT, user: repairPrompt(prompt, plan, problems), schema, effort: 'medium', ...opts });
    problems = planProblems(plan, profile);
  }
  if (problems.length) throw new ClaudeError('validation', `The plan didn't pass checks: ${problems.slice(0, 3).join('; ')}`);
  return plan;
}

// ---- Meal estimate ----
const MEAL_SYSTEM = `You are a nutrition estimator for a personal food log. Estimate calories and macros for the meal described, using typical restaurant or home portions when sizes aren't given (for chain restaurants, use their published standard portions). Break the meal into its components. Totals must equal the sum of the items. Keep mealName short (under 40 characters). confidence is "low", "medium" or "high". In notes, mention the assumptions that most affect the estimate, in one or two short sentences.`;

const num = { type: 'number' };
export const MEAL_SCHEMA = {
  type: 'object',
  additionalProperties: false,
  required: ['mealName', 'items', 'calories', 'proteinG', 'carbsG', 'fatG', 'confidence', 'notes'],
  properties: {
    mealName: { type: 'string' },
    items: {
      type: 'array',
      items: {
        type: 'object', additionalProperties: false,
        required: ['name', 'portion', 'calories', 'proteinG', 'carbsG', 'fatG'],
        properties: { name: { type: 'string' }, portion: { type: 'string' }, calories: num, proteinG: num, carbsG: num, fatG: num },
      },
    },
    calories: num, proteinG: num, carbsG: num, fatG: num,
    confidence: { type: 'string', enum: ['low', 'medium', 'high'] },
    notes: { type: 'string' },
  },
};

export async function estimateMeal(description, opts = {}) {
  const est = await sendStructured({
    system: MEAL_SYSTEM, user: `Estimate the nutrition for this meal:\n${description}`,
    schema: MEAL_SCHEMA, effort: 'low', maxTokens: 4000, ...opts,
  });
  if (!(est.calories >= 0 && est.calories < 10000)) throw new ClaudeError('validation', 'Calories out of range');
  return est;
}

export async function testConnection(opts = {}) {
  const r = await sendStructured({
    system: 'Reply with ok set to true.', user: 'Connection check', effort: 'low', maxTokens: 1000,
    schema: { type: 'object', additionalProperties: false, required: ['ok'], properties: { ok: { type: 'boolean' } } },
    ...opts,
  });
  if (!r.ok) throw new ClaudeError('empty', 'Unexpected reply.');
}
