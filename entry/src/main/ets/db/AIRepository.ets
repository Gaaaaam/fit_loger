import { relationalStore } from '@kit.ArkData';
import { addDays, todayString } from '../common/DateUtil';
import { AIContextPack, AIMemory, WorkoutFeedback } from '../model/AIModels';
import { WorkoutDatabase } from './WorkoutDatabase';

export class AIRepository {
  static async saveFeedback(feedback: WorkoutFeedback): Promise<void> {
    const store: relationalStore.RdbStore = WorkoutDatabase.getStore();
    const bucket: relationalStore.ValuesBucket = {
      'workout_date': feedback.workoutDate,
      'difficulty_code': feedback.difficulty.length > 0 ? feedback.difficulty : null,
      'energy_code': feedback.energy.length > 0 ? feedback.energy : null,
      'pain_json': JSON.stringify(feedback.pain),
      'note': feedback.note,
      'created_at': Date.now(),
      'updated_at': Date.now()
    };
    try {
      await store.insert('ai_workout_feedback', bucket);
    } catch (err) {
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('ai_workout_feedback');
      predicates.equalTo('workout_date', feedback.workoutDate);
      await store.update({
        'difficulty_code': bucket['difficulty_code'], 'energy_code': bucket['energy_code'],
        'pain_json': bucket['pain_json'], 'note': bucket['note'], 'updated_at': Date.now()
      }, predicates);
    }
  }

  static async saveMemory(memory: AIMemory): Promise<number> {
    const store: relationalStore.RdbStore = WorkoutDatabase.getStore();
    const now: number = Date.now();
    await store.executeSql("UPDATE ai_memory_revision SET status = 'superseded', expired_at = ? WHERE memory_type = ? AND status = 'active'", [now, memory.type]);
    const id: number = await store.insert('ai_memory_revision', {
      'memory_type': memory.type,
      'value_json': JSON.stringify({ value: memory.value }),
      'source': 'user_input',
      'confirmed_at': now,
      'effective_at': now,
      'status': 'active'
    });
    await AIRepository.invalidatePendingPacks();
    return id;
  }

  static async deleteMemory(id: number): Promise<void> {
    const store: relationalStore.RdbStore = WorkoutDatabase.getStore();
    const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('ai_memory_revision');
    predicates.equalTo('id', id);
    await store.delete(predicates);
    await AIRepository.invalidatePendingPacks();
  }

  static async createContextPack(facts: Record<string, string | number | boolean | null>): Promise<number> {
    const store: relationalStore.RdbStore = WorkoutDatabase.getStore();
    const end: string = todayString();
    const pack: AIContextPack = new AIContextPack();
    pack.reportStart = addDays(end, -6);
    pack.reportEnd = end;
    pack.compareStart = addDays(end, -34);
    pack.compareEnd = addDays(end, -7);
    pack.status = 'pending_send';
    pack.facts = facts;
    return await store.insert('ai_context_pack', {
      'report_start': pack.reportStart,
      'report_end': pack.reportEnd,
      'compare_start': pack.compareStart,
      'compare_end': pack.compareEnd,
      'status': pack.status,
      'context_pack_version': pack.contextPackVersion,
      'metrics_version': pack.metricsVersion,
      'snapshot_json': JSON.stringify(pack),
      'created_at': Date.now()
    });
  }

  static async invalidatePendingPacks(): Promise<void> {
    const store: relationalStore.RdbStore = WorkoutDatabase.getStore();
    await store.executeSql("UPDATE ai_context_pack SET status = 'invalidated' WHERE status IN ('draft', 'pending_send')", []);
  }

  static async hasConsent(): Promise<boolean> {
    const store: relationalStore.RdbStore = WorkoutDatabase.getStore();
    const rs: relationalStore.ResultSet = await store.querySql('SELECT id FROM ai_consent WHERE id = 1', []);
    const found: boolean = rs.goToFirstRow();
    rs.close();
    return found;
  }

  static async saveConsent(consented: boolean): Promise<void> {
    const store: relationalStore.RdbStore = WorkoutDatabase.getStore();
    if (!consented) {
      await store.executeSql('DELETE FROM ai_consent WHERE id = 1', []);
      return;
    }
    const bucket: relationalStore.ValuesBucket = {
      'id': 1,
      'consent_version': 'ai-consent/v1',
      'consented_at': Date.now()
    };
    try {
      await store.insert('ai_consent', bucket);
    } catch (err) {
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('ai_consent');
      predicates.equalTo('id', 1);
      await store.update(bucket, predicates);
    }
  }
}
