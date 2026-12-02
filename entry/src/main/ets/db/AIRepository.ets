import { relationalStore } from '@kit.ArkData';
import { todayString } from '../common/DateUtil';
import { addBodyFacts, addTrainingFacts } from '../common/AIContextLogic';
import { addEvidence, reviewWindow, ReviewWindow } from '../common/AIReviewLogic';
import { TrendSetRow } from '../common/TrendLogic';
import { AIContextPack, AIDataPermissionKey, AIDataPermissions, AIMemory, AIProfile, WorkoutFeedback } from '../model/AIModels';
import { ProviderConfig, validateProviderUrl } from '../common/AIProviderService';
import { WorkoutDatabase } from './WorkoutDatabase';
import { WorkoutRepository } from './WorkoutRepository';

export class ContextPackDraft {
  id: number = 0;
  pack: AIContextPack = new AIContextPack();
}

export class AIRepository {
  private static writeTail: Promise<void> = Promise.resolve();

  private static transaction<T>(write: (transaction: relationalStore.Transaction) => Promise<T>): Promise<T> {
    const result: Promise<T> = AIRepository.writeTail.then(async () => {
      const transaction: relationalStore.Transaction = await WorkoutDatabase.getStore().createTransaction({
        transactionType: relationalStore.TransactionType.IMMEDIATE
      });
      try {
        const value: T = await write(transaction);
        await transaction.commit();
        return value;
      } catch (err) {
        await transaction.rollback();
        throw err as Error;
      }
    });
    AIRepository.writeTail = result.then(() => {}, () => {});
    return result;
  }

  static async saveFeedback(feedback: WorkoutFeedback): Promise<void> {
    await AIRepository.transaction(async (store: relationalStore.Transaction): Promise<void> => {
      const now: number = Date.now();
      await store.execute('INSERT INTO ai_workout_feedback (workout_date, difficulty_code, energy_code, pain_json, note, created_at, updated_at) ' +
        'VALUES (?, ?, ?, ?, ?, ?, ?) ON CONFLICT(workout_date) DO UPDATE SET difficulty_code = excluded.difficulty_code, ' +
        'energy_code = excluded.energy_code, pain_json = excluded.pain_json, note = excluded.note, updated_at = excluded.updated_at',
        [feedback.workoutDate, feedback.difficulty || null, feedback.energy || null, JSON.stringify(feedback.pain), feedback.note, now, now]);
      await AIRepository.invalidatePendingPacks(store);
    });
  }

  static async saveMemory(memory: AIMemory): Promise<number> {
    return await AIRepository.transaction(async (store: relationalStore.Transaction): Promise<number> => {
      const now: number = Date.now();
      if (memory.id.length > 0) {
        const previous: relationalStore.ResultSet = await store.querySql(
          "SELECT id FROM ai_memory_revision WHERE id = ? AND status = 'active'", [memory.id]);
        const active: boolean = previous.goToFirstRow();
        previous.close();
        if (!active) throw new Error('记忆已变更，请重新加载');
        await store.execute("UPDATE ai_memory_revision SET status = 'superseded', expired_at = ? WHERE id = ?",
          [now, memory.id]);
      }
      const id: number = await store.insert('ai_memory_revision', {
        'memory_type': memory.type,
        'value_json': JSON.stringify({ value: memory.value }),
        'source': 'user_input',
        'confirmed_at': now,
        'effective_at': now,
        'status': 'active'
      });
      await AIRepository.invalidatePendingPacks(store);
      return id;
    });
  }

  static async deleteMemory(id: number): Promise<void> {
    await AIRepository.transaction(async (store: relationalStore.Transaction): Promise<void> => {
      await store.execute('DELETE FROM ai_memory_revision WHERE id = ?', [id]);
      await AIRepository.invalidatePendingPacks(store);
    });
  }

  static async createContextPack(): Promise<ContextPackDraft> {
    return await AIRepository.transaction(async (store: relationalStore.Transaction): Promise<ContextPackDraft> => {
      if (!await AIRepository.hasConsent(store)) throw new Error('AI 数据使用尚未获同意');
      const window: ReviewWindow = reviewWindow(todayString());
      const draft: ContextPackDraft = new ContextPackDraft();
      const pack: AIContextPack = draft.pack;
      pack.reportStart = window.reportStart;
      pack.reportEnd = window.reportEnd;
      pack.compareStart = window.compareStart;
      pack.compareEnd = window.compareEnd;
      const permissions: AIDataPermissions = await AIRepository.loadPermissions(store);
      let profileId: number | null = null;
      if (permissions.profile) profileId = await AIRepository.addProfile(store, pack);
      if (permissions.trainingMetrics) {
        const rows: TrendSetRow[] = await WorkoutRepository.loadTrendSets(pack.compareStart, pack.reportEnd, store);
        if (!permissions.bodyMetrics) rows.forEach((row: TrendSetRow) => { row.bodyWeightKg = null; });
        addTrainingFacts(pack, rows);
      }
      if (permissions.bodyMetrics) addBodyFacts(pack, await WorkoutRepository.loadTrendWeights(pack.reportEnd, store));
      if (permissions.feedback) await AIRepository.addFeedback(store, pack);
      if (permissions.memories) await AIRepository.addMemories(store, pack);
      pack.status = 'pending_send';
      draft.id = await store.insert('ai_context_pack', {
        'report_start': pack.reportStart,
        'report_end': pack.reportEnd,
        'compare_start': pack.compareStart,
        'compare_end': pack.compareEnd,
        'profile_revision_id': profileId,
        'status': pack.status,
        'context_pack_version': pack.contextPackVersion,
        'metrics_version': pack.metricsVersion,
        'snapshot_json': JSON.stringify(pack),
        'created_at': Date.now()
      });
      for (let i = 0; i < pack.evidence.length; i++) {
        const evidence = pack.evidence[i];
        // 相同日期重复生成也会复用公开证据 ID。数据库行以快照 ID 区分。
        await store.insert('ai_evidence', {
          'id': `${draft.id}:${evidence.id}`, 'context_pack_id': draft.id, 'metric_key': evidence.metricKey,
          'date_start': evidence.dateStart, 'date_end': evidence.dateEnd, 'raw_json': evidence.rawValue,
          'summary_json': evidence.summaryValue, 'formula_version': evidence.formulaVersion, 'sequence_no': evidence.sequenceNo
        });
      }
      return draft;
    });
  }

  static async loadPermissions(store: relationalStore.RdbStore | relationalStore.Transaction = WorkoutDatabase.getStore()): Promise<AIDataPermissions> {
    const permissions: AIDataPermissions = new AIDataPermissions();
    const rs: relationalStore.ResultSet = await store.querySql('SELECT permission_key, enabled FROM ai_data_permission', []);
    try {
      for (let hasRow: boolean = rs.goToFirstRow(); hasRow; hasRow = rs.goToNextRow()) {
        const key: string = rs.getString(rs.getColumnIndex('permission_key'));
        const enabled: boolean = rs.getLong(rs.getColumnIndex('enabled')) === 1;
        if (key === 'profile') permissions.profile = enabled;
        if (key === 'trainingMetrics') permissions.trainingMetrics = enabled;
        if (key === 'bodyMetrics') permissions.bodyMetrics = enabled;
        if (key === 'feedback') permissions.feedback = enabled;
        if (key === 'memories') permissions.memories = enabled;
      }
    } finally {
      rs.close();
    }
    return permissions;
  }

  static async savePermission(key: AIDataPermissionKey, enabled: boolean): Promise<void> {
    await AIRepository.transaction(async (store: relationalStore.Transaction): Promise<void> => {
      await store.execute('INSERT OR REPLACE INTO ai_data_permission (permission_key, enabled, updated_at) VALUES (?, ?, ?)',
        [key, enabled ? 1 : 0, Date.now()]);
      await AIRepository.invalidatePendingPacks(store);
    });
  }

  private static async addProfile(store: relationalStore.Transaction, pack: AIContextPack): Promise<number | null> {
    const rs: relationalStore.ResultSet = await store.querySql('SELECT r.* FROM ai_profile p ' +
      'JOIN ai_profile_revision r ON p.current_revision_id = r.id WHERE p.id = 1', []);
    try {
      if (!rs.goToFirstRow()) return null;
      const profile: AIProfile = new AIProfile();
      profile.goalCode = rs.getString(rs.getColumnIndex('goal_code'));
      profile.goalText = optionalText(rs, 'goal_text');
      profile.trainingDaysCode = rs.getString(rs.getColumnIndex('training_days_code'));
      profile.sessionDurationCode = rs.getString(rs.getColumnIndex('session_duration_code'));
      profile.equipment = JSON.parse(rs.getString(rs.getColumnIndex('equipment_json'))) as string[];
      profile.equipmentText = optionalText(rs, 'equipment_text');
      pack.profile = profile;
      const value: string = JSON.stringify(profile);
      addEvidence(pack, 'profile', pack.reportStart, pack.reportEnd, value, value);
      return rs.getLong(rs.getColumnIndex('id'));
    } finally {
      rs.close();
    }
  }

  private static async addFeedback(store: relationalStore.Transaction, pack: AIContextPack): Promise<void> {
    const rs: relationalStore.ResultSet = await store.querySql('SELECT * FROM ai_workout_feedback ' +
      'WHERE workout_date BETWEEN ? AND ? ORDER BY workout_date', [pack.reportStart, pack.reportEnd]);
    try {
      for (let hasRow: boolean = rs.goToFirstRow(); hasRow; hasRow = rs.goToNextRow()) {
        const feedback: WorkoutFeedback = new WorkoutFeedback();
        feedback.workoutDate = rs.getString(rs.getColumnIndex('workout_date'));
        feedback.difficulty = optionalText(rs, 'difficulty_code');
        feedback.energy = optionalText(rs, 'energy_code');
        feedback.note = optionalText(rs, 'note');
        feedback.pain = JSON.parse(rs.getString(rs.getColumnIndex('pain_json'))) as Record<string, string>;
        pack.feedback.push(feedback);
        const value: string = JSON.stringify(feedback);
        addEvidence(pack, 'feedback', feedback.workoutDate, feedback.workoutDate, value, value);
      }
    } finally {
      rs.close();
    }
  }

  private static async addMemories(store: relationalStore.Transaction, pack: AIContextPack): Promise<void> {
    const now: number = Date.now();
    const rs: relationalStore.ResultSet = await store.querySql("SELECT * FROM ai_memory_revision WHERE status = 'active' " +
      "AND source = 'user_input' AND effective_at <= ? AND (expired_at IS NULL OR expired_at > ?) ORDER BY id", [now, now]);
    try {
      for (let hasRow: boolean = rs.goToFirstRow(); hasRow; hasRow = rs.goToNextRow()) {
        const memory: AIMemory = new AIMemory();
        memory.id = String(rs.getLong(rs.getColumnIndex('id')));
        memory.type = rs.getString(rs.getColumnIndex('memory_type'));
        const saved: Record<string, string> = JSON.parse(rs.getString(rs.getColumnIndex('value_json'))) as Record<string, string>;
        memory.value = saved.value;
        memory.confirmedAt = String(rs.getLong(rs.getColumnIndex('confirmed_at')));
        pack.memories.push(memory);
        const value: string = JSON.stringify([memory.type, memory.value]);
        addEvidence(pack, 'memory', pack.reportStart, pack.reportEnd, value, value);
      }
    } finally {
      rs.close();
    }
  }

  private static async invalidatePendingPacks(store: relationalStore.Transaction): Promise<void> {
    await store.execute("UPDATE ai_context_pack SET status = 'invalidated' WHERE status IN ('draft', 'pending_send')", []);
  }

  static async hasConsent(store: relationalStore.RdbStore | relationalStore.Transaction = WorkoutDatabase.getStore()): Promise<boolean> {
    const rs: relationalStore.ResultSet = await store.querySql('SELECT id FROM ai_consent WHERE id = 1 AND consent_version = ?',
      ['ai-consent/v1']);
    const found: boolean = rs.goToFirstRow();
    rs.close();
    return found;
  }

  static async saveConsent(consented: boolean): Promise<void> {
    await AIRepository.transaction(async (store: relationalStore.Transaction): Promise<void> => {
      if (consented) {
        await store.execute('INSERT OR REPLACE INTO ai_consent (id, consent_version, consented_at) VALUES (1, ?, ?)',
          ['ai-consent/v1', Date.now()]);
      } else {
        await store.execute('DELETE FROM ai_consent WHERE id = 1', []);
        await AIRepository.invalidatePendingPacks(store);
      }
    });
  }

  static async saveProviderConfig(config: ProviderConfig, credentialAlias: string, capabilityStatus: string): Promise<number> {
    if (!validateProviderUrl(config.baseUrl)) {
      throw new Error('provider base URL must use HTTPS');
    }
    const store: relationalStore.RdbStore = WorkoutDatabase.getStore();
    return await store.insert('ai_provider_config', {
      'provider': config.provider,
      'base_url': config.baseUrl,
      'model': config.model,
      'credential_alias': credentialAlias,
      'capability_status': capabilityStatus,
      'updated_at': Date.now()
    });
  }

  static async saveRequestFailure(contextPackId: number, config: ProviderConfig, category: string, message: string): Promise<number> {
    const store: relationalStore.RdbStore = WorkoutDatabase.getStore();
    return await store.insert('ai_request', {
      'context_pack_id': contextPackId,
      'status': 'failed',
      'error_category': category,
      'error_message': message.slice(0, 300),
      'model': config.model,
      'prompt_version': 'weekly-review-prompt/v1',
      'output_schema_version': 'weekly-review-output/v1',
      'metrics_version': 'metrics/v1',
      'finished_at': Date.now(),
      'manual_retry_count': 0
    });
  }

  static async deleteReview(reviewId: number): Promise<void> {
    await AIRepository.transaction(async (store: relationalStore.Transaction): Promise<void> => {
      const rs: relationalStore.ResultSet = await store.querySql('SELECT context_pack_id, request_id FROM ai_review WHERE id = ?', [reviewId]);
      let packId: number;
      let requestId: number;
      try {
        if (!rs.goToFirstRow()) return;
        packId = rs.getLong(rs.getColumnIndex('context_pack_id'));
        requestId = rs.getLong(rs.getColumnIndex('request_id'));
      } finally {
        rs.close();
      }
      await store.execute('DELETE FROM ai_recommendation WHERE review_id = ?', [reviewId]);
      await store.execute('DELETE FROM ai_review_question WHERE review_id = ?', [reviewId]);
      await store.execute('DELETE FROM ai_review WHERE id = ?', [reviewId]);
      await store.execute('DELETE FROM ai_request WHERE id = ? AND NOT EXISTS (SELECT id FROM ai_review WHERE request_id = ?)',
        [requestId, requestId]);
      await store.execute('DELETE FROM ai_evidence WHERE context_pack_id = ? ' +
        'AND NOT EXISTS (SELECT id FROM ai_review WHERE context_pack_id = ?)', [packId, packId]);
    });
  }
}

function optionalText(rs: relationalStore.ResultSet, name: string): string {
  const index: number = rs.getColumnIndex(name);
  return rs.isColumnNull(index) ? '' : rs.getString(index);
}
