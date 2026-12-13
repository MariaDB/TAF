/**
 * #############################################################################
 * # web::src::lib::domain::compareDiagnostics.ts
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
 * # Pure domain types and helpers for failed-compare root-cause analysis.
 * # Compares autogen_tags, explains workload-hash inputs, summarises result
 * # overlap, and produces the diagnostic verdict / Markdown export.
 * #############################################################################
 */

import type { ComparisonStatus, DbConfigParam } from './types';

export type DiagnosticSeverity = 'blocking' | 'warning' | 'info';

export interface DiagnosticFinding {
  code: string;
  severity: DiagnosticSeverity;
  title: string;
  detail: string;
  runId?: string;
}

export type TagDiffStatus = 'equal' | 'changed' | 'only-baseline' | 'only-candidate';

export interface TagDiffRow {
  key: string;
  baselineValue: unknown;
  candidateValue: unknown;
  baselineDisplay: string;
  candidateDisplay: string;
  status: TagDiffStatus;
  typeChanged: boolean;
}

export interface IdentityRow {
  key: string;
  label: string;
  source: 'autogen_tags' | 'test_run' | 'results';
  baseline: string;
  candidate: string;
  differs: boolean;
  note?: string;
}

export interface ResultSideStats {
  runId: string;
  rowCount: number;
  primaryRowCount: number;
  threads: number[];
  iterations: number[];
  metricNames: string[];
}

export interface UnmatchedResultSample {
  side: 'baseline' | 'candidate';
  threads: number;
  iteration: number;
  metricName: string;
  metricType: string | null;
  metricDimension: string | null;
  metricUnit: string | null;
}

export interface ResultOverlap {
  baseline: ResultSideStats;
  candidate: ResultSideStats;
  matchedRows: number;
  matchedPrimaryRows: number;
  commonThreads: number[];
  commonIterations: number[];
  commonMetricNames: string[];
  unmatchedSamples: UnmatchedResultSample[];
}

export interface BaselineOption {
  id: string;
  testName: string;
  testTimestamp: string;
  workloadHash: string | null;
  relation: 'earlier' | 'newer' | 'same-time';
  hashMatches: boolean;
}

export interface BaselineSelection {
  candidateHash: string | null;
  tafSelectedBaselineId: string | null;
  sameHashBaselines: BaselineOption[];
  nearestBaselines: BaselineOption[];
  candidateIsBaseline: boolean;
}

export interface StoredComparisonInfo {
  id: string;
  status: ComparisonStatus;
  baselineRunId: string;
  candidateRunId: string;
  threadOfMaxChange: number;
  maxChangePct: number;
  maxChangeValue: number;
  createdAt: string;
  direction: 'as-entered' | 'reversed';
}

export interface CompareRunIdentity {
  id: string;
  testName: string;
  suiteName: string;
  suiteVersion: string | null;
  testTimestamp: string;
  workloadHash: string | null;
  autogenTagsRaw: string | null;
  autogenTags: Record<string, unknown> | null;
  autogenTagsValid: boolean;
  isBaseline: boolean;
  hostName: string;
  cpuModel: string;
  systemId: string;
  configId: string | null;
  dbMaker: string;
  dbEngine: string;
  dbVersion: string;
  threadList: string | null;
  pmFile: string | null;
  tafHarnessVersion: string | null;
  clientVersion: string | null;
  testDuration: number | null;
  warmupThreads: number | null;
  warmupDuration: number | null;
  numberOfRows: number | null;
  numberOfTables: number | null;
  rangeSize: number | null;
  connector: string | null;
  testSuiteRevision: number | null;
  pctWarning: number;
  pctFail: number;
  pctGain: number;
  pctDurationDrift: number;
}

export interface CompareConfigSet {
  runId: string;
  configId: string | null;
  parameters: DbConfigParam[];
}

export interface CompareDiagnosticsResult {
  baselineId: string;
  candidateId: string;
  baseline: CompareRunIdentity | null;
  candidate: CompareRunIdentity | null;
  verdict: {
    severity: DiagnosticSeverity;
    summary: string;
  };
  findings: DiagnosticFinding[];
  tagDiff: TagDiffRow[];
  identityRows: IdentityRow[];
  baselineSelection: BaselineSelection;
  overlap: ResultOverlap | null;
  storedComparison: StoredComparisonInfo | null;
}

const SEVERITY_RANK: Record<DiagnosticSeverity, number> = {
  blocking: 0,
  warning: 1,
  info: 2,
};

/**
 * Sorts a set of findings by severity, preserving insertion order within a
 * severity so the query can control which finding is mentioned first.
 */
export function sortFindings(findings: DiagnosticFinding[]): DiagnosticFinding[] {
  return [...findings].sort((a, b) => SEVERITY_RANK[a.severity] - SEVERITY_RANK[b.severity]);
}

/**
 * Picks the one-line verdict shown at the top of the diagnostics panel.
 */
export function pickVerdict(
  findings: DiagnosticFinding[],
  storedComparison: StoredComparisonInfo | null
): { severity: DiagnosticSeverity; summary: string } {
  const sorted = sortFindings(findings);
  const blocking = sorted.find((f) => f.severity === 'blocking');
  if (blocking) {
    return { severity: 'blocking', summary: `Blocked: ${blocking.title}` };
  }

  const warning = sorted.find((f) => f.severity === 'warning');
  if (warning) {
    return { severity: 'warning', summary: `Compare can run, but: ${warning.title}` };
  }

  if (storedComparison) {
    return {
      severity: 'info',
      summary: `Compare already recorded with status ${storedComparison.status}`,
    };
  }

  return { severity: 'info', summary: 'No blocking issue found in stored data' };
}

function hasOwn(obj: Record<string, unknown>, key: string): boolean {
  return Object.prototype.hasOwnProperty.call(obj, key);
}

function stableStringify(value: unknown): string {
  if (value === null || typeof value !== 'object') {
    return JSON.stringify(value) ?? String(value);
  }
  if (Array.isArray(value)) {
    return `[${value.map((v) => stableStringify(v)).join(',')}]`;
  }
  const record = value as Record<string, unknown>;
  const keys = Object.keys(record).sort();
  return `{${keys.map((k) => `${JSON.stringify(k)}:${stableStringify(record[k])}`).join(',')}}`;
}

function jsonTypeOf(value: unknown): string {
  if (value === null) return 'null';
  if (Array.isArray(value)) return 'array';
  return typeof value;
}

/**
 * Human-readable representation of a tag value. The sentinel for an absent
 * key is deliberately distinct from JSON null so "missing" and "null" are not
 * conflated (the SQL procedure using JSON_EXTRACT does distinguish them).
 */
export function formatTagValue(value: unknown, present = true): string {
  if (!present) return '∅ (missing)';
  if (value === null) return 'null';
  if (typeof value === 'string') return value;
  if (typeof value === 'number' || typeof value === 'boolean') return String(value);
  return stableStringify(value);
}

/**
 * Deep, type-aware equality. Unlike the SQL procedure's JSON_UNQUOTE text
 * comparison, number 1 and string "1" are considered different.
 */
export function tagValuesEqual(a: unknown, b: unknown): boolean {
  return jsonTypeOf(a) === jsonTypeOf(b) && stableStringify(a) === stableStringify(b);
}

/**
 * Union-of-keys diff between two autogen_tags objects. A null object is
 * treated as "no tags recorded" and every key from the other side is shown as
 * only-baseline / only-candidate.
 */
export function diffTagObjects(
  baseline: Record<string, unknown> | null,
  candidate: Record<string, unknown> | null
): TagDiffRow[] {
  const base = baseline ?? {};
  const cand = candidate ?? {};
  const keys = Array.from(new Set([...Object.keys(base), ...Object.keys(cand)])).sort();

  return keys.map((key) => {
    const inBase = baseline !== null && hasOwn(base, key);
    const inCand = candidate !== null && hasOwn(cand, key);

    let status: TagDiffStatus;
    if (!inBase) status = 'only-candidate';
    else if (!inCand) status = 'only-baseline';
    else if (tagValuesEqual(base[key], cand[key])) status = 'equal';
    else status = 'changed';

    const typeChanged =
      inBase && inCand && jsonTypeOf(base[key]) !== jsonTypeOf(cand[key]);

    return {
      key,
      baselineValue: inBase ? base[key] : undefined,
      candidateValue: inCand ? cand[key] : undefined,
      baselineDisplay: formatTagValue(base[key], inBase),
      candidateDisplay: formatTagValue(cand[key], inCand),
      status,
      typeChanged,
    };
  });
}

export function normalizeHash(hash: string | null | undefined): string | null {
  if (hash === null || hash === undefined) return null;
  const trimmed = hash.trim().toLowerCase();
  return trimmed.length > 0 ? trimmed : null;
}

/**
 * TAF's SQL compares workload_hash with the column collation (case-insensitive
 * for the default collation). The UI mirrors that while treating empty as null.
 */
export function hashesMatch(a: string | null | undefined, b: string | null | undefined): boolean {
  const na = normalizeHash(a);
  const nb = normalizeHash(b);
  return na !== null && nb !== null && na === nb;
}

export function intersectNumbers(a: number[], b: number[]): number[] {
  const set = new Set(b);
  return a.filter((v) => set.has(v));
}

export function intersectStrings(a: string[], b: string[]): string[] {
  const set = new Set(b);
  return a.filter((v) => set.has(v));
}

/**
 * Adds hash inputs that are not represented in autogen_tags (currently the PM
 * file) and flags an autogen iteration_count that disagrees with results.
 */
export function buildIdentityRows(
  tagDiff: TagDiffRow[],
  baseline: CompareRunIdentity | null,
  candidate: CompareRunIdentity | null,
  baselineIterations: number[] = [],
  candidateIterations: number[] = []
): IdentityRow[] {
  const rows: IdentityRow[] = [];

  if (baseline && candidate) {
    rows.push({
      key: 'test_suite_pm_file',
      label: 'Test suite PM file (hash-only input)',
      source: 'test_run',
      baseline: baseline.pmFile ?? '∅ (missing)',
      candidate: candidate.pmFile ?? '∅ (missing)',
      differs: (baseline.pmFile ?? null) !== (candidate.pmFile ?? null),
    });
  }

  const iterationTag = tagDiff.find((r) => r.key === 'iteration_count');
  if (iterationTag && iterationTag.status === 'equal') {
    const expected = Number(iterationTag.baselineValue);
    if (Number.isFinite(expected)) {
      if (baselineIterations.length > 0 && baselineIterations.length !== expected) {
        rows.push({
          key: 'results_iterations_baseline',
          label: 'Results iterations vs autogen tag (baseline)',
          source: 'results',
          baseline: String(baselineIterations.length),
          candidate: String(expected),
          differs: true,
          note: 'autogen_tags iteration_count does not match the distinct iterations stored in results',
        });
      }
      if (candidateIterations.length > 0 && candidateIterations.length !== expected) {
        rows.push({
          key: 'results_iterations_candidate',
          label: 'Results iterations vs autogen tag (candidate)',
          source: 'results',
          baseline: String(expected),
          candidate: String(candidateIterations.length),
          differs: true,
          note: 'autogen_tags iteration_count does not match the distinct iterations stored in results',
        });
      }
    }
  }

  return rows;
}

export function summarizeResultOverlap(
  baseline: ResultSideStats,
  candidate: ResultSideStats,
  matchedRows: number,
  matchedPrimaryRows: number,
  unmatchedSamples: UnmatchedResultSample[] = []
): ResultOverlap {
  return {
    baseline,
    candidate,
    matchedRows,
    matchedPrimaryRows,
    commonThreads: intersectNumbers(baseline.threads, candidate.threads),
    commonIterations: intersectNumbers(baseline.iterations, candidate.iterations),
    commonMetricNames: intersectStrings(baseline.metricNames, candidate.metricNames),
    unmatchedSamples,
  };
}

function listPreview(values: Array<string | number>, max = 8): string {
  if (values.length === 0) return 'none';
  const shown = values.slice(0, max).join(', ');
  return values.length > max ? `${shown}, … (+${values.length - max})` : shown;
}

/**
 * Markdown rendering used by the "Copy diagnostics" action so an RCA can be
 * pasted into Jira / a triage comment.
 */
export function buildDiagnosticsMarkdown(diag: CompareDiagnosticsResult): string {
  const lines: string[] = [];
  lines.push(`## Compare diagnostics: #${diag.baselineId} vs #${diag.candidateId}`);
  lines.push('');
  lines.push(`**Verdict (${diag.verdict.severity}):** ${diag.verdict.summary}`);
  lines.push('');

  lines.push('### Findings');
  if (diag.findings.length === 0) {
    lines.push('- No findings.');
  } else {
    for (const f of sortFindings(diag.findings)) {
      lines.push(`- **${f.severity.toUpperCase()}** \`${f.code}\` ${f.title}${f.runId ? ` (run #${f.runId})` : ''}`);
      lines.push(`  - ${f.detail}`);
    }
  }
  lines.push('');

  if (diag.baseline && diag.candidate) {
    lines.push('### Run summary');
    lines.push(`- Baseline: #${diag.baseline.id} ${diag.baseline.testName} @ ${diag.baseline.testTimestamp}`);
    lines.push(`  - workload_hash: \`${diag.baseline.workloadHash ?? 'none'}\``);
    lines.push(`- Candidate: #${diag.candidate.id} ${diag.candidate.testName} @ ${diag.candidate.testTimestamp}`);
    lines.push(`  - workload_hash: \`${diag.candidate.workloadHash ?? 'none'}\``);
    lines.push('');
  }

  const changed = diag.tagDiff.filter((r) => r.status !== 'equal');
  lines.push('### Workload identity tags');
  if (changed.length === 0) {
    lines.push('- No autogen_tags differences.');
  } else {
    lines.push('| Tag | Baseline | Candidate | Status |');
    lines.push('| --- | --- | --- | --- |');
    for (const r of changed) {
      lines.push(`| ${r.key} | ${r.baselineDisplay} | ${r.candidateDisplay} | ${r.status} |`);
    }
  }
  lines.push('');

  if (diag.overlap) {
    lines.push('### Result overlap');
    lines.push(`- Baseline rows: ${diag.overlap.baseline.rowCount} (primary: ${diag.overlap.baseline.primaryRowCount})`);
    lines.push(`- Candidate rows: ${diag.overlap.candidate.rowCount} (primary: ${diag.overlap.candidate.primaryRowCount})`);
    lines.push(`- Matched rows: ${diag.overlap.matchedRows} (primary: ${diag.overlap.matchedPrimaryRows})`);
    lines.push(`- Common threads: ${listPreview(diag.overlap.commonThreads)}`);
    lines.push(`- Common iterations: ${listPreview(diag.overlap.commonIterations)}`);
    lines.push(`- Common metric names: ${listPreview(diag.overlap.commonMetricNames)}`);
    lines.push('');
  }

  if (diag.storedComparison) {
    lines.push('### Stored comparison');
    lines.push(
      `- #${diag.storedComparison.id} ${diag.storedComparison.status} (${diag.storedComparison.direction}), max Δ ${diag.storedComparison.maxChangePct.toFixed(2)}% at ${diag.storedComparison.threadOfMaxChange} threads`
    );
    lines.push('');
  }

  return lines.join('\n');
}
