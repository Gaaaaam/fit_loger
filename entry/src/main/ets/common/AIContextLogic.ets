import { AIContextPack } from '../model/AIModels';
import { addEvidence } from './AIReviewLogic';
import {
  TrendSetRow, TrendWeightRow, KeyLiftPick, KeyLiftSeries, buildLiftSeries, isCompletedCardioSegment,
  isWorkSet, pickKeyLifts, setVolume
} from './TrendLogic';

export function addTrainingFacts(pack: AIContextPack, rows: TrendSetRow[]): void {
  const reportRows: TrendSetRow[] = rows.filter((row: TrendSetRow) => row.date >= pack.reportStart && row.date <= pack.reportEnd);
  const sessions: number = addTrainingWindow(pack, reportRows, 'report', pack.reportStart, pack.reportEnd);
  pack.dataQuality = sessions >= 2 ? 'sufficient' : sessions === 1 ? 'limited' : 'insufficient';
  if (sessions === 0) return;

  const picks: KeyLiftPick[] = pickKeyLifts(reportRows, 5);
  if (sessions >= 2) {
    const compareRows: TrendSetRow[] = rows.filter((row: TrendSetRow) => row.date >= pack.compareStart && row.date <= pack.compareEnd);
    addTrainingWindow(pack, compareRows, 'compare', pack.compareStart, pack.compareEnd);
  }
  for (let i = 0; i < picks.length; i++) {
    const series: KeyLiftSeries = buildLiftSeries(reportRows, picks[i]);
    const key: string = `lift_${i + 1}`;
    addFact(pack, `${key}_name`, series.name, pack.reportStart, pack.reportEnd);
    addFact(pack, `${key}_metric`, series.metric, pack.reportStart, pack.reportEnd);
    if (series.points.length === 0) {
      pack.facts[`${key}_latest`] = null;
      continue;
    }
    const last = series.points[series.points.length - 1];
    addFact(pack, `${key}_latest`, last.value, last.date, last.date);
    if (series.points.length >= 2) {
      const first = series.points[0];
      addFact(pack, `${key}_change`, last.value - first.value, first.date, last.date);
    }
  }
}

export function addBodyFacts(pack: AIContextPack, weights: TrendWeightRow[]): void {
  const report: TrendWeightRow[] = weights.filter((row: TrendWeightRow) => row.date >= pack.reportStart &&
    row.date <= pack.reportEnd && Number.isFinite(row.weightKg) && row.weightKg > 0);
  if (report.length === 0) return;
  const first: TrendWeightRow = report[0];
  const last: TrendWeightRow = report[report.length - 1];
  addFact(pack, 'body_latest_kg', last.weightKg, last.date, last.date);
  if (first.date !== last.date) {
    addFact(pack, 'body_change_kg', last.weightKg - first.weightKg, first.date, last.date);
  }
}

function addTrainingWindow(pack: AIContextPack, rows: TrendSetRow[], prefix: string, start: string, end: string): number {
  const dates: Set<string> = new Set<string>();
  let workSets: number = 0;
  let volumeKg: number | null = null;
  let cardioSeconds: number = 0;
  let cardioDistanceM: number | null = null;
  let cardioSteps: number | null = null;
  for (let i = 0; i < rows.length; i++) {
    const row: TrendSetRow = rows[i];
    if (isWorkSet(row)) {
      dates.add(row.date);
      workSets++;
      const volume: number | null = setVolume(row);
      if (volume !== null) volumeKg = (volumeKg ?? 0) + volume;
    } else if (isCompletedCardioSegment(row)) {
      dates.add(row.date);
      cardioSeconds += row.cardio.durationSec ?? 0;
      const distance: number | null = row.cardio.distanceM;
      const steps: number | null = row.cardio.steps;
      if (distance !== null) cardioDistanceM = (cardioDistanceM ?? 0) + distance;
      if (steps !== null) cardioSteps = (cardioSteps ?? 0) + steps;
    }
  }
  addFact(pack, `${prefix}_sessions`, dates.size, start, end);
  addFact(pack, `${prefix}_work_sets`, workSets, start, end);
  addFact(pack, `${prefix}_volume_kg`, volumeKg, start, end);
  addFact(pack, `${prefix}_cardio_seconds`, cardioSeconds, start, end);
  addFact(pack, `${prefix}_cardio_distance_m`, cardioDistanceM, start, end);
  addFact(pack, `${prefix}_cardio_steps`, cardioSteps, start, end);
  return dates.size;
}

function addFact(pack: AIContextPack, key: string, value: string | number | null, start: string, end: string): void {
  pack.facts[key] = value;
  if (value !== null) addEvidence(pack, key, start, end, JSON.stringify(value), JSON.stringify(value));
}
