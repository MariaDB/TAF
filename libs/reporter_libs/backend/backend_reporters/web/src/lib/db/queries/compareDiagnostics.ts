/**
 * #############################################################################
 * # web::src::lib::db::queries::compareDiagnostics.ts
 * #
 * # Created: December 2026
 * # Last Modified: December 2026
 * #
 * # This file is part of the Test Automation Framework (TAF).
 * # Copyright (c) 2025-2026 MariaDB Foundation, Jonathan "jeb" Miller and Gerardo Fontes
 * #
 * # This program is free software; you can redistribute it and/or modify
 * # it under the terms of the GNU General Public License as published by
 * # the Free Software Foundation; version 2 or later of the License.
 * #
 * # Licensed under the GNU General Public License, version 2 or later (GPLv2+).
 * # See https://www.gnu.org/licenses/ for details.
 * #
 * # PURPOSE:
 * # Read-only RCA queries for a pair of test runs. Explains why TAF's
 * # check_for_baseline()/do_compare() did not produce a comparison:
 * # workload identity mismatch, missing baseline, timestamp ordering,
 * # result-pairing gaps, and already-stored comparisons.
 * #############################################################################
 */

import { query } from '../pool';
import type { ComparisonStatus, DbConfigParam } from '../../domain/types';
import {
  buildIdentityRows,
  diffTagObjects,
  hashesMatch,
  normalizeHash,
  pickVerdict,
  sortFindings,
  summarizeResultOverlap,
} from '../../domain/compareDiagnostics';
import type {
  BaselineOption,
  BaselineSelection,
  CompareDiagnosticsResult,
  CompareRunIdentity,
  DiagnosticFinding,
  ResultSideStats,
  StoredComparisonInfo,
  UnmatchedResultSample,
} from '../../domain/compareDiagnostics';

function toNumber(value: unknown): number {
  const n = Number(value);
  return Number.isFinite(n) ? n : 0;
}

function toNumberOrNull(value: unknown): number | null {
  if (value === null || value === undefined) return null;
  const n = Number(value);
  return Number.isFinite(n) ? n : null;
}

function toStringOrNull(value: unknown): string | null {
  if (value === null || value === undefined) return null;
  const s = String(value);
  return s.length > 0 ? s : null;
}

function parseAutogenTags(raw: string | null): {
  tags: Record<string, unknown> | null;
  valid: boolean;
} {
  if (!raw) return { tags: null, valid: false };
  try {
    const parsed = JSON.parse(raw);
    if (parsed && typeof parsed === 'object' && !Array.isArray(parsed)) {
      return { tags: parsed as Record<string, unknown>, valid: true };
    }
    return { tags: null, valid: false };
  } catch {
    return { tags: null, valid: false };
  }
}

function mapRun(row: any): CompareRunIdentity {
  const rawTags: string | null = row.autogen_tags ?? null;
  const parsed = parseAutogenTags(rawTags);

  return {
    id: String(row.id),
    testName: row.test_name,
    suiteName: row.suite_name,
    suiteVersion: row.suite_version ?? null,
    testTimestamp: String(row.test_timestamp),
    workloadHash: toStringOrNull(row.workload_hash),
    autogenTagsRaw: rawTags,
    autogenTags: parsed.tags,
    autogenTagsValid: parsed.valid,
    isBaseline: Boolean(row.is_baseline),
    hostName: row.host_name,
    cpuModel: row.cpu_model,
    systemId: String(row.system_id),
    configId: row.config_id !== null && row.config_id !== undefined ? String(row.config_id) : null,
    dbMaker: row.db_maker,
    dbEngine: row.db_engine,
    dbVersion: row.db_version,
    threadList: row.thread_list ?? null,
    pmFile: row.test_suite_pm_file ?? null,
    tafHarnessVersion: row.taf_harness_version ?? null,
    clientVersion: row.client_version ?? null,
    testDuration: toNumberOrNull(row.test_duration),
    warmupThreads: toNumberOrNull(row.warmup_threads),
    warmupDuration: toNumberOrNull(row.warmup_duration),
    numberOfRows: toNumberOrNull(row.number_of_rows),
    numberOfTables: toNumberOrNull(row.number_of_tables),
    rangeSize: toNumberOrNull(row.range_size),
    connector: row.connector ?? null,
    testSuiteRevision: toNumberOrNull(row.test_suite_revision),
    pctWarning: toNumber(row.pct_warning ?? 3),
    pctFail: toNumber(row.pct_fail ?? 5),
    pctGain: toNumber(row.pct_gain ?? 5),
    pctDurationDrift: toNumber(row.pct_duration_drift ?? 10),
  };
}

async function getResultSideStats(runId: string): Promise<ResultSideStats> {
  const [agg] = await query<any[]>(
    `SELECT
       COUNT(*) AS row_count,
       COALESCE(SUM(metric_type IS NULL OR metric_type = 'primary'), 0) AS primary_row_count
     FROM results
     WHERE test_run_id = ?;`,
    [runId]
  );

  const setRows = await query<any[]>(
    `SELECT 'thread' AS kind, CAST(threads AS CHAR) AS value
       FROM results WHERE test_run_id = ? GROUP BY threads
     UNION ALL
     SELECT 'iteration' AS kind, CAST(iteration AS CHAR) AS value
       FROM results WHERE test_run_id = ? GROUP BY iteration
     UNION ALL
     SELECT 'metric' AS kind, metric_name AS value
       FROM results WHERE test_run_id = ? GROUP BY metric_name;`,
    [runId, runId, runId]
  );

  const threads: number[] = [];
  const iterations: number[] = [];
  const metricNames: string[] = [];

  for (const row of setRows) {
    if (row.kind === 'thread') threads.push(Number(row.value));
    else if (row.kind === 'iteration') iterations.push(Number(row.value));
    else if (row.kind === 'metric') metricNames.push(String(row.value));
  }

  return {
    runId,
    rowCount: toNumber(agg?.row_count),
    primaryRowCount: toNumber(agg?.primary_row_count),
    threads: threads.sort((a, b) => a - b),
    iterations: iterations.sort((a, b) => a - b),
    metricNames: metricNames.sort(),
  };
}

async function getResultOverlap(
  baselineId: string,
  candidateId: string,
  baselineStats: ResultSideStats,
  candidateStats: ResultSideStats
) {
  const [matched] = await query<any[]>(
    `SELECT
       COUNT(*) AS matched_rows,
       COALESCE(SUM(b.metric_type IS NULL OR b.metric_type = 'primary'), 0) AS matched_primary_rows
     FROM results b
     JOIN results c
       ON c.test_run_id = ?
      AND c.threads = b.threads
      AND c.iteration = b.iteration
      AND c.metric_name = b.metric_name
      AND (c.metric_type <=> b.metric_type)
      AND (c.metric_dimension <=> b.metric_dimension)
      AND (c.metric_unit <=> b.metric_unit)
     WHERE b.test_run_id = ?;`,
    [candidateId, baselineId]
  );

  const sampleRows = await query<any[]>(
    `(SELECT 'baseline' AS side, b.threads, b.iteration, b.metric_name, b.metric_type, b.metric_dimension, b.metric_unit
       FROM results b
      WHERE b.test_run_id = ?
        AND NOT EXISTS (
          SELECT 1 FROM results c
           WHERE c.test_run_id = ?
             AND c.threads = b.threads
             AND c.iteration = b.iteration
             AND c.metric_name = b.metric_name
             AND (c.metric_type <=> b.metric_type)
             AND (c.metric_dimension <=> b.metric_dimension)
             AND (c.metric_unit <=> b.metric_unit)
        )
      LIMIT 5)
     UNION ALL
     (SELECT 'candidate' AS side, c.threads, c.iteration, c.metric_name, c.metric_type, c.metric_dimension, c.metric_unit
        FROM results c
       WHERE c.test_run_id = ?
         AND NOT EXISTS (
           SELECT 1 FROM results b
            WHERE b.test_run_id = ?
              AND b.threads = c.threads
              AND b.iteration = c.iteration
              AND b.metric_name = c.metric_name
              AND (b.metric_type <=> c.metric_type)
              AND (b.metric_dimension <=> c.metric_dimension)
              AND (b.metric_unit <=> c.metric_unit)
         )
       LIMIT 5);`,
    [baselineId, candidateId, candidateId, baselineId]
  );

  const unmatchedSamples: UnmatchedResultSample[] = sampleRows.map((r) => ({
    side: r.side === 'candidate' ? 'candidate' : 'baseline',
    threads: toNumber(r.threads),
    iteration: toNumber(r.iteration),
    metricName: r.metric_name,
    metricType: r.metric_type ?? null,
    metricDimension: r.metric_dimension ?? null,
    metricUnit: r.metric_unit ?? null,
  }));

  return summarizeResultOverlap(
    baselineStats,
    candidateStats,
    toNumber(matched?.matched_rows),
    toNumber(matched?.matched_primary_rows),
    unmatchedSamples
  );
}

function relationToCandidate(timestamp: string, candidateTimestamp: string): BaselineOption['relation'] {
  if (timestamp < candidateTimestamp) return 'earlier';
  if (timestamp > candidateTimestamp) return 'newer';
  return 'same-time';
}

async function getBaselineSelection(candidate: CompareRunIdentity): Promise<BaselineSelection> {
  const candidateHash = normalizeHash(candidate.workloadHash);

  const sameHashRows = candidateHash
    ? await query<any[]>(
        `SELECT id, test_name, test_timestamp, workload_hash
           FROM test_run
          WHERE is_baseline = TRUE
            AND workload_hash = ?
          ORDER BY test_timestamp DESC
          LIMIT 50;`,
        [candidateHash]
      )
    : [];

  const nearestRows = await query<any[]>(
    `SELECT id, test_name, test_timestamp, workload_hash
       FROM test_run
      WHERE is_baseline = TRUE
        AND test_timestamp < ?
      ORDER BY test_timestamp DESC
      LIMIT 5;`,
    [candidate.testTimestamp]
  );

  const sameHashBaselines: BaselineOption[] = sameHashRows.map((r) => ({
    id: String(r.id),
    testName: r.test_name,
    testTimestamp: String(r.test_timestamp),
    workloadHash: r.workload_hash ?? null,
    relation: relationToCandidate(String(r.test_timestamp), candidate.testTimestamp),
    hashMatches: true,
  }));

  const nearestBaselines: BaselineOption[] = nearestRows.map((r) => ({
    id: String(r.id),
    testName: r.test_name,
    testTimestamp: String(r.test_timestamp),
    workloadHash: r.workload_hash ?? null,
    relation: relationToCandidate(String(r.test_timestamp), candidate.testTimestamp),
    hashMatches: hashesMatch(r.workload_hash, candidate.workloadHash),
  }));

  return {
    candidateHash,
    tafSelectedBaselineId: sameHashBaselines.find((b) => b.relation === 'earlier')?.id ?? null,
    sameHashBaselines,
    nearestBaselines,
    candidateIsBaseline: candidate.isBaseline,
  };
}

async function getStoredComparison(
  baselineId: string,
  candidateId: string
): Promise<StoredComparisonInfo | null> {
  const rows = await query<any[]>(
    `SELECT id, baseline_run_id, candidate_run_id, status, thread_of_max_change,
            max_change_pct, max_change_value, created_at
       FROM test_run_comparison
      WHERE (baseline_run_id = ? AND candidate_run_id = ?)
         OR (baseline_run_id = ? AND candidate_run_id = ?)
      ORDER BY id DESC
      LIMIT 1;`,
    [baselineId, candidateId, candidateId, baselineId]
  );

  if (rows.length === 0) return null;
  const r = rows[0];

  return {
    id: String(r.id),
    status: r.status as ComparisonStatus,
    baselineRunId: String(r.baseline_run_id),
    candidateRunId: String(r.candidate_run_id),
    threadOfMaxChange: toNumber(r.thread_of_max_change),
    maxChangePct: toNumber(r.max_change_pct),
    maxChangeValue: toNumber(r.max_change_value),
    createdAt: String(r.created_at),
    direction: String(r.baseline_run_id) === baselineId ? 'as-entered' : 'reversed',
  };
}

async function getConfigParameters(configIds: Array<string | null>): Promise<Map<string, DbConfigParam[]>> {
  const ids = Array.from(new Set(configIds.filter((id): id is string => Boolean(id))));
  const out = new Map<string, DbConfigParam[]>();
  if (ids.length === 0) return out;

  const placeholders = ids.map(() => '?').join(', ');
  const rows = await query<any[]>(
    `SELECT config_id, parameter_name, parameter_value
       FROM db_config_param
      WHERE config_id IN (${placeholders})
      ORDER BY config_id ASC, parameter_name ASC;`,
    ids
  );

  for (const id of ids) out.set(id, []);
  for (const r of rows) {
    const key = String(r.config_id);
    const list = out.get(key) ?? [];
    list.push({ parameterName: r.parameter_name, parameterValue: r.parameter_value });
    out.set(key, list);
  }
  return out;
}

function paramsEqual(a: DbConfigParam[], b: DbConfigParam[]): boolean {
  if (a.length !== b.length) return false;
  const bMap = new Map(b.map((p) => [p.parameterName, p.parameterValue]));
  return a.every((p) => bMap.get(p.parameterName) === p.parameterValue);
}

function emptySelection(candidateHash: string | null = null): BaselineSelection {
  return {
    candidateHash,
    tafSelectedBaselineId: null,
    sameHashBaselines: [],
    nearestBaselines: [],
    candidateIsBaseline: false,
  };
}

/**
 * Main entry point for the Compare Diagnostics panel.
 */
export async function getComparisonDiagnostics(
  baselineId: string,
  candidateId: string
): Promise<CompareDiagnosticsResult> {
  const findings: DiagnosticFinding[] = [];

  const runRows = await query<any[]>(
    `SELECT r.*, s.host_name, s.cpu_model
       FROM test_run r
       JOIN system_under_test s ON s.id = r.system_id
      WHERE r.id IN (?, ?);`,
    [baselineId, candidateId]
  );

  const baselineRow = runRows.find((r) => String(r.id) === baselineId);
  const candidateRow = runRows.find((r) => String(r.id) === candidateId);

  const baseline = baselineRow ? mapRun(baselineRow) : null;
  const candidate = candidateRow ? mapRun(candidateRow) : null;

  if (baselineId === candidateId) {
    findings.push({
      code: 'SAME_RUN',
      severity: 'blocking',
      title: 'Both fields contain the same run ID',
      detail: 'A comparison needs two different test_run IDs.',
      runId: baselineId,
    });
    return {
      baselineId,
      candidateId,
      baseline,
      candidate,
      verdict: pickVerdict(findings, null),
      findings: sortFindings(findings),
      tagDiff: [],
      identityRows: [],
      baselineSelection: emptySelection(normalizeHash(candidate?.workloadHash)),
      overlap: null,
      storedComparison: null,
    };
  }

  if (!baseline || !candidate) {
    findings.push({
      code: 'RUN_NOT_FOUND',
      severity: 'blocking',
      title: 'One or both test runs were not found',
      detail: `Could not find ${!baseline ? `baseline #${baselineId}` : ''}${
        !baseline && !candidate ? ' and ' : ''
      }${!candidate ? `candidate #${candidateId}` : ''} in taf_backend.`,
    });
    return {
      baselineId,
      candidateId,
      baseline,
      candidate,
      verdict: pickVerdict(findings, null),
      findings: sortFindings(findings),
      tagDiff: [],
      identityRows: [],
      baselineSelection: emptySelection(normalizeHash(candidate?.workloadHash)),
      overlap: null,
      storedComparison: null,
    };
  }

  const tagDiff = diffTagObjects(baseline.autogenTags, candidate.autogenTags);
  const changedTags = tagDiff.filter((r) => r.status !== 'equal');

  for (const run of [baseline, candidate]) {
    if (!normalizeHash(run.workloadHash)) {
      findings.push({
        code: 'MISSING_WORKLOAD_HASH',
        severity: 'blocking',
        title: `Run #${run.id} has no workload hash`,
        detail:
          'workload_hash is NULL or empty, so check_for_baseline() cannot match it against any baseline (SQL NULL never equals). This usually means an incomplete or legacy ingest.',
        runId: run.id,
      });
    }

    if (!run.autogenTagsRaw) {
      findings.push({
        code: 'MISSING_AUTOGEN_TAGS',
        severity: 'warning',
        title: `Run #${run.id} has no autogen_tags`,
        detail:
          'Workload identity tags were not recorded. The hash diff can only use test_run columns for this run.',
        runId: run.id,
      });
    } else if (!run.autogenTagsValid) {
      findings.push({
        code: 'INVALID_AUTOGEN_TAGS',
        severity: 'warning',
        title: `Run #${run.id} has invalid autogen_tags JSON`,
        detail: 'The stored autogen_tags value is not a JSON object; raw value is shown in the diagnostics panel.',
        runId: run.id,
      });
    }
  }

  const hashesEqual = hashesMatch(baseline.workloadHash, candidate.workloadHash);
  const bothHashesPresent = Boolean(normalizeHash(baseline.workloadHash) && normalizeHash(candidate.workloadHash));

  if (bothHashesPresent && !hashesEqual) {
    findings.push({
      code: 'WORKLOAD_HASH_MISMATCH',
      severity: 'blocking',
      title: 'Workload hashes differ',
      detail:
        changedTags.length > 0
          ? `Differing autogen_tags: ${changedTags.map((r) => r.key).slice(0, 8).join(', ')}${
              changedTags.length > 8 ? `, … (+${changedTags.length - 8})` : ''
            }.`
          : 'autogen_tags are identical, so the difference comes from a hash input not present in the tags (for example test_suite_pm_file) or from a different hash algorithm/version.',
      runId: candidate.id,
    });
  }

  if (hashesEqual && changedTags.length > 0) {
    findings.push({
      code: 'TAG_DIFF_HASH_MATCH',
      severity: 'warning',
      title: 'Workload hashes match but autogen_tags differ',
      detail: `Differing tags: ${changedTags.map((r) => r.key).slice(0, 8).join(', ')}. The tags may be stale or updated independently; the compare itself is not blocked by the hash guard.`,
    });
  }

  if ((baseline.pmFile ?? null) !== (candidate.pmFile ?? null)) {
    findings.push({
      code: 'PM_FILE_DIFF',
      severity: hashesEqual ? 'warning' : 'blocking',
      title: 'Test suite PM file differs',
      detail: `#${baseline.id}: ${baseline.pmFile ?? 'none'} vs #${candidate.id}: ${candidate.pmFile ?? 'none'}. This is part of workload_hash but is not stored in autogen_tags.`,
    });
  }

  if (candidate.testTimestamp <= baseline.testTimestamp) {
    findings.push({
      code: 'CANDIDATE_NOT_NEWER_THAN_BASELINE',
      severity: 'blocking',
      title: 'Candidate is not newer than the baseline',
      detail: `Baseline #${baseline.id} timestamp ${baseline.testTimestamp} is not earlier than candidate #${candidate.id} timestamp ${candidate.testTimestamp}. check_for_baseline() requires test_timestamp < candidate timestamp.`,
    });
  }

  const [baselineStats, candidateStats, storedComparison, baselineSelection] = await Promise.all([
    getResultSideStats(baseline.id),
    getResultSideStats(candidate.id),
    getStoredComparison(baseline.id, candidate.id),
    getBaselineSelection(candidate),
  ]);

  const overlap = await getResultOverlap(baseline.id, candidate.id, baselineStats, candidateStats);
  const identityRows = buildIdentityRows(
    tagDiff,
    baseline,
    candidate,
    baselineStats.iterations,
    candidateStats.iterations
  );

  if (baselineSelection.candidateHash) {
    if (!baselineSelection.tafSelectedBaselineId) {
      const newerMatches = baselineSelection.sameHashBaselines.filter(
        (b) => b.relation === 'newer' || b.relation === 'same-time'
      );
      findings.push({
        code: 'NO_BASELINE_FOR_CANDIDATE',
        severity: 'blocking',
        title: 'TAF found no baseline for this candidate',
        detail:
          newerMatches.length > 0
            ? `#${newerMatches.map((b) => b.id).join(', #')} share the workload hash but are not earlier than candidate #${candidate.id}, so check_for_baseline() cannot select them.`
            : `No baseline run has the same workload_hash (${baselineSelection.candidateHash.slice(0, 12)}…) and an earlier timestamp than candidate #${candidate.id}.`,
      });
    } else if (baselineSelection.tafSelectedBaselineId !== baseline.id) {
      findings.push({
        code: 'PAIR_IS_NOT_TAF_BASELINE',
        severity: 'warning',
        title: 'This pair is not the baseline TAF would auto-select',
        detail: `TAF would compare candidate #${candidate.id} against the newest earlier matching baseline, #${baselineSelection.tafSelectedBaselineId}, not #${baseline.id}. This pair may never have been compared automatically.`,
      });
    }
  }

  if (!baseline.isBaseline) {
    findings.push({
      code: 'BASELINE_NOT_MARKED',
      severity: 'blocking',
      title: `Run #${baseline.id} is not marked as a baseline`,
      detail: 'check_for_baseline() only considers rows with is_baseline = TRUE.',
      runId: baseline.id,
    });
  }

  if (baselineSelection.candidateIsBaseline) {
    findings.push({
      code: 'CANDIDATE_IS_BASELINE',
      severity: 'info',
      title: `Candidate #${candidate.id} is itself a baseline`,
      detail: 'TAF can still compare it against an earlier baseline; this is only a hint that the roles may be inverted.',
    });
  }

  for (const stats of [baselineStats, candidateStats]) {
    if (stats.rowCount === 0) {
      findings.push({
        code: 'NO_RESULTS',
        severity: 'blocking',
        title: `Run #${stats.runId} has no result rows`,
        detail: 'do_compare() joins the results table, so a run without results cannot produce any comparison row.',
        runId: stats.runId,
      });
    }
  }

  if (baselineStats.rowCount > 0 && candidateStats.rowCount > 0 && overlap.matchedRows === 0) {
    findings.push({
      code: 'NO_RESULT_OVERLAP',
      severity: 'blocking',
      title: 'No result rows pair between the two runs',
      detail:
        'do_compare() matches on threads + iteration + metric_name + null-safe metric_type/dimension/unit. Nothing matched, so its temporary compare table is empty.',
    });
  } else if (overlap.matchedRows > 0 && overlap.matchedPrimaryRows === 0) {
    findings.push({
      code: 'NO_PRIMARY_METRIC_OVERLAP',
      severity: 'warning',
      title: 'Matched rows exist but none are primary metrics',
      detail: 'Only metric_type IS NULL or "primary" rows are scored; the overlap consists of additional metrics.',
    });
  }

  if (baselineStats.threads.length > 0 && candidateStats.threads.length > 0) {
    if (overlap.commonThreads.length === 0) {
      findings.push({
        code: 'THREAD_SET_MISMATCH',
        severity: 'warning',
        title: 'The runs have no thread count in common',
        detail: `Baseline: ${baselineStats.threads.join(', ')}; candidate: ${candidateStats.threads.join(', ')}.`,
      });
    } else if (
      baselineStats.threads.length !== candidateStats.threads.length ||
      overlap.commonThreads.length !== baselineStats.threads.length
    ) {
      findings.push({
        code: 'THREAD_SET_PARTIAL',
        severity: 'info',
        title: 'Thread sets only partially overlap',
        detail: `Common: ${overlap.commonThreads.join(', ')}. Baseline: ${baselineStats.threads.join(', ')}; candidate: ${candidateStats.threads.join(', ')}.`,
      });
    }
  }

  if (baselineStats.iterations.length > 0 && candidateStats.iterations.length > 0) {
    if (overlap.commonIterations.length === 0) {
      findings.push({
        code: 'ITERATION_SET_MISMATCH',
        severity: 'warning',
        title: 'The runs have no iteration number in common',
        detail: `Baseline: ${baselineStats.iterations.join(', ')}; candidate: ${candidateStats.iterations.join(', ')}. Iteration numbers are part of the pairing key.`,
      });
    } else if (
      baselineStats.iterations.length !== candidateStats.iterations.length ||
      overlap.commonIterations.length !== baselineStats.iterations.length
    ) {
      findings.push({
        code: 'ITERATION_SET_PARTIAL',
        severity: 'warning',
        title: 'Iteration sets differ',
        detail: `Common: ${overlap.commonIterations.join(', ')}. Baseline: ${baselineStats.iterations.join(', ')}; candidate: ${candidateStats.iterations.join(', ')}. Unpaired iterations are dropped by do_compare().`,
      });
    }
  }

  if (baselineStats.metricNames.length > 0 && candidateStats.metricNames.length > 0 && overlap.commonMetricNames.length === 0) {
    findings.push({
      code: 'METRIC_NAME_MISMATCH',
      severity: 'warning',
      title: 'The runs share no metric name',
      detail: `Baseline: ${baselineStats.metricNames.slice(0, 8).join(', ')}; candidate: ${candidateStats.metricNames.slice(0, 8).join(', ')}.`,
    });
  }

  for (const row of identityRows.filter((r) => r.source === 'results')) {
    findings.push({
      code: 'AUTOGEN_ITERATION_COUNT_MISMATCH',
      severity: 'warning',
      title: 'autogen_tags iteration_count disagrees with results',
      detail: row.note ?? `${row.label}: ${row.baseline} vs ${row.candidate}.`,
    });
  }

  const configParams = await getConfigParameters([baseline.configId, candidate.configId]);

  if (baseline.systemId !== candidate.systemId && baseline.hostName === candidate.hostName && baseline.cpuModel === candidate.cpuModel) {
    findings.push({
      code: 'SYSTEM_ID_DIFF_SAME_HARDWARE',
      severity: 'warning',
      title: 'Same host/CPU but different system_id',
      detail: `workload_hash uses the system row ID (${baseline.systemId} vs ${candidate.systemId}), so identical hardware can still produce different hashes.`,
    });
  }

  if (baseline.configId && candidate.configId && baseline.configId !== candidate.configId) {
    const bParams = configParams.get(baseline.configId) ?? [];
    const cParams = configParams.get(candidate.configId) ?? [];
    if (paramsEqual(bParams, cParams)) {
      findings.push({
        code: 'CONFIG_ID_DIFF_SAME_PARAMS',
        severity: 'warning',
        title: 'Same DB configuration content but different config_id',
        detail: `workload_hash uses config_id (${baseline.configId} vs ${candidate.configId}); the resolved parameters are identical.`,
      });
    }
  }

  const thresholdsDiffer =
    baseline.pctWarning !== candidate.pctWarning ||
    baseline.pctFail !== candidate.pctFail ||
    baseline.pctGain !== candidate.pctGain ||
    baseline.pctDurationDrift !== candidate.pctDurationDrift;

  if (thresholdsDiffer) {
    findings.push({
      code: 'THRESHOLDS_DIFFER',
      severity: 'info',
      title: 'The runs carry different comparison thresholds',
      detail: `Baseline ${baseline.pctWarning}/${baseline.pctFail}/${baseline.pctGain}/${baseline.pctDurationDrift} vs candidate ${candidate.pctWarning}/${candidate.pctFail}/${candidate.pctGain}/${candidate.pctDurationDrift}. do_compare() always inherits them from the baseline.`,
    });
  }

  if (storedComparison) {
    findings.push({
      code: storedComparison.direction === 'as-entered' ? 'COMPARISON_ALREADY_STORED' : 'COMPARISON_EXISTS_REVERSED',
      severity: storedComparison.direction === 'as-entered' ? 'info' : 'warning',
      title:
        storedComparison.direction === 'as-entered'
          ? `A comparison is already stored (${storedComparison.status})`
          : 'A comparison exists with the roles reversed',
      detail:
        storedComparison.direction === 'as-entered'
          ? `test_run_comparison #${storedComparison.id} already records this pair. Re-running do_compare() for the same pair can hit uq_comparison_hash (duplicate).`
          : `test_run_comparison #${storedComparison.id} exists as #${storedComparison.baselineRunId} → #${storedComparison.candidateRunId}; your inputs are reversed.`,
    });

    if (storedComparison.direction === 'as-entered' && overlap.matchedRows === 0) {
      findings.push({
        code: 'STORED_COMPARISON_WITHOUT_OVERLAP',
        severity: 'warning',
        title: 'A comparison is stored even though no result rows overlap',
        detail:
          'do_compare() can insert a PAR/zero row when its temporary compare table is empty. Treat that stored status as meaningless.',
      });
    }
  } else if (!findings.some((f) => f.severity === 'blocking' || f.severity === 'warning')) {
    findings.push({
      code: 'INDETERMINATE_NO_STORED_COMPARISON',
      severity: 'info',
      title: 'No comparison is stored, but the data looks compatible',
      detail:
        'The DB evidence does not explain the missing comparison. It may have errored, never run, or been run with different parameters. Check the TAF run log (logs/run.log on the runner); it is not stored in taf_backend.',
    });
  }

  return {
    baselineId,
    candidateId,
    baseline,
    candidate,
    verdict: pickVerdict(findings, storedComparison),
    findings: sortFindings(findings),
    tagDiff,
    identityRows,
    baselineSelection,
    overlap,
    storedComparison,
  };
}
