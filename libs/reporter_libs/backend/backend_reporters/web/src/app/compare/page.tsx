/**
 * #############################################################################
 * # web::src::app::compare::page.tsx
 * #
 * # Created: October 2026
 * # Last Modified: October 2026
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
 * # Server Component for the Compare View. Validates baseline and candidate IDs,
 * # enforces the workload_hash compatibility guard, renders side-by-side run headers,
 * # greyscale-accessible status badges, and the per-thread delta matrix.
 * #############################################################################
 */

import React from 'react';
import Link from 'next/link';
import { getRunById } from '@/lib/db/queries/runs';
import { computeComparison, getCandidateBaselines } from '@/lib/db/queries/compare';
import { getComparisonDiagnostics } from '@/lib/db/queries/compareDiagnostics';
import { getRunMetricMatrix } from '@/lib/db/queries/results';
import type { ComparisonDeltaRow } from '@/lib/domain/types';
import { RunHeaderPair } from '@/components/compare/RunHeaderPair';
import { CompatibilityGuard } from '@/components/compare/CompatibilityGuard';
import { ConfigDiff } from '@/components/compare/ConfigDiff';
import { CompareDiagnostics } from '@/components/compare/CompareDiagnostics';
import { CompareInteractiveSection } from '@/components/compare/CompareInteractiveSection';
import { ComparePairForm } from '@/components/compare/ComparePairForm';
import { isDashboardPath, isSafeReturnPath } from '@/lib/navigation/returnUrl';

export const dynamic = 'force-dynamic';

interface ComparePageProps {
  searchParams: Promise<{ [key: string]: string | string[] | undefined }>;
}

export default async function ComparePage({ searchParams }: ComparePageProps) {
  const sp = await searchParams;
  const baselineId = typeof sp.baseline === 'string' ? sp.baseline : undefined;
  const candidateId = typeof sp.candidate === 'string' ? sp.candidate : undefined;
  const isForced = sp.force === 'true';
  const backHref = isSafeReturnPath(sp.from) ? sp.from : undefined;
  const returnHref = backHref ?? '/';
  const fromDashboard = isDashboardPath(returnHref);

  // 1. Validate required parameters
  if (!baselineId || !candidateId) {
    return (
      <main className="mx-auto max-w-7xl px-4 sm:px-6 lg:px-8 py-12">
        <div className="rounded-2xl border border-slate-800 bg-slate-900/40 p-12 text-center max-w-xl mx-auto shadow-2xl">
          <div className="mx-auto mb-4 flex h-12 w-12 items-center justify-center rounded-full bg-blue-500/10 text-blue-400">
            <svg className="w-6 h-6" fill="none" viewBox="0 0 24 24" stroke="currentColor">
              <path strokeLinecap="round" strokeLinejoin="round" strokeWidth={2} d="M8 7h12m0 0l-4-4m4 4l-4 4m0 6H4m0 0l4 4m-4-4l4-4" />
            </svg>
          </div>
          <h2 className="text-lg font-bold text-white">Select Two Runs to Compare</h2>
          <p className="mt-2 text-xs text-slate-400 leading-relaxed">
            Comparison analysis requires both a baseline run and a candidate run. Return to the {fromDashboard ? 'Dashboard' : 'Run Browser'} to pick them, or paste the two IDs below.
          </p>
          <div className="mt-5">
            <ComparePairForm variant="hero" from={backHref} />
          </div>
          <div className="mt-5 border-t border-slate-800 pt-5">
            <Link
              href={returnHref}
              className="inline-flex items-center gap-2 rounded-xl border border-slate-700 bg-slate-800 px-4 py-2.5 text-xs font-semibold text-slate-200 hover:border-slate-500 hover:bg-slate-700 transition-all"
            >
              {fromDashboard ? '← Back to Dashboard' : '← Open Run Browser'}
            </Link>
          </div>
        </div>
      </main>
    );
  }

  // 2. Fetch baseline and candidate run details
  const [baselineRun, candidateRun] = await Promise.all([
    getRunById(baselineId),
    getRunById(candidateId),
  ]);

  if (!baselineRun || !candidateRun) {
    return (
      <main className="mx-auto max-w-7xl px-4 sm:px-6 lg:px-8 py-12">
        <div className="rounded-xl border border-rose-500/40 bg-rose-500/10 p-8 text-center max-w-lg mx-auto">
          <h2 className="text-base font-bold text-white">Test Run Not Found</h2>
          <p className="mt-2 text-xs text-rose-300">
            Could not find run records in taf_backend for baseline #{baselineId} and candidate #{candidateId}.
          </p>
          <div className="mt-4">
            <Link href={returnHref} className="text-xs text-white underline hover:text-slate-300">
              {fromDashboard ? 'Return to Dashboard' : 'Return to Run Browser'}
            </Link>
          </div>
        </div>
      </main>
    );
  }

  // 3. Compute Comparison, Check Compatibility, and run the RCA diagnostics
  const [comparison, baselineMatrix, candidateMatrix, diagnostics] = await Promise.all([
    computeComparison(baselineId, candidateId, { force: isForced }),
    getRunMetricMatrix(baselineId),
    getRunMetricMatrix(candidateId),
    getComparisonDiagnostics(baselineId, candidateId),
  ]);

  const baselineByMetric = new Map<string, Map<number, (typeof baselineMatrix)[number]>>();
  for (const r of baselineMatrix) {
    if (!baselineByMetric.has(r.metricName)) baselineByMetric.set(r.metricName, new Map());
    baselineByMetric.get(r.metricName)!.set(r.threads, r);
  }
  const candidateByMetric = new Map<string, Map<number, (typeof candidateMatrix)[number]>>();
  for (const r of candidateMatrix) {
    if (!candidateByMetric.has(r.metricName)) candidateByMetric.set(r.metricName, new Map());
    candidateByMetric.get(r.metricName)!.set(r.threads, r);
  }

  const chartRows: ComparisonDeltaRow[] = [];
  const allMetricNames = new Set<string>([
    ...baselineByMetric.keys(),
    ...candidateByMetric.keys(),
  ]);
  for (const metricName of allMetricNames) {
    const bMap = baselineByMetric.get(metricName);
    const cMap = candidateByMetric.get(metricName);
    const threadSet = new Set<number>([
      ...(bMap ? bMap.keys() : []),
      ...(cMap ? cMap.keys() : []),
    ]);
    for (const threads of threadSet) {
      const b = bMap ? bMap.get(threads) : undefined;
      const c = cMap ? cMap.get(threads) : undefined;
      if (!b || !c) continue;
      const baselineValue = b.avgValue;
      const candidateValue = c.avgValue;
      const rawDiff = candidateValue - baselineValue;
      const changePct = baselineValue === 0 ? 0 : (rawDiff / baselineValue) * 100;
      chartRows.push({
        threads,
        metricName,
        baselineValue,
        candidateValue,
        rawDiff,
        changePct,
        metricUnit: b.metricUnit || c.metricUnit || undefined,
        baselineMin: b.minValue,
        baselineMax: b.maxValue,
        candidateMin: c.minValue,
        candidateMax: c.maxValue,
        baselineStdDev: b.stdDev,
        candidateStdDev: c.stdDev,
        iterationsCount: b.count,
        isMaxDelta: false,
      });
    }
  }

  // If incompatible, fetch suggested compatible baselines
  let compatibleBaselines: any[] = [];
  if (!comparison.compatible) {
    compatibleBaselines = await getCandidateBaselines(candidateId);
  }

  // Find metric name for the max delta row
  const maxRow = comparison.rows.find((r) => r.isMaxDelta);

  return (
    <main className="mx-auto max-w-7xl px-4 sm:px-6 lg:px-8 py-8 space-y-6">
      {/* Quick pair entry: paste two IDs from a failed compare */}
      <ComparePairForm
        initialBaselineId={baselineId}
        initialCandidateId={candidateId}
        from={backHref}
      />

      {/* Side-by-Side Run Headers */}
      <RunHeaderPair baseline={baselineRun} candidate={candidateRun} backHref={backHref} />

      {/* Compatibility Guard Warning Banner */}
      {!comparison.compatible && (
        <CompatibilityGuard
          baselineId={baselineId}
          candidateId={candidateId}
          baselineHash={baselineRun.workloadHash}
          candidateHash={candidateRun.workloadHash}
          isForced={isForced}
          compatibleBaselines={compatibleBaselines}
          tagDiff={diagnostics.tagDiff}
        />
      )}

      {/* Comparison Content (Active if compatible or forced) */}
      {(comparison.compatible || isForced) && (
        <CompareInteractiveSection
          status={comparison.status}
          thresholds={comparison.thresholds}
          baselineId={baselineId}
          baselineName={baselineRun.testName}
          candidateName={candidateRun.testName}
          threadOfMaxChange={comparison.threadOfMaxChange}
          maxChangePct={comparison.maxChangePct}
          maxChangeValue={comparison.maxChangeValue}
          maxMetricName={maxRow?.metricName}
          maxMetricUnit={maxRow?.metricUnit}
          chartRows={chartRows}
          comparisonRows={comparison.rows}
        />
      )}

      {/* Database Configuration Diff (also useful when the pair is incompatible) */}
      {baselineRun.config?.parameters?.length || candidateRun.config?.parameters?.length ? (
        <ConfigDiff
          baselineParams={baselineRun.config?.parameters ?? []}
          candidateParams={candidateRun.config?.parameters ?? []}
          baselineLabel={`Run #${baselineRun.id}`}
          candidateLabel={`Run #${candidateRun.id}`}
        />
      ) : null}

      {/* Failed-compare root-cause analysis */}
      <CompareDiagnostics diagnostics={diagnostics} />
    </main>
  );
}
