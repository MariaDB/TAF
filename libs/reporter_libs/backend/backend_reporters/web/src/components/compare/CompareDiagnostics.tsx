/**
 * #############################################################################
 * # web::src::components::compare::CompareDiagnostics.tsx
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
 * # Failed-compare RCA panel: verdict, findings, workload identity diff,
 * # baseline-selection timeline, result-pairing overlap, stored comparison,
 * # and a Markdown copy action for triage notes.
 * #############################################################################
 */

'use client';

import React, { useState } from 'react';
import Link from 'next/link';
import { WorkloadTagDiff } from './WorkloadTagDiff';
import { buildDiagnosticsMarkdown, sortFindings } from '@/lib/domain/compareDiagnostics';
import type {
  CompareDiagnosticsResult,
  CompareRunIdentity,
  DiagnosticSeverity,
} from '@/lib/domain/compareDiagnostics';

interface CompareDiagnosticsProps {
  diagnostics: CompareDiagnosticsResult;
}

const SEVERITY_STYLES: Record<DiagnosticSeverity, string> = {
  blocking: 'border-rose-500/40 bg-rose-500/10 text-rose-200',
  warning: 'border-amber-500/40 bg-amber-500/10 text-amber-200',
  info: 'border-slate-700/60 bg-slate-800/40 text-slate-300',
};

const SEVERITY_BADGE: Record<DiagnosticSeverity, string> = {
  blocking: 'bg-rose-500/20 text-rose-300 border-rose-500/30',
  warning: 'bg-amber-500/20 text-amber-300 border-amber-500/30',
  info: 'bg-slate-700/40 text-slate-300 border-slate-600/40',
};

function Stat({ label, value, tone = 'default' }: { label: string; value: React.ReactNode; tone?: 'default' | 'good' | 'bad' }) {
  const toneClass =
    tone === 'good' ? 'text-emerald-300' : tone === 'bad' ? 'text-rose-300' : 'text-slate-100';
  return (
    <div className="rounded-lg border border-slate-800 bg-slate-950/60 px-3 py-2">
      <div className="text-[10px] font-semibold uppercase tracking-wider text-slate-500">{label}</div>
      <div className={`mt-0.5 font-mono text-sm font-bold ${toneClass}`}>{value}</div>
    </div>
  );
}

function ValueList({ values }: { values: Array<string | number> }) {
  if (values.length === 0) return <span className="text-slate-500">none</span>;
  return (
    <span className="font-mono text-[11px] text-slate-300">
      {values.slice(0, 12).join(', ')}
      {values.length > 12 ? `, … (+${values.length - 12})` : ''}
    </span>
  );
}

export function CompareDiagnostics({ diagnostics }: CompareDiagnosticsProps) {
  const [copied, setCopied] = useState<'idle' | 'done' | 'error'>('idle');
  const { verdict, findings } = diagnostics;
  const sortedFindings = sortFindings(findings);
  const invalidTagRuns = [diagnostics.baseline, diagnostics.candidate].filter(
    (r): r is CompareRunIdentity => r !== null && Boolean(r.autogenTagsRaw) && !r.autogenTagsValid
  );

  const handleCopy = async () => {
    try {
      await navigator.clipboard.writeText(buildDiagnosticsMarkdown(diagnostics));
      setCopied('done');
    } catch {
      setCopied('error');
    }
  };

  return (
    <section
      id="compare-diagnostics"
      aria-labelledby="compare-diagnostics-heading"
      tabIndex={-1}
      className="rounded-xl border border-slate-800 bg-slate-900/50 p-5 shadow-xl space-y-4 scroll-mt-6 focus:outline-none"
    >
      <div className="flex flex-col sm:flex-row sm:items-start justify-between gap-3">
        <div>
          <h2 id="compare-diagnostics-heading" className="text-base font-bold text-white tracking-tight flex items-center gap-2">
            Compare Diagnostics
            <span className="rounded-full border border-slate-700 bg-slate-950 px-2 py-0.5 text-[10px] font-semibold uppercase tracking-wider text-slate-400">
              RCA
            </span>
          </h2>
          <p className="mt-1 text-xs text-slate-400">
            Read-only analysis of workload identity, baseline pairing, and result overlap for run #{diagnostics.baselineId} vs #{diagnostics.candidateId}.
          </p>
        </div>
        <button
          type="button"
          onClick={handleCopy}
          className="shrink-0 rounded-lg border border-slate-700 bg-slate-800 px-3 py-1.5 text-xs font-semibold text-slate-200 hover:border-slate-500 hover:bg-slate-700 transition-colors"
        >
          {copied === 'done' ? 'Copied ✓' : copied === 'error' ? 'Copy failed' : 'Copy as Markdown'}
        </button>
      </div>

      <div
        role="status"
        className={`rounded-lg border px-4 py-3 text-xs font-semibold ${SEVERITY_STYLES[verdict.severity]}`}
      >
        {verdict.summary}
      </div>

      <div className="space-y-2">
        {sortedFindings.length === 0 && (
          <p className="rounded-lg border border-slate-800 bg-slate-950/60 p-3 text-xs text-slate-400">
            No findings. Both runs exist, have workload hashes, and their result rows overlap.
          </p>
        )}
        {sortedFindings.map((finding, index) => (
          <div
            key={`${finding.code}-${finding.runId ?? ''}-${index}`}
            className="rounded-lg border border-slate-800 bg-slate-950/50 p-3"
          >
            <div className="flex items-start gap-2">
              <span className={`mt-0.5 inline-flex shrink-0 rounded border px-1.5 py-0.5 text-[9px] font-bold uppercase tracking-wider ${SEVERITY_BADGE[finding.severity]}`}>
                {finding.severity}
              </span>
              <div className="min-w-0">
                <p className="text-xs font-semibold text-slate-100">
                  {finding.title}
                  {finding.runId ? <span className="ml-1 font-mono text-slate-400">#{finding.runId}</span> : null}
                </p>
                <p className="mt-0.5 text-[11px] leading-relaxed text-slate-400">{finding.detail}</p>
                <p className="mt-1 font-mono text-[9px] uppercase tracking-wider text-slate-600">{finding.code}</p>
              </div>
            </div>
          </div>
        ))}
      </div>

      <details open={diagnostics.tagDiff.some((r) => r.status !== 'equal')} className="rounded-lg border border-slate-800 bg-slate-950/30">
        <summary className="cursor-pointer px-3 py-2 text-xs font-semibold text-slate-200">
          Workload identity diff (autogen_tags)
        </summary>
        <div className="border-t border-slate-800 p-3 space-y-3">
          <WorkloadTagDiff
            rows={diagnostics.tagDiff}
            baselineLabel={`Baseline #${diagnostics.baselineId}`}
            candidateLabel={`Candidate #${diagnostics.candidateId}`}
          />

          {invalidTagRuns.length > 0 && (
            <div className="rounded-lg border border-rose-500/30 bg-rose-500/5 p-3">
              <p className="text-[10px] font-semibold uppercase tracking-wider text-rose-300">
                Raw autogen_tags (invalid JSON)
              </p>
              {invalidTagRuns.map((r) => (
                <div key={r.id} className="mt-2 first:mt-1">
                  <p className="font-mono text-[10px] text-rose-300">Run #{r.id}</p>
                  <pre className="mt-1 max-h-32 overflow-auto whitespace-pre-wrap break-all rounded border border-slate-800 bg-slate-950 p-2 font-mono text-[10px] text-slate-300">
                    {r.autogenTagsRaw}
                  </pre>
                </div>
              ))}
            </div>
          )}

          {diagnostics.identityRows.length > 0 && (
            <div className="overflow-x-auto rounded-lg border border-slate-800">
              <table className="w-full text-left text-xs border-collapse" aria-label="Additional workload hash inputs">
                <caption className="sr-only">
                  Hash inputs that are not covered by autogen_tags, plus derived consistency checks.
                </caption>
                <thead>
                  <tr className="border-b border-slate-800 bg-slate-950 text-[10px] font-semibold text-slate-400 uppercase tracking-wider">
                    <th scope="col" className="py-2 px-3">Additional input</th>
                    <th scope="col" className="py-2 px-3">Baseline</th>
                    <th scope="col" className="py-2 px-3">Candidate</th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-slate-800/60">
                  {diagnostics.identityRows.map((row) => (
                    <tr key={row.key} className={row.differs ? 'bg-amber-500/5' : ''}>
                      <td className="py-2 px-3 text-slate-200">
                        {row.label}
                        {row.note && <span className="block text-[10px] text-slate-500">{row.note}</span>}
                      </td>
                      <td className="py-2 px-3 font-mono text-slate-300 break-all">{row.baseline}</td>
                      <td className="py-2 px-3 font-mono text-slate-300 break-all">{row.candidate}</td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          )}
        </div>
      </details>

      <details open={!diagnostics.baselineSelection.tafSelectedBaselineId} className="rounded-lg border border-slate-800 bg-slate-950/30">
        <summary className="cursor-pointer px-3 py-2 text-xs font-semibold text-slate-200">
          Baseline selection
        </summary>
        <div className="border-t border-slate-800 p-3 space-y-3 text-xs">
          <p className="text-slate-400">
            Candidate hash:{' '}
            <code className="font-mono text-slate-200">{diagnostics.baselineSelection.candidateHash ?? 'none'}</code>
          </p>
          {!diagnostics.baselineSelection.candidateHash ? (
            <p className="text-amber-300">
              The candidate has no workload hash, so TAF cannot match it against any baseline.
            </p>
          ) : diagnostics.baselineSelection.tafSelectedBaselineId ? (
            <p className="text-emerald-300">
              TAF would auto-select{' '}
              <Link
                href={`/runs/${diagnostics.baselineSelection.tafSelectedBaselineId}`}
                className="font-mono font-bold underline hover:text-emerald-200"
              >
                #{diagnostics.baselineSelection.tafSelectedBaselineId}
              </Link>{' '}
              (newest earlier baseline with the same hash).
            </p>
          ) : (
            <p className="text-rose-300">
              TAF would find no baseline: no run with this hash is both <code className="font-mono">is_baseline</code> and earlier than the candidate.
            </p>
          )}

          {diagnostics.baselineSelection.sameHashBaselines.length > 0 && (
            <div>
              <p className="mb-1 text-[10px] font-semibold uppercase tracking-wider text-slate-500">
                Baselines with the same hash
              </p>
              <ul className="space-y-1">
                {diagnostics.baselineSelection.sameHashBaselines.map((b) => (
                  <li key={b.id} className="flex flex-wrap items-center gap-2">
                    <Link href={`/runs/${b.id}`} className="font-mono font-semibold text-blue-300 hover:underline">
                      #{b.id}
                    </Link>
                    <span className="text-slate-400">{b.testName}</span>
                    <span className="font-mono text-[10px] text-slate-500">{b.testTimestamp}</span>
                    <span
                      className={`rounded border px-1.5 py-0.5 text-[9px] font-semibold ${
                        b.relation === 'earlier'
                          ? 'border-emerald-500/30 bg-emerald-500/10 text-emerald-300'
                          : 'border-slate-600/40 bg-slate-800/40 text-slate-400'
                      }`}
                    >
                      {b.relation}
                    </span>
                  </li>
                ))}
              </ul>
            </div>
          )}

          {diagnostics.baselineSelection.nearestBaselines.length > 0 && (
            <div>
              <p className="mb-1 text-[10px] font-semibold uppercase tracking-wider text-slate-500">
                Nearest earlier baselines (any hash)
              </p>
              <ul className="space-y-1">
                {diagnostics.baselineSelection.nearestBaselines.map((b) => (
                  <li key={b.id} className="flex flex-wrap items-center gap-2">
                    <Link href={`/runs/${b.id}`} className="font-mono font-semibold text-blue-300 hover:underline">
                      #{b.id}
                    </Link>
                    <span className="text-slate-400">{b.testName}</span>
                    <span className="font-mono text-[10px] text-slate-500">{b.testTimestamp}</span>
                    <span
                      className={`rounded border px-1.5 py-0.5 text-[9px] font-semibold ${
                        b.hashMatches
                          ? 'border-emerald-500/30 bg-emerald-500/10 text-emerald-300'
                          : 'border-amber-500/30 bg-amber-500/10 text-amber-300'
                      }`}
                    >
                      {b.hashMatches ? 'hash matches' : 'hash differs'}
                    </span>
                  </li>
                ))}
              </ul>
            </div>
          )}
        </div>
      </details>

      {diagnostics.overlap && (
        <details open={diagnostics.overlap.matchedRows === 0} className="rounded-lg border border-slate-800 bg-slate-950/30">
          <summary className="cursor-pointer px-3 py-2 text-xs font-semibold text-slate-200">
            Result overlap (what do_compare can pair)
          </summary>
          <div className="border-t border-slate-800 p-3 space-y-3">
            <div className="grid grid-cols-2 sm:grid-cols-4 gap-2">
              <Stat label="Baseline rows" value={diagnostics.overlap.baseline.rowCount} />
              <Stat label="Candidate rows" value={diagnostics.overlap.candidate.rowCount} />
              <Stat
                label="Matched rows"
                value={diagnostics.overlap.matchedRows}
                tone={diagnostics.overlap.matchedRows === 0 ? 'bad' : 'good'}
              />
              <Stat
                label="Matched primary"
                value={diagnostics.overlap.matchedPrimaryRows}
                tone={diagnostics.overlap.matchedPrimaryRows === 0 ? 'bad' : 'good'}
              />
            </div>

            <dl className="grid grid-cols-1 sm:grid-cols-3 gap-2 text-xs">
              <div className="rounded-lg border border-slate-800 bg-slate-950/60 p-2.5">
                <dt className="text-[10px] font-semibold uppercase tracking-wider text-slate-500">Common threads</dt>
                <dd className="mt-1"><ValueList values={diagnostics.overlap.commonThreads} /></dd>
              </div>
              <div className="rounded-lg border border-slate-800 bg-slate-950/60 p-2.5">
                <dt className="text-[10px] font-semibold uppercase tracking-wider text-slate-500">Common iterations</dt>
                <dd className="mt-1"><ValueList values={diagnostics.overlap.commonIterations} /></dd>
              </div>
              <div className="rounded-lg border border-slate-800 bg-slate-950/60 p-2.5">
                <dt className="text-[10px] font-semibold uppercase tracking-wider text-slate-500">Common metric names</dt>
                <dd className="mt-1"><ValueList values={diagnostics.overlap.commonMetricNames} /></dd>
              </div>
            </dl>

            {diagnostics.overlap.unmatchedSamples.length > 0 && (
              <div className="overflow-x-auto rounded-lg border border-slate-800">
                <table className="w-full text-left text-xs border-collapse" aria-label="Sample unmatched result rows">
                  <caption className="sr-only">
                    A sample of result rows from each run that have no counterpart in the other run.
                  </caption>
                  <thead>
                    <tr className="border-b border-slate-800 bg-slate-950 text-[10px] font-semibold text-slate-400 uppercase tracking-wider">
                      <th scope="col" className="py-2 px-2.5">Side</th>
                      <th scope="col" className="py-2 px-2.5">Threads</th>
                      <th scope="col" className="py-2 px-2.5">Iter</th>
                      <th scope="col" className="py-2 px-2.5">Metric</th>
                      <th scope="col" className="py-2 px-2.5">Type</th>
                      <th scope="col" className="py-2 px-2.5">Dimension</th>
                      <th scope="col" className="py-2 px-2.5">Unit</th>
                    </tr>
                  </thead>
                  <tbody className="divide-y divide-slate-800/60">
                    {diagnostics.overlap.unmatchedSamples.map((s, index) => (
                      <tr key={`${s.side}-${s.threads}-${s.iteration}-${s.metricName}-${index}`}>
                        <td className="py-1.5 px-2.5">
                          <span
                            className={`rounded border px-1.5 py-0.5 text-[9px] font-semibold ${
                              s.side === 'baseline'
                                ? 'border-blue-500/30 bg-blue-500/10 text-blue-300'
                                : 'border-purple-500/30 bg-purple-500/10 text-purple-300'
                            }`}
                          >
                            {s.side}
                          </span>
                        </td>
                        <td className="py-1.5 px-2.5 font-mono text-slate-300">{s.threads}</td>
                        <td className="py-1.5 px-2.5 font-mono text-slate-300">{s.iteration}</td>
                        <td className="py-1.5 px-2.5 font-mono text-slate-200">{s.metricName}</td>
                        <td className="py-1.5 px-2.5 font-mono text-slate-400">{s.metricType ?? 'NULL'}</td>
                        <td className="py-1.5 px-2.5 font-mono text-slate-400">{s.metricDimension ?? 'NULL'}</td>
                        <td className="py-1.5 px-2.5 font-mono text-slate-400">{s.metricUnit ?? 'NULL'}</td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>
            )}
          </div>
        </details>
      )}

      {diagnostics.storedComparison && (
        <div className="rounded-lg border border-slate-800 bg-slate-950/40 p-3 text-xs">
          <p className="font-semibold text-slate-200">Stored comparison</p>
          <p className="mt-1 text-slate-400">
            <span className="font-mono text-slate-200">#{diagnostics.storedComparison.id}</span>{' '}
            <span className="font-semibold text-white">{diagnostics.storedComparison.status}</span> ·{' '}
            {diagnostics.storedComparison.baselineRunId} → {diagnostics.storedComparison.candidateRunId} (
            {diagnostics.storedComparison.direction}) · max Δ{' '}
            <span className="font-mono">{diagnostics.storedComparison.maxChangePct.toFixed(2)}%</span> at{' '}
            {diagnostics.storedComparison.threadOfMaxChange} threads · {diagnostics.storedComparison.createdAt}
          </p>
        </div>
      )}

      <p className="text-[10px] leading-relaxed text-slate-500">
        TAF run logs (including the parser&apos;s <code className="font-mono">No baseline exists for this test.</code> message
        and Java stack traces) are written to <code className="font-mono">logs/run.log</code> on the runner and are not stored
        in <code className="font-mono">taf_backend</code>. If this panel finds no cause, check that file next.
      </p>
    </section>
  );
}
