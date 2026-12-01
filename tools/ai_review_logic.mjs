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
  Object.keys(value).forEach((key) => { if (!allowed.has(key)) errors.push(`unknown field ${key}`); });
  if (value.schema_version !== OUTPUT_SCHEMA_VERSION) errors.push('schema_version mismatch');
  if (!value.facts || Array.isArray(value.facts)) errors.push('facts is required');
  if (!Array.isArray(value.observations)) errors.push('observations is required');
  if (!Array.isArray(value.recommendations)) errors.push('recommendations is required');
  if (!Array.isArray(value.questions)) errors.push('questions is required');
  if (!['sufficient', 'limited', 'insufficient'].includes(value.data_quality)) errors.push('data_quality invalid');
  for (const [key, item] of Object.entries(value.facts || {})) {
    if (typeof item === 'number' && (!Number.isFinite(item) || Math.abs(item) > 1000000000)) errors.push(`fact ${key} out of range`);
    if ((key.endsWith('_date') || key === 'date') && (typeof item !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(item) || (context && (item < context.compareStart || item > context.reportEnd)))) {
      errors.push(`fact ${key} date out of range`);
    }
  }
  const known = new Set(evidence.map((item) => item.id));
  for (const [index, item] of (value.observations || []).entries()) {
    if (!item || typeof item.text !== 'string' || item.text.length === 0 || item.text.length > 500) errors.push(`observation ${index} text invalid`);
    checkEvidence(item?.evidence_ids, known, `observation ${index}`, errors);
  }
  for (const [index, item] of (value.recommendations || []).entries()) {
    if (!item || !/^[A-Za-z0-9_-]{1,64}$/.test(item.id || '')) errors.push(`recommendation ${index} id invalid`);
    if (!item || typeof item.text !== 'string' || item.text.length === 0 || item.text.length > 500) errors.push(`recommendation ${index} text invalid`);
    if (!['fact', 'recovery', 'logging', 'question'].includes(item?.scope)) errors.push(`recommendation ${index} scope invalid`);
    checkEvidence(item?.evidence_ids, known, `recommendation ${index}`, errors);
  }
  return { valid: errors.length === 0, errors };
}

function checkEvidence(value, known, label, errors) {
  if (!Array.isArray(value) || value.length === 0) { errors.push(`${label} evidence missing`); return; }
  value.forEach((id) => { if (typeof id !== 'string' || !known.has(id)) errors.push(`${label} evidence unknown`); });
}
