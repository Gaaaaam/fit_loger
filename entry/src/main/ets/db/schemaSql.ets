export const CURRENT_VERSION: number = 5;

export const SQL_CREATE_EXERCISES: string =
  'CREATE TABLE IF NOT EXISTS exercises (' +
    'id TEXT PRIMARY KEY,' +
    'name TEXT NOT NULL,' +
    'aliases TEXT,' +
    'part_key TEXT NOT NULL,' +
    'primary_muscles TEXT,' +
    'secondary_muscles TEXT,' +
    'movement_pattern TEXT,' +
    'equipment TEXT,' +
    'is_unilateral INTEGER NOT NULL DEFAULT 0,' +
    'is_bodyweight INTEGER NOT NULL DEFAULT 0,' +
    'weight_step REAL NOT NULL DEFAULT 2.5,' +
    'record_type TEXT NOT NULL DEFAULT \'reps\',' +
    'is_builtin INTEGER NOT NULL DEFAULT 1,' +
    'is_archived INTEGER NOT NULL DEFAULT 0,' +
    'created_at INTEGER' +
  ')';

export const SQL_IDX_EXERCISES_PART: string =
  'CREATE INDEX IF NOT EXISTS idx_exercises_part ON exercises(part_key, is_archived)';

export const SQL_CREATE_WORKOUT_DAYS: string =
  'CREATE TABLE IF NOT EXISTS workout_days (' +
    'id INTEGER PRIMARY KEY AUTOINCREMENT,' +
    'date TEXT NOT NULL UNIQUE,' +
    'note TEXT,' +
    'created_at INTEGER' +
  ')';

export const SQL_CREATE_DAY_EXERCISES: string =
  'CREATE TABLE IF NOT EXISTS day_exercises (' +
    'id INTEGER PRIMARY KEY AUTOINCREMENT,' +
    'day_id INTEGER NOT NULL,' +
    'exercise_id TEXT NOT NULL,' +
    'sort_order INTEGER NOT NULL,' +
    'note TEXT' +
  ')';

export const SQL_IDX_DAY_EXERCISES_DAY: string =
  'CREATE INDEX IF NOT EXISTS idx_day_exercises_day ON day_exercises(day_id, sort_order)';

export const SQL_IDX_DAY_EXERCISES_EX: string =
  'CREATE INDEX IF NOT EXISTS idx_day_exercises_ex ON day_exercises(exercise_id)';

export const SQL_CREATE_WORKOUT_SETS: string =
  'CREATE TABLE IF NOT EXISTS workout_sets (' +
    'id INTEGER PRIMARY KEY AUTOINCREMENT,' +
    'day_exercise_id INTEGER NOT NULL,' +
    'weight REAL,' +
    'reps INTEGER,' +
    'duration_sec INTEGER,' +
    'distance_m REAL,' +
    'speed_kmh REAL,' +
    'incline_pct REAL,' +
    'level REAL,' +
    'steps INTEGER,' +
    'floors REAL,' +
    'cadence_per_min REAL,' +
    'avg_power_w REAL,' +
    'avg_heart_rate_bpm REAL,' +
    'energy_kcal REAL,' +
    'is_warmup INTEGER NOT NULL DEFAULT 0,' +
    'technique TEXT,' +
    'rir INTEGER,' +
    'rir_legacy INTEGER NOT NULL DEFAULT 0,' +
    'status TEXT NOT NULL DEFAULT \'done\',' +
    'completed_at INTEGER,' +
    'note TEXT,' +
    'sort_order INTEGER NOT NULL' +
  ')';

export const SQL_IDX_WORKOUT_SETS_DE: string =
  'CREATE INDEX IF NOT EXISTS idx_workout_sets_de ON workout_sets(day_exercise_id, sort_order)';

export const SQL_CREATE_BODY_METRICS: string =
  'CREATE TABLE IF NOT EXISTS body_metrics (' +
    'date TEXT PRIMARY KEY,' +
    'weight_kg REAL,' +
    'note TEXT,' +
    'created_at INTEGER' +
  ')';

// v2: 趋势配置——关注动作、每周训练目标、各部位每周正式组目标。
// 这三张表只存用户偏好，不参与历史训练数据的事实记录，可安全地用
// CREATE TABLE IF NOT EXISTS 幂等创建，无需从旧表迁移数据。
export const SQL_CREATE_WATCHED_EXERCISES: string =
  'CREATE TABLE IF NOT EXISTS watched_exercises (' +
    'exercise_id TEXT PRIMARY KEY,' +
    'sort_order INTEGER NOT NULL,' +
    'created_at INTEGER' +
  ')';

export const SQL_CREATE_TREND_SETTINGS: string =
  'CREATE TABLE IF NOT EXISTS trend_settings (' +
    'id INTEGER PRIMARY KEY,' +
    'sessions_target INTEGER,' +
    'updated_at INTEGER' +
  ')';

export const SQL_CREATE_TREND_PART_GOALS: string =
  'CREATE TABLE IF NOT EXISTS trend_part_goals (' +
    'part_key TEXT PRIMARY KEY,' +
    'work_sets_target INTEGER,' +
    'updated_at INTEGER' +
  ')';

// v2 第一阶段：画像、反馈、Context Pack、provider 和周度复盘的持久化契约。
export const SQL_CREATE_V2_SCHEMA: string[] = [
  'CREATE TABLE IF NOT EXISTS ai_profile (id INTEGER PRIMARY KEY CHECK (id = 1), current_revision_id INTEGER, updated_at INTEGER)',
  'CREATE TABLE IF NOT EXISTS ai_profile_revision (id INTEGER PRIMARY KEY AUTOINCREMENT, goal_code TEXT NOT NULL, goal_text TEXT, training_days_code TEXT NOT NULL, session_duration_code TEXT NOT NULL, equipment_json TEXT NOT NULL, equipment_text TEXT, created_at INTEGER NOT NULL, effective_at INTEGER NOT NULL, expired_at INTEGER)',
  'CREATE TABLE IF NOT EXISTS ai_memory_revision (id INTEGER PRIMARY KEY AUTOINCREMENT, memory_type TEXT NOT NULL, value_json TEXT NOT NULL, source TEXT NOT NULL, confirmed_at INTEGER NOT NULL, effective_at INTEGER NOT NULL, expired_at INTEGER, status TEXT NOT NULL)',
  'CREATE TABLE IF NOT EXISTS ai_workout_feedback (workout_date TEXT PRIMARY KEY, difficulty_code TEXT, energy_code TEXT, pain_json TEXT NOT NULL, note TEXT, created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL)',
  'CREATE TABLE IF NOT EXISTS ai_provider_config (id INTEGER PRIMARY KEY AUTOINCREMENT, provider TEXT NOT NULL, base_url TEXT NOT NULL, model TEXT NOT NULL, credential_alias TEXT NOT NULL, capability_status TEXT NOT NULL, last_tested_at INTEGER, updated_at INTEGER NOT NULL)',
  'CREATE TABLE IF NOT EXISTS ai_consent (id INTEGER PRIMARY KEY CHECK (id = 1), consent_version TEXT NOT NULL, consented_at INTEGER NOT NULL)',
  'CREATE TABLE IF NOT EXISTS ai_data_permission (permission_key TEXT PRIMARY KEY, enabled INTEGER NOT NULL, updated_at INTEGER NOT NULL)',
  'CREATE TABLE IF NOT EXISTS ai_context_pack (id INTEGER PRIMARY KEY AUTOINCREMENT, report_start TEXT NOT NULL, report_end TEXT NOT NULL, compare_start TEXT NOT NULL, compare_end TEXT NOT NULL, profile_revision_id INTEGER, status TEXT NOT NULL, context_pack_version TEXT NOT NULL, metrics_version TEXT NOT NULL, snapshot_json TEXT NOT NULL, created_at INTEGER NOT NULL)',
  'CREATE TABLE IF NOT EXISTS ai_evidence (id TEXT PRIMARY KEY, context_pack_id INTEGER NOT NULL, metric_key TEXT NOT NULL, date_start TEXT NOT NULL, date_end TEXT NOT NULL, raw_json TEXT NOT NULL, summary_json TEXT NOT NULL, formula_version TEXT NOT NULL, sequence_no INTEGER NOT NULL)',
  'CREATE TABLE IF NOT EXISTS ai_request (id INTEGER PRIMARY KEY AUTOINCREMENT, context_pack_id INTEGER NOT NULL, provider_config_id INTEGER, status TEXT NOT NULL, error_category TEXT, error_message TEXT, model TEXT NOT NULL, prompt_version TEXT NOT NULL, output_schema_version TEXT NOT NULL, metrics_version TEXT NOT NULL, started_at INTEGER, finished_at INTEGER, manual_retry_count INTEGER NOT NULL DEFAULT 0)',
  'CREATE TABLE IF NOT EXISTS ai_review (id INTEGER PRIMARY KEY AUTOINCREMENT, context_pack_id INTEGER NOT NULL, request_id INTEGER NOT NULL, status TEXT NOT NULL, review_json TEXT NOT NULL, provider TEXT NOT NULL, model TEXT NOT NULL, prompt_version TEXT NOT NULL, output_schema_version TEXT NOT NULL, metrics_version TEXT NOT NULL, created_at INTEGER NOT NULL)',
  'CREATE TABLE IF NOT EXISTS ai_recommendation (id TEXT PRIMARY KEY, review_id INTEGER NOT NULL, text TEXT NOT NULL, evidence_ids_json TEXT NOT NULL, scope TEXT NOT NULL, status TEXT NOT NULL, user_note TEXT, created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL)',
  'CREATE TABLE IF NOT EXISTS ai_review_question (id TEXT PRIMARY KEY, review_id INTEGER NOT NULL, question_text TEXT NOT NULL, answer TEXT, created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL)',
  'CREATE INDEX IF NOT EXISTS idx_ai_context_pack_status ON ai_context_pack(status, created_at)',
  'CREATE INDEX IF NOT EXISTS idx_ai_evidence_context ON ai_evidence(context_pack_id, sequence_no)',
  'CREATE INDEX IF NOT EXISTS idx_ai_request_context ON ai_request(context_pack_id, started_at)',
  'CREATE INDEX IF NOT EXISTS idx_ai_review_context ON ai_review(context_pack_id, created_at)'
];
