import { test } from 'node:test';
import assert from 'node:assert/strict';

const mem = new Map();
globalThis.localStorage = { getItem: (k) => mem.get(k) ?? null, setItem: (k, v) => mem.set(k, String(v)), removeItem: (k) => mem.delete(k) };
const { sendStructured, setApiKey, clearApiKey, estimateMeal, MODEL } = await import('../js/claude.js');

const reply = (obj, stop = 'end_turn', status = 200, headers = {}) => ({
  ok: status < 300, status, statusText: 'x', headers: { get: (h) => headers[h] ?? null },
  json: async () => (status < 300 ? { stop_reason: stop, content: [{ type: 'text', text: JSON.stringify(obj) }] } : { error: { message: 'bad' } }),
});

test('missing key is reported before any request', async () => {
  clearApiKey();
  await assert.rejects(sendStructured({ system: 's', user: 'u', schema: {}, fetchImpl: () => assert.fail('no fetch') }), { code: 'missing_key' });
});

test('sends the expected request and parses JSON', async () => {
  setApiKey('sk-ant-test');
  let seen;
  const out = await sendStructured({ system: 's', user: 'u', schema: { type: 'object' }, fetchImpl: async (url, init) => { seen = { url, init }; return reply({ ok: true }); } });
  assert.deepEqual(out, { ok: true });
  const body = JSON.parse(seen.init.body);
  assert.equal(seen.url, 'https://api.anthropic.com/v1/messages');
  assert.equal(body.model, MODEL);
  assert.equal(body.output_config.format.type, 'json_schema');
  assert.equal(seen.init.headers['x-api-key'], 'sk-ant-test');
  assert.equal(seen.init.headers['anthropic-dangerous-direct-browser-access'], 'true');
});

test('refusal, truncation and bad key map to clear errors', async () => {
  setApiKey('sk-ant-test');
  await assert.rejects(sendStructured({ system: 's', user: 'u', schema: {}, fetchImpl: async () => reply({}, 'refusal') }), { code: 'refusal' });
  await assert.rejects(sendStructured({ system: 's', user: 'u', schema: {}, fetchImpl: async () => reply({}, 'max_tokens') }), { code: 'truncated' });
  await assert.rejects(sendStructured({ system: 's', user: 'u', schema: {}, fetchImpl: async () => reply({}, '', 401) }), { code: 'invalid_key' });
});

test('retries a 529 then succeeds', async () => {
  setApiKey('sk-ant-test');
  let n = 0;
  const out = await sendStructured({ system: 's', user: 'u', schema: {}, fetchImpl: async () => (++n === 1 ? reply({}, '', 529, { 'retry-after': '0.01' }) : reply({ ok: 1 })) });
  assert.equal(n, 2);
  assert.deepEqual(out, { ok: 1 });
});

test('meal estimate rejects absurd calories', async () => {
  setApiKey('sk-ant-test');
  const est = { mealName: 'x', items: [], calories: 50000, proteinG: 0, carbsG: 0, fatG: 0, confidence: 'low', notes: '' };
  await assert.rejects(estimateMeal('pizza', { fetchImpl: async () => reply(est) }), { code: 'validation' });
});
