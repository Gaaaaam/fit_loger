export const CONTEXT_PACK_VERSION = 'context-pack/v1';
export const METRICS_VERSION = 'metrics/v1';
export const OUTPUT_SCHEMA_VERSION = 'weekly-review-output/v1';

export function addDays(date, delta) {
  const [year, month, day] = date.split('-').map(Number);
  const value = new Date(year, month - 1, day + delta);
  return `${value.getFullYear()}-${String(value.getMonth() + 1).padStart(2, '0')}-${String(value.getDate()).padStart(2, '0')}`;
}

export function reviewWindow(today) {
  return {
    reportStart: addDays(today, -6),
    reportEnd: today,
    compareStart: addDays(today, -34),
    compareEnd: addDays(today, -7)
  };
}

export function evidenceId(metricKey, dateStart, dateEnd, sequenceNo) {
  return `${CONTEXT_PACK_VERSION}:${metricKey}:${dateStart}:${dateEnd}:${sequenceNo}`;
}

export function validateReview(value, evidence, context = null) {
  const errors = [];
  if (!value || Array.isArray(value) || typeof value !== 'object') return { valid: false, errors: ['response must be an object'] };
  const allowed = new Set(['schema_version', 'facts', 'observations', 'recommendations', 'questions', 'data_quality']);
  Object.keys(value).forEach(key => { if (!allowed.has(key)) errors.push(`unknown field ${key}`); });
  if (value.schema_version !== OUTPUT_SCHEMA_VERSION) errors.push('schema_version mismatch');
  if (!value.facts || Array.isArray(value.facts)) errors.push('facts is required');
  if (!Array.isArray(value.observations)) errors.push('observations is required');
  if (!Array.isArray(value.recommendations)) errors.push('recommendations is required');
  if (!Array.isArray(value.questions)) errors.push('questions is required');
  if (context && value.data_quality !== context.dataQuality) errors.push('data_quality mismatch');
  if (!context && !['sufficient', 'limited', 'insufficient'].includes(value.data_quality)) errors.push('data_quality invalid');
  validateFacts(value.facts, context, errors);
  const known = new Set(evidence.map(item => item.id));
  validateRows(value.observations, ['text', 'evidence_ids'], known, 'observation', errors);
  validateRecommendations(value.recommendations, known, errors);
  validateQuestions(value.questions, errors);
  return { valid: errors.length === 0, errors };
}

function validateFacts(value, context, errors) {
  if (!value || Array.isArray(value) || typeof value !== 'object') return;
  for (const [key, item] of Object.entries(value)) {
    if (context && (!Object.prototype.hasOwnProperty.call(context.facts, key) || context.facts[key] !== item)) {
      errors.push(`fact ${key} does not match local facts`);
    }
    if (typeof item === 'number' && (!Number.isFinite(item) || Math.abs(item) > 1000000000)) errors.push(`fact ${key} out of range`);
    if ((key.endsWith('_date') || key === 'date') && (typeof item !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(item) ||
      (context && (item < context.compareStart || item > context.reportEnd)))) errors.push(`fact ${key} date out of range`);
  }
}

function validateRows(rows, allowed, known, label, errors) {
  if (!Array.isArray(rows)) return;
  rows.forEach((item, index) => {
    if (!item || typeof item !== 'object' || Array.isArray(item)) { errors.push(`${label} ${index} invalid`); return; }
    Object.keys(item).forEach(key => { if (!allowed.includes(key)) errors.push(`${label} ${index} unknown field ${key}`); });
    if (typeof item.text !== 'string' || item.text.trim().length === 0 || item.text.length > 500) errors.push(`${label} ${index} text invalid`);
    checkEvidence(item.evidence_ids, known, `${label} ${index}`, errors);
  });
}

function validateRecommendations(rows, known, errors) {
  if (!Array.isArray(rows)) return;
  const ids = new Set();
  rows.forEach((item, index) => {
    if (!item || typeof item !== 'object' || Array.isArray(item)) { errors.push(`recommendation ${index} invalid`); return; }
    Object.keys(item).forEach(key => { if (!['id', 'text', 'scope', 'evidence_ids'].includes(key)) errors.push(`recommendation ${index} unknown field ${key}`); });
    if (!/^[A-Za-z0-9_-]{1,64}$/.test(item.id || '') || ids.has(item.id)) errors.push(`recommendation ${index} id invalid or duplicated`);
    ids.add(item.id);
    if (typeof item.text !== 'string' || item.text.trim().length === 0 || item.text.length > 500) errors.push(`recommendation ${index} text invalid`);
    if (!['fact', 'recovery', 'logging', 'question'].includes(item.scope)) errors.push(`recommendation ${index} scope invalid`);
    checkEvidence(item.evidence_ids, known, `recommendation ${index}`, errors);
  });
}

function validateQuestions(rows, errors) {
  if (!Array.isArray(rows)) return;
  const ids = new Set();
  rows.forEach((item, index) => {
    if (!item || typeof item !== 'object' || Array.isArray(item)) { errors.push(`question ${index} invalid`); return; }
    Object.keys(item).forEach(key => { if (!['id', 'text'].includes(key)) errors.push(`question ${index} unknown field ${key}`); });
    if (!/^[A-Za-z0-9_-]{1,64}$/.test(item.id || '') || ids.has(item.id)) errors.push(`question ${index} id invalid or duplicated`);
    ids.add(item.id);
    if (typeof item.text !== 'string' || item.text.trim().length === 0 || item.text.length > 500) errors.push(`question ${index} text invalid`);
  });
}

function checkEvidence(value, known, label, errors) {
  if (!Array.isArray(value) || value.length === 0) { errors.push(`${label} evidence missing`); return; }
  value.forEach(id => { if (typeof id !== 'string' || !known.has(id)) errors.push(`${label} evidence unknown`); });
}
