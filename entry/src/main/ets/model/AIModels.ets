export const CONTEXT_PACK_VERSION: string = 'context-pack/v1';
export const METRICS_VERSION: string = 'metrics/v1';
export const REVIEW_SCHEMA_VERSION: string = 'weekly-review/v1';
export const PROMPT_VERSION: string = 'weekly-review-prompt/v1';
export const OUTPUT_SCHEMA_VERSION: string = 'weekly-review-output/v1';

export type ContextPackStatus = 'draft' | 'pending_send' | 'invalidated' | 'sent';
export type ReviewRequestStatus = 'pending' | 'sending' | 'succeeded' | 'failed';
export type ReviewStatus = 'available' | 'deleted';
export type RecommendationStatus = 'accepted' | 'ignored' | 'modification_requested';
export type ReviewErrorCategory = 'network' | 'auth' | 'rate_limit' | 'context_limit' |
  'schema_validation' | 'storage' | 'unknown';

export class AIProfile {
  goalCode: string = 'other';
  goalText: string = '';
  trainingDaysCode: string = '3';
  sessionDurationCode: string = '46_60';
  equipment: string[] = [];
  equipmentText: string = '';
}

export class AIMemory {
  id: string = '';
  type: string = 'preference';
  value: string = '';
  source: string = 'user_input';
  status: string = 'active';
  confirmedAt: string = '';
}

export class WorkoutFeedback {
  workoutDate: string = '';
  difficulty: string = '';
  energy: string = '';
  pain: Record<string, string> = {};
  note: string = '';
}

export class AIDataPermissions {
  profile: boolean = true;
  trainingMetrics: boolean = true;
  bodyMetrics: boolean = true;
  feedback: boolean = true;
  memories: boolean = true;
}

export type AIDataPermissionKey = 'profile' | 'trainingMetrics' | 'bodyMetrics' | 'feedback' | 'memories';
export type AIDataQuality = 'sufficient' | 'limited' | 'insufficient';

export class AIEvidence {
  id: string = '';
  metricKey: string = '';
  dateStart: string = '';
  dateEnd: string = '';
  rawValue: string = '';
  summaryValue: string = '';
  formulaVersion: string = METRICS_VERSION;
  sequenceNo: number = 0;
}

export class AIContextPack {
  reportStart: string = '';
  reportEnd: string = '';
  compareStart: string = '';
  compareEnd: string = '';
  status: ContextPackStatus = 'draft';
  contextPackVersion: string = CONTEXT_PACK_VERSION;
  metricsVersion: string = METRICS_VERSION;
  profile: AIProfile | null = null;
  memories: AIMemory[] = [];
  feedback: WorkoutFeedback[] = [];
  facts: Record<string, string | number | boolean | null> = {};
  evidence: AIEvidence[] = [];
  dataQuality: AIDataQuality = 'insufficient';
}

export class AIRecommendation {
  id: string = '';
  text: string = '';
  evidenceIds: string[] = [];
  scope: string = 'recovery';
  status: RecommendationStatus = 'ignored';
  userNote: string = '';
}

export class AIReviewQuestion {
  id: string = '';
  text: string = '';
  answer: string = '';
}

export class AIReview {
  schemaVersion: string = REVIEW_SCHEMA_VERSION;
  facts: Record<string, string | number | boolean | null> = {};
  observations: Array<Record<string, string | string[]>> = [];
  recommendations: AIRecommendation[] = [];
  questions: AIReviewQuestion[] = [];
  dataQuality: string = 'insufficient';
}
