/**
 * #############################################################################
 * # web::src::lib::domain::compareDiagnostics.spec.ts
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
 * # Unit tests for the pure compare-diagnostics helpers: autogen_tags diff,
 * # hash comparison, result-overlap intersections, verdict selection, and
 * # Markdown export.
 * #############################################################################
 */

import { describe, it, expect } from 'vitest';
import {
  buildDiagnosticsMarkdown,
  buildIdentityRows,
  diffTagObjects,
  hashesMatch,
  pickVerdict,
  summarizeResultOverlap,
} from './compareDiagnostics';
import type {
  CompareDiagnosticsResult,
  CompareRunIdentity,
  DiagnosticFinding,
  ResultSideStats,
} from './compareDiagnostics';

function runIdentity(overrides: Partial<CompareRunIdentity> = {}): CompareRunIdentity {
  return {
    id: '1',
    testName: 'tpcc',
    suiteName: 'hammerdb',
    suiteVersion: '4.0',
    testTimestamp: '2026-01-01 10:00:00',
    workloadHash: 'aaa',
    autogenTagsRaw: '{}',
    autogenTags: {},
    autogenTagsValid: true,
    isBaseline: true,
    hostName: 'host1',
    cpuModel: 'EPYC',
    systemId: '1',
    configId: '1',
    dbMaker: 'MariaDB',
    dbEngine: 'InnoDB',
    dbVersion: '11.4.2',
    threadList: '4,8',
    pmFile: 'tpcc.pm',
    tafHarnessVersion: '4.0',
    clientVersion: '1.0',
    testDuration: 60,
    warmupThreads: 0,
    warmupDuration: 0,
    numberOfRows: 1000,
    numberOfTables: 10,
    rangeSize: 1,
    connector: 'jdbc',
    testSuiteRevision: 1,
    pctWarning: 3,
    pctFail: 5,
    pctGain: 5,
    pctDurationDrift: 10,
    ...overrides,
  };
}

function sideStats(runId: string, threads: number[], iterations: number[], metricNames: string[]): ResultSideStats {
  return {
    runId,
    rowCount: threads.length * iterations.length * metricNames.length,
    primaryRowCount: threads.length * iterations.length * metricNames.length,
    threads,
    iterations,
    metricNames,
  };
}

describe('diffTagObjects', () => {
  it('classifies equal, changed, only-baseline, and only-candidate keys', () => {
    const rows = diffTagObjects(
      { suite: 'tpcc', scale: 1000, dropped: 'x', threads: '4,8' },
      { suite: 'tpcc', scale: 200, added: true, threads: '4,8' }
    );

    const byKey = Object.fromEntries(rows.map((r) => [r.key, r]));
    expect(byKey.suite.status).toBe('equal');
    expect(byKey.scale.status).toBe('changed');
    expect(byKey.dropped.status).toBe('only-baseline');
    expect(byKey.added.status).toBe('only-candidate');
    expect(byKey.threads.status).toBe('equal');
  });

  it('distinguishes a missing key from JSON null', () => {
    const rows = diffTagObjects({ a: null }, {});
    expect(rows[0].key).toBe('a');
    expect(rows[0].status).toBe('only-baseline');
    expect(rows[0].baselineDisplay).toBe('null');

    const missing = diffTagObjects({}, { a: null });
    expect(missing[0].status).toBe('only-candidate');
    expect(missing[0].candidateDisplay).toBe('null');
  });

  it('is type-aware: number 1 differs from string "1" and marks the type change', () => {
    const [row] = diffTagObjects({ a: 1 }, { a: '1' });
    expect(row.status).toBe('changed');
    expect(row.typeChanged).toBe(true);
  });

  it('compares nested objects independent of key order', () => {
    const [row] = diffTagObjects({ a: { x: 1, y: 2 } }, { a: { y: 2, x: 1 } });
    expect(row.status).toBe('equal');
  });

  it('treats an absent autogen_tags object as empty', () => {
    const rows = diffTagObjects(null, { a: 1 });
    expect(rows).toHaveLength(1);
    expect(rows[0].status).toBe('only-candidate');
  });
});

describe('hashesMatch', () => {
  it('matches case-insensitively and trims whitespace', () => {
    expect(hashesMatch('ABC123', ' abc123 ')).toBe(true);
  });

  it('never matches empty or null hashes', () => {
    expect(hashesMatch('', '')).toBe(false);
    expect(hashesMatch(null, 'abc')).toBe(false);
    expect(hashesMatch('abc', undefined)).toBe(false);
  });
});

describe('summarizeResultOverlap', () => {
  it('intersects threads, iterations and metric names', () => {
    const overlap = summarizeResultOverlap(
      sideStats('1', [4, 8], [1, 2], ['tpmC', 'latency']),
      sideStats('2', [8, 16], [2, 3], ['tpmC', 'qps']),
      10,
      8
    );

    expect(overlap.commonThreads).toEqual([8]);
    expect(overlap.commonIterations).toEqual([2]);
    expect(overlap.commonMetricNames).toEqual(['tpmC']);
  });
});

describe('pickVerdict', () => {
  const finding = (severity: DiagnosticFinding['severity'], title: string): DiagnosticFinding => ({
    code: 'X',
    severity,
    title,
    detail: '',
  });

  it('prefers blocking over warning and info', () => {
    expect(pickVerdict([finding('info', 'i'), finding('warning', 'w'), finding('blocking', 'b')], null)).toEqual({
      severity: 'blocking',
      summary: 'Blocked: b',
    });
  });

  it('falls back to warning', () => {
    expect(pickVerdict([finding('warning', 'w')], null).summary).toBe('Compare can run, but: w');
  });

  it('mentions a stored comparison when there are no problems', () => {
    const verdict = pickVerdict([], {
      id: '9',
      status: 'GAIN',
      baselineRunId: '1',
      candidateRunId: '2',
      threadOfMaxChange: 8,
      maxChangePct: 12,
      maxChangeValue: 3,
      createdAt: 'now',
      direction: 'as-entered',
    });
    expect(verdict.summary).toContain('GAIN');
  });
});

describe('buildIdentityRows', () => {
  it('adds the PM file and flags autogen iteration_count drift', () => {
    const tagDiff = diffTagObjects({ iteration_count: 2 }, { iteration_count: 2 });
    const rows = buildIdentityRows(
      tagDiff,
      runIdentity({ pmFile: 'a.pm' }),
      runIdentity({ id: '2', pmFile: 'b.pm' }),
      [1, 2],
      [1, 2, 3]
    );

    expect(rows.find((r) => r.key === 'test_suite_pm_file')?.differs).toBe(true);
    expect(rows.find((r) => r.key === 'results_iterations_candidate')?.differs).toBe(true);
  });
});

describe('buildDiagnosticsMarkdown', () => {
  it('includes the verdict, findings, changed tags, and overlap', () => {
    const diag: CompareDiagnosticsResult = {
      baselineId: '1',
      candidateId: '2',
      baseline: runIdentity(),
      candidate: runIdentity({ id: '2', workloadHash: 'bbb' }),
      verdict: { severity: 'blocking', summary: 'Blocked: Workload hashes differ' },
      findings: [
        { code: 'WORKLOAD_HASH_MISMATCH', severity: 'blocking', title: 'Workload hashes differ', detail: 'scale differs' },
      ],
      tagDiff: diffTagObjects({ scale: 1000 }, { scale: 200 }),
      identityRows: [],
      baselineSelection: {
        candidateHash: 'bbb',
        tafSelectedBaselineId: null,
        sameHashBaselines: [],
        nearestBaselines: [],
        candidateIsBaseline: false,
      },
      overlap: summarizeResultOverlap(sideStats('1', [4], [1], ['tpmC']), sideStats('2', [4], [1], ['tpmC']), 1, 1),
      storedComparison: null,
    };

    const md = buildDiagnosticsMarkdown(diag);
    expect(md).toContain('Blocked: Workload hashes differ');
    expect(md).toContain('WORKLOAD_HASH_MISMATCH');
    expect(md).toContain('| scale | 1000 | 200 | changed |');
    expect(md).toContain('Matched rows: 1');
  });
});
