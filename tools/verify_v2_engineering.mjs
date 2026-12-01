import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { evidenceId, reviewWindow, validateReview } from './ai_review_logic.mjs';

const window = reviewWindow('2026-12-01');
const schema = readFileSync(join(process.cwd(), 'entry/src/main/ets/db/schemaSql.ets'), 'utf8');
for (const table of ['ai_profile', 'ai_profile_revision', 'ai_memory_revision', 'ai_workout_feedback', 'ai_provider_config', 'ai_consent', 'ai_data_permission', 'ai_context_pack', 'ai_evidence', 'ai_request', 'ai_review', 'ai_recommendation', 'ai_review_question']) {
  assert(schema.includes(table), `missing v2 table ${table}`);
}
const provider = readFileSync(join(process.cwd(), 'entry/src/main/ets/common/AIProviderService.ets'), 'utf8');
assert(provider.includes('https://api.deepseek.com'));
assert(provider.includes('deepseek-flash'));
assert(provider.includes('connectTimeout: 10000'));
assert(provider.includes('readTimeout: 30000'));
assert.deepEqual(window, {
  reportStart: '2026-11-25', reportEnd: '2026-12-01',
  compareStart: '2026-10-28', compareEnd: '2026-11-24'
});
const evidence = [{ id: evidenceId('sessions', window.reportStart, window.reportEnd, 1) }];
const valid = {
  schema_version: 'weekly-review-output/v1', facts: { sessions: 2 },
  observations: [{ text: '本周有两次训练。', evidence_ids: [evidence[0].id] }],
  recommendations: [{ id: 'log-recovery', text: '记录训练后的恢复感受。', scope: 'logging', evidence_ids: [evidence[0].id] }],
  questions: [], data_quality: 'limited'
};
assert.equal(validateReview(valid, evidence).valid, true);
assert.equal(validateReview({ ...valid, unknown: true }, evidence).valid, false);
assert.equal(validateReview({ ...valid, recommendations: [{ ...valid.recommendations[0], evidence_ids: ['missing'] }] }, evidence).valid, false);
assert.equal(validateReview({ ...valid, observations: [{ text: 'x', evidence_ids: [evidence[0].id] }], data_quality: 'invalid' }, evidence).valid, false);
assert.equal(validateReview({ ...valid, facts: { latest_date: '2020-01-01' } }, evidence, window).valid, false);
assert.equal(validateReview({ ...valid, facts: { volume: 1000000001 } }, evidence, window).valid, false);

console.log('v2 engineering fixtures passed');
