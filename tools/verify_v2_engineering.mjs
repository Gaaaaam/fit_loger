import assert from 'node:assert/strict';
import { load, sqliteStore } from './cardio_test_utils.mjs';

const models = load('model/AIModels.ets', ['AIContextPack', 'AIDataPermissions', 'AIEvidence', 'AIMemory', 'AIProfile',
  'AIRecommendation', 'AIReviewQuestion', 'AIReview', 'WorkoutFeedback', 'CONTEXT_PACK_VERSION', 'METRICS_VERSION',
  'REVIEW_SCHEMA_VERSION', 'OUTPUT_SCHEMA_VERSION']);
const dates = load('common/DateUtil.ets', ['addDays']);
const today = '2026-12-01';
const review = load('common/AIReviewLogic.ets', ['reviewWindow', 'addEvidence', 'validateReview', 'reviewFromJson'], { ...models, ...dates });
const cardio = load('model/CardioModels.ets', ['CardioMetrics']);
const trend = load('common/TrendLogic.ets', ['TrendSetRow', 'TrendWeightRow', 'buildLiftSeries', 'isCompletedCardioSegment',
  'isWorkSet', 'pickKeyLifts', 'setVolume'], { ...cardio, ...dates });
const context = load('common/AIContextLogic.ets', ['addBodyFacts', 'addTrainingFacts'], { ...trend, ...review });
const window = review.reviewWindow(today);
assert.deepEqual({ ...window }, {
  reportStart: '2026-11-25', reportEnd: today, compareStart: '2026-10-28', compareEnd: '2026-11-24'
});

const { db, store, relationalStore } = sqliteStore();
relationalStore.TransactionType = { IMMEDIATE: 1 };
store.createTransaction = async () => {
  store.beginTransaction();
  return { querySql: store.querySql, execute: store.executeSql, insert: store.insert,
    commit: store.commit, rollback: store.rollBack };
};
const schema = load('db/schemaSql.ets', ['SQL_CREATE_EXERCISES', 'SQL_CREATE_WORKOUT_DAYS', 'SQL_CREATE_DAY_EXERCISES',
  'SQL_CREATE_WORKOUT_SETS', 'SQL_CREATE_BODY_METRICS', 'SQL_CREATE_V2_SCHEMA']);
for (const sql of Object.values(schema).flat()) db.exec(sql);
const database = { getStore: () => store };
const storage = load('db/CardioStorage.ets', ['CARDIO_SELECT', 'readCardioMetrics'], cardio);
const types = load('model/types.ets', ['toRecordType'], { $r: key => key });
const workouts = load('db/WorkoutRepository.ets', ['WorkoutRepository'], {
  ...trend, ...storage, ...types, WorkoutDatabase: database
});

let response;
let request;
let destroyed = 0;
const http = {
  RequestMethod: { POST: 'POST' }, HttpDataType: { STRING: 'string' },
  createHttp: () => ({
    async request(url, options) {
      request = { url, ...options };
      if (response instanceof Error) throw response;
      return response;
    },
    destroy() { destroyed++; }
  })
};
const provider = load('common/AIProviderService.ets', ['requestStructuredReview', 'validateProviderUrl', 'DEFAULT_BASE_URL',
  'DEFAULT_PROVIDER', 'DEFAULT_MODEL'], { ...models, ...review, http });
const { AIRepository: repo } = load('db/AIRepository.ets', ['AIRepository'], {
  ...models, ...context, ...review, ...provider, ...workouts, relationalStore, WorkoutDatabase: database, todayString: () => today
});
const status = id => db.prepare('SELECT status FROM ai_context_pack WHERE id = ?').get(id).status;
const count = table => db.prepare(`SELECT count(*) AS count FROM ${table}`).get().count;

await assert.rejects(repo.createContextPack());
assert.equal(count('ai_context_pack'), 0);
await repo.saveConsent(true);
const empty = await repo.createContextPack();
assert.equal(empty.pack.facts.report_sessions, 0);
assert.equal(empty.pack.dataQuality, 'insufficient');
assert.equal(empty.pack.profile, null);
assert.equal(empty.pack.facts.compare_sessions, undefined);
db.exec(`
  INSERT INTO exercises (id, name, part_key, record_type, movement_pattern, is_bodyweight) VALUES
    ('squat', '深蹲', 'leg', 'reps', 'squat', 0), ('row', '划船机', 'cardio', 'cardio', 'cardio', 0),
    ('pullup', '引体向上', 'back', 'reps', 'pull', 1);
  INSERT INTO workout_days (id, date) VALUES (1, '2026-11-25'), (2, '2026-11-27'), (3, '2026-11-24'),
    (4, '2026-10-27'), (5, '2026-12-02');
  INSERT INTO day_exercises (id, day_id, exercise_id, sort_order) VALUES (1, 1, 'squat', 0), (2, 2, 'row', 0),
    (3, 3, 'squat', 0), (4, 4, 'squat', 0), (5, 5, 'squat', 0), (6, 1, 'pullup', 1);
  INSERT INTO workout_sets (day_exercise_id, weight, reps, is_warmup, status, sort_order) VALUES
    (1, 50, 5, 0, 'done', 0), (1, 10, 10, 1, 'done', 1), (1, 100, 6, 0, 'planned', 2),
    (3, 40, 5, 0, 'done', 0), (4, 999, 5, 0, 'done', 0), (5, 999, 5, 0, 'done', 0);
  INSERT INTO body_metrics (date, weight_kg) VALUES ('2026-11-25', 70), ('2026-11-27', 71), ('2026-12-02', 100);
  INSERT INTO ai_profile_revision (id, goal_code, training_days_code, session_duration_code, equipment_json, created_at, effective_at)
    VALUES (1, 'strength', '3', '46_60', '["barbell"]', 1, 1);
  INSERT INTO ai_profile (id, current_revision_id) VALUES (1, 1);
`);
const single = await repo.createContextPack();
assert.equal(single.pack.dataQuality, 'limited');
assert.equal(single.pack.facts.report_work_sets, 1);
assert.equal(single.pack.facts.report_volume_kg, 250);
assert.equal(single.pack.facts.lift_1_latest, 50 * (1 + 5 / 30));
assert.equal(single.pack.facts.compare_sessions, undefined);
db.exec(`INSERT INTO workout_sets (day_exercise_id, duration_sec, distance_m, status, sort_order) VALUES (2, 600, 1500, 'done', 0);
  INSERT INTO workout_sets (day_exercise_id, reps, sort_order) VALUES (6, 2, 0);`);
for (const [date, pain] of [['2026-11-25', { status: 'none' }], ['2026-11-26', { status: 'skipped' }],
  ['2026-11-27', { status: 'reported', part: 'knee', severity: 'mild' }], ['2026-11-24', { status: 'none' }]]) {
  const feedback = new models.WorkoutFeedback();
  feedback.workoutDate = date;
  feedback.pain = pain;
  await repo.saveFeedback(feedback);
}
const memory = new models.AIMemory();
memory.value = '偏好自由重量';
const firstMemoryId = await repo.saveMemory(memory);
memory.value = '偏好短时训练';
const secondMemoryId = await repo.saveMemory(memory);
assert.equal(status(single.id), 'invalidated');
const draft = await repo.createContextPack();
const pack = draft.pack;
assert.equal(pack.dataQuality, 'sufficient');
assert.equal(pack.facts.report_sessions, 2);
assert.equal(pack.facts.report_work_sets, 2);
assert.equal(pack.facts.report_volume_kg, 390);
assert.equal(pack.facts.report_cardio_seconds, 600);
assert.equal(pack.facts.report_cardio_distance_m, 1500);
assert.equal(pack.facts.compare_sessions, 1);
assert.equal(pack.facts.compare_volume_kg, 200);
assert.equal(pack.facts.body_latest_kg, 71);
assert.equal(pack.facts.body_change_kg, 1);
assert.equal(pack.profile.goalCode, 'strength');
assert.equal(db.prepare('SELECT profile_revision_id FROM ai_context_pack WHERE id = ?').get(draft.id).profile_revision_id, 1);
assert.deepEqual(Array.from(pack.feedback, item => item.pain.status), ['none', 'skipped', 'reported']);
assert.deepEqual(Array.from(pack.memories, item => item.value), ['偏好自由重量', '偏好短时训练']);
assert.equal(db.prepare('SELECT count(*) AS count FROM ai_evidence WHERE context_pack_id = ?').get(draft.id).count, pack.evidence.length);
const repeated = await repo.createContextPack();
assert.equal(repeated.pack.evidence[0].id, pack.evidence[0].id);
assert.notEqual(repeated.id, draft.id);

const evidence = pack.evidence.find(row => row.metricKey === 'report_sessions').id;
const output = {
  schema_version: models.OUTPUT_SCHEMA_VERSION,
  facts: { report_sessions: 2 },
  observations: [{ text: '本周有两次训练。', evidence_ids: [evidence] }],
  recommendations: [{ id: 'log-recovery', text: '记录训练后的恢复感受。', scope: 'logging', evidence_ids: [evidence] }],
  questions: [{ id: 'recovery', text: '训练后恢复如何？' }],
  data_quality: 'sufficient'
};
assert.equal(review.validateReview(output, pack).valid, true);
assert.equal(review.reviewFromJson(output).questions[0].text, '训练后恢复如何？');
for (const invalid of [
  { ...output, unknown: true }, { ...output, facts: { unknown_exercise_id: 'unknown' } },
  { ...output, facts: { report_sessions: 99 } }, { ...output, facts: { report_sessions: {} } },
  { ...output, facts: { latest_date: '2020-01-01' } }, { ...output, facts: { volume: 1e12 } },
  { ...output, questions: undefined }, { ...output, questions: [42] }, { ...output, questions: [{ id: 'q', text: ' ' }] },
  { ...output, questions: [{ id: 'q', text: 'x', answer: '模型擅自回答' }] },
  { ...output, questions: [...output.questions, ...output.questions] },
  { ...output, recommendations: [{ ...output.recommendations[0], evidence_ids: ['missing'] }] },
  { ...output, observations: [{ text: 'x', evidence_ids: [] }] }, { ...output, data_quality: 'limited' }
]) assert.equal(review.validateReview(invalid, pack).valid, false, JSON.stringify(invalid));

const completion = (content, finish_reason = 'stop') => ({ choices: [{ finish_reason, message: { content } }] });
const config = { provider: provider.DEFAULT_PROVIDER, baseUrl: provider.DEFAULT_BASE_URL, model: provider.DEFAULT_MODEL };
const apiKey = 'test-key-not-real';
response = { responseCode: 200, result: JSON.stringify(completion(JSON.stringify(output))) };
const success = await provider.requestStructuredReview(config, apiKey, pack);
assert.equal(success.ok, true);
assert.deepEqual(JSON.parse(success.rawJson), output);
assert.equal(request.url, 'https://api.deepseek.com/chat/completions');
assert.equal(request.connectTimeout, 10000);
assert.equal(request.readTimeout, 30000);
const sent = JSON.parse(JSON.parse(request.extraData).messages[1].content);
assert.deepEqual(sent.memories[0], ['preference', '偏好自由重量']);
assert.equal(sent.id, undefined);
assert.equal(request.extraData.includes(apiKey), false);
for (const result of ['{', '{}', JSON.stringify(completion('   ')), JSON.stringify(completion('[]')),
  JSON.stringify(completion(JSON.stringify(output), 'length')), JSON.stringify(completion(JSON.stringify({ ...output, facts: { invented: 1 } })))]) {
  response = { responseCode: 200, result };
  assert.equal((await provider.requestStructuredReview(config, apiKey, pack)).errorCategory, 'schema_validation');
}
for (const [responseCode, category] of [[401, 'auth'], [429, 'rate_limit'], [413, 'context_limit'], [503, 'network']]) {
  response = { responseCode, result: `provider may echo ${apiKey}` };
  const failure = await provider.requestStructuredReview(config, apiKey, pack);
  assert.equal(failure.errorCategory, category);
  assert.equal(JSON.stringify(failure).includes(apiKey), false);
}
response = new Error('timeout');
assert.equal((await provider.requestStructuredReview(config, apiKey, pack)).errorCategory, 'network');
assert.equal(destroyed, 12);
assert.equal((await provider.requestStructuredReview({ ...config, baseUrl: 'http://example.test' }, apiKey, pack)).ok, false);
assert.equal(destroyed, 12);

memory.id = String(firstMemoryId);
memory.value = '偏好杠铃';
const editedId = await repo.saveMemory(memory);
assert.equal(status(draft.id), 'invalidated');
await assert.rejects(repo.saveMemory(memory), /记忆已变更/);
const edited = await repo.createContextPack();
assert.deepEqual(Array.from(edited.pack.memories, row => row.id), [String(secondMemoryId), String(editedId)]);
await repo.deleteMemory(secondMemoryId);
assert.equal(status(edited.id), 'invalidated');
const afterDelete = await repo.createContextPack();
assert.deepEqual(Array.from(afterDelete.pack.memories, row => row.value), ['偏好杠铃']);

await repo.savePermission('bodyMetrics', false);
assert.equal(status(afterDelete.id), 'invalidated');
const withoutBody = await repo.createContextPack();
assert.equal(withoutBody.pack.facts.body_latest_kg, undefined);
assert.equal(withoutBody.pack.facts.report_volume_kg, 250, 'body weight must not leak through training volume');
for (const key of ['profile', 'feedback', 'memories', 'trainingMetrics']) await repo.savePermission(key, false);
const excluded = await repo.createContextPack();
assert.equal(excluded.pack.profile, null);
assert.equal(excluded.pack.memories.length + excluded.pack.feedback.length + excluded.pack.evidence.length, 0);
assert.deepEqual({ ...excluded.pack.facts }, {});
db.prepare("UPDATE ai_context_pack SET status = 'sent' WHERE id = ?").run(draft.id);
const [createdBeforeRevoke] = await Promise.all([repo.createContextPack(), repo.saveConsent(false)]);
assert.equal(await repo.hasConsent(), false);
assert.equal(status(excluded.id), 'invalidated');
assert.equal(status(createdBeforeRevoke.id), 'invalidated');
assert.equal(status(draft.id), 'sent');
await assert.rejects(repo.createContextPack());
await repo.saveConsent(true);
assert.equal(status(excluded.id), 'invalidated', 'granting again does not revive old packs');

function addReview(id, packId, requestId) {
  db.prepare(`INSERT INTO ai_request (id, context_pack_id, status, model, prompt_version, output_schema_version, metrics_version)
    VALUES (?, ?, 'succeeded', 'test', 'p', 's', 'm')`).run(requestId, packId);
  db.prepare(`INSERT INTO ai_review (id, request_id, context_pack_id, status, review_json, provider, model,
    prompt_version, output_schema_version, metrics_version, created_at) VALUES (?, ?, ?, 'available', '{}', 'test', 'test', 'p', 's', 'm', 1)`)
    .run(id, requestId, packId);
}
addReview(1, draft.id, 1);
addReview(2, draft.id, 2);
addReview(3, repeated.id, 3);
db.exec(`INSERT INTO ai_recommendation (id, review_id, text, evidence_ids_json, scope, status, created_at, updated_at)
  VALUES ('rec', 1, 'x', '[]', 'fact', 'ignored', 1, 1);
  INSERT INTO ai_review_question (id, review_id, question_text, answer, created_at, updated_at) VALUES ('q', 1, 'x', 'a', 1, 1);
  CREATE TRIGGER fail_review_delete BEFORE DELETE ON ai_review BEGIN SELECT RAISE(ABORT, 'forced storage failure'); END;`);
await assert.rejects(repo.deleteReview(1), /forced storage failure/);
assert.equal(count('ai_recommendation'), 1);
assert.equal(count('ai_review_question'), 1);
db.exec('DROP TRIGGER fail_review_delete');
await repo.deleteReview(1);
assert.equal(count('ai_recommendation'), 0);
assert.equal(count('ai_review_question'), 0);
assert.equal(count('ai_request'), 2);
const evidenceCount = id => db.prepare('SELECT count(*) AS count FROM ai_evidence WHERE context_pack_id = ?').get(id).count;
assert.equal(evidenceCount(draft.id), pack.evidence.length, 'shared evidence is still in use');
await repo.deleteReview(2);
await repo.deleteReview(2);
assert.equal(evidenceCount(draft.id), 0);
assert.equal(evidenceCount(repeated.id), pack.evidence.length);
assert.equal(count('ai_request'), 1);
assert.equal(count('ai_review'), 1);
db.close();

console.log('Actual ArkTS v2 Context Pack, consent, memory, review validation, Provider and SQLite deletion checks passed.');
