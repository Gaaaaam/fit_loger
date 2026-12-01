import { addDays } from './DateUtil';
import {
  AIContextPack, AIEvidence, AIRecommendation, AIReview, CONTEXT_PACK_VERSION,
  METRICS_VERSION, OUTPUT_SCHEMA_VERSION
} from '../model/AIModels';

export interface ReviewValidationResult {
  valid: boolean;
  errors: string[];
}

export function reviewWindow(today: string): { reportStart: string; reportEnd: string; compareStart: string; compareEnd: string } {
  return {
    reportStart: addDays(today, -6),
    reportEnd: today,
    compareStart: addDays(today, -34),
    compareEnd: addDays(today, -7)
  };
}

export function evidenceId(metricKey: string, dateStart: string, dateEnd: string, sequenceNo: number): string {
  return `${CONTEXT_PACK_VERSION}:${metricKey}:${dateStart}:${dateEnd}:${sequenceNo}`;
}

export function addEvidence(pack: AIContextPack, metricKey: string, dateStart: string, dateEnd: string,
  rawValue: string, summaryValue: string): string {
  const item: AIEvidence = new AIEvidence();
  item.metricKey = metricKey;
  item.dateStart = dateStart;
  item.dateEnd = dateEnd;
  item.sequenceNo = pack.evidence.length + 1;
  item.id = evidenceId(metricKey, dateStart, dateEnd, item.sequenceNo);
  item.rawValue = rawValue;
  item.summaryValue = summaryValue;
  item.formulaVersion = METRICS_VERSION;
  pack.evidence.push(item);
  return item.id;
}

export function invalidateBeforeSendPack(pack: AIContextPack): void {
  if (pack.status === 'draft' || pack.status === 'pending_send') {
    pack.status = 'invalidated';
  }
}

export function validateReview(value: unknown, pack: AIContextPack): ReviewValidationResult {
  const errors: string[] = [];
  if (!isObject(value)) {
    return { valid: false, errors: ['响应必须是 JSON 对象'] };
  }
  const input: Record<string, unknown> = value as Record<string, unknown>;
  const allowed: string[] = ['schema_version', 'facts', 'observations', 'recommendations', 'questions', 'data_quality'];
  Object.keys(input).forEach((key: string) => {
    if (allowed.indexOf(key) < 0) errors.push(`未知字段 ${key}`);
  });
  if (input.schema_version !== OUTPUT_SCHEMA_VERSION) errors.push('schema_version 不匹配');
  if (!isObject(input.facts)) errors.push('缺少 facts');
  if (!Array.isArray(input.observations)) errors.push('缺少 observations');
  if (!Array.isArray(input.recommendations)) errors.push('缺少 recommendations');
  if (!Array.isArray(input.questions)) errors.push('缺少 questions');
  if (input.data_quality !== 'sufficient' && input.data_quality !== 'limited' && input.data_quality !== 'insufficient') {
    errors.push('data_quality 无效');
  }
  validateFacts(input.facts, pack, errors);
  const evidenceIds: string[] = pack.evidence.map((item: AIEvidence) => item.id);
  if (Array.isArray(input.observations)) {
    (input.observations as unknown[]).forEach((item: unknown, index: number) => {
      if (!isObject(item)) { errors.push(`observation ${index} 无效`); return; }
      const row: Record<string, unknown> = item as Record<string, unknown>;
      if (typeof row.text !== 'string' || row.text.length === 0 || row.text.length > 500) errors.push(`observation ${index} 文本无效`);
      validateEvidence(row.evidence_ids, evidenceIds, `observation ${index}`, errors);
    });
  }
  if (Array.isArray(input.recommendations)) {
    (input.recommendations as unknown[]).forEach((item: unknown, index: number) => {
      if (!isObject(item)) { errors.push(`recommendation ${index} 无效`); return; }
      const row: Record<string, unknown> = item as Record<string, unknown>;
      if (typeof row.id !== 'string' || !/^[a-zA-Z0-9_-]{1,64}$/.test(row.id)) errors.push(`recommendation ${index} id 无效`);
      if (typeof row.text !== 'string' || row.text.length === 0 || row.text.length > 500) errors.push(`recommendation ${index} 文本无效`);
      if (row.scope !== 'fact' && row.scope !== 'recovery' && row.scope !== 'logging' && row.scope !== 'question') errors.push(`recommendation ${index} scope 无效`);
      validateEvidence(row.evidence_ids, evidenceIds, `recommendation ${index}`, errors);
    });
  }
  return { valid: errors.length === 0, errors };
}

export function reviewFromJson(value: Record<string, unknown>): AIReview {
  const review: AIReview = new AIReview();
  review.schemaVersion = String(value.schema_version);
  review.facts = value.facts as Record<string, string | number | boolean | null>;
  review.observations = value.observations as Array<Record<string, string | string[]>>;
  review.dataQuality = String(value.data_quality);
  const recommendations: unknown[] = value.recommendations as unknown[];
  review.recommendations = recommendations.map((item: unknown) => {
    const row: Record<string, unknown> = item as Record<string, unknown>;
    const result: AIRecommendation = new AIRecommendation();
    result.id = String(row.id);
    result.text = String(row.text);
    result.scope = String(row.scope);
    result.evidenceIds = row.evidence_ids as string[];
    return result;
  });
  return review;
}

function isObject(value: unknown): boolean {
  return value !== null && typeof value === 'object' && !Array.isArray(value);
}

function validateEvidence(value: unknown, known: string[], label: string, errors: string[]): void {
  if (!Array.isArray(value) || value.length === 0) { errors.push(`${label} 缺少证据引用`); return; }
  (value as unknown[]).forEach((id: unknown) => {
    if (typeof id !== 'string' || known.indexOf(id) < 0) errors.push(`${label} 引用了未知证据`);
  });
}

function validateFacts(value: unknown, pack: AIContextPack, errors: string[]): void {
  if (!isObject(value)) return;
  const facts: Record<string, unknown> = value as Record<string, unknown>;
  Object.keys(facts).forEach((key: string) => {
    const item: unknown = facts[key];
    if (typeof item === 'number' && (!Number.isFinite(item) || Math.abs(item) > 1000000000)) {
      errors.push(`fact ${key} 数值超范围`);
    }
    if (key.endsWith('_date') || key === 'date') {
      if (typeof item !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(item) || item < pack.compareStart || item > pack.reportEnd) {
        errors.push(`fact ${key} 日期不在 Context Pack 范围内`);
      }
    }
  });
}
