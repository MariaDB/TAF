'use client';

/**
 * #############################################################################
 * # web::src::components::runs::RunDetailHeader.tsx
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
 * #############################################################################
 */


import React, { useState } from 'react';
import Link from 'next/link';
import { useSearchParams } from 'next/navigation';
import { useBaselineAlias, DEFAULT_BASELINE_ALIAS } from '@/contexts/BaselineAliasContext';
import type { RunDetail } from '@/lib/domain/types';

interface RunDetailHeaderProps {
  run: RunDetail;
  backHref?: string;
  baselineAlias?: string;
}

const RUN_BROWSER_STORAGE_KEYS = [
  'taf.runs.lastBrowserUrl',
  'taf.runBrowserUrl',
  'tafRunBrowserUrl',
  'runBrowserUrl',
  'lastRunBrowserUrl',
  'taf.runs.lastUrl',
];

function readStoredRunBrowserUrl(): string {
  if (typeof window === 'undefined') return '/';
  // Prefer explicitly known keys.
  for (const key of RUN_BROWSER_STORAGE_KEYS) {
    try {
      const v = sessionStorage.getItem(key) || localStorage.getItem(key);
      if (v && v.startsWith('/') && !v.startsWith('/runs') && !v.startsWith('/compare')) {
        return v;
      }
    } catch {
      /* ignore */
    }
  }
  // Heuristic: any storage key mentioning run/browser/return/referrer/previous.
  try {
    const storages = [sessionStorage, localStorage];
    for (const storage of storages) {
      for (let i = 0; i < storage.length; i++) {
        const key = storage.key(i);
        if (!key) continue;
        const lk = key.toLowerCase();
        if (!/run|browser|return|referrer|previous|lasturl|last_url/.test(lk)) continue;
        const v = storage.getItem(key);
        if (v && v.startsWith('/') && !v.startsWith('/runs') && !v.startsWith('/compare')) {
          return v;
        }
        // Maybe stored as JSON
        if (v) {
          try {
            const parsed = JSON.parse(v);
            if (typeof parsed === 'string' && parsed.startsWith('/') && !parsed.startsWith('/runs') && !parsed.startsWith('/compare')) {
              return parsed;
            }
            if (parsed && typeof parsed === 'object') {
              for (const candidate of Object.values(parsed)) {
                if (typeof candidate === 'string' && candidate.startsWith('/') && !candidate.startsWith('/runs') && !candidate.startsWith('/compare')) {
                  return candidate;
                }
              }
            }
          } catch {
            /* ignore */
          }
        }
      }
    }
  } catch {
    /* ignore */
  }
  return '/';
}

export function RunDetailHeader(props: RunDetailHeaderProps) {
  const { run } = props;
  const contextAlias = useBaselineAlias();
  const alias = props.baselineAlias || contextAlias || DEFAULT_BASELINE_ALIAS;
  const provided = props.backHref;

  const searchParams = useSearchParams();
  const fromSearchParams =
    searchParams?.get('from') ||
    searchParams?.get('backHref') ||
    null;

  const [storedBackHref] = useState(() => readStoredRunBrowserUrl());
  const backHref = provided || fromSearchParams || storedBackHref || '/';

  return (
    <div className="space-y-4">
      <div className="flex items-center justify-between">
        <Link href={backHref} className="text-xs font-medium text-slate-400 hover:text-white">
          ← Back to Run Browser
        </Link>
        <span className="font-mono text-xs text-slate-400">Run #{run.id}</span>
      </div>

      <div className="rounded-xl border border-slate-800 bg-slate-900/60 p-5 shadow-xl">
        <h1 className="text-xl font-bold text-white tracking-tight">{run.testName}</h1>
        {run.testCaseTag && (
          <span className="mt-1 inline-block rounded bg-slate-800 px-2 py-0.5 font-mono text-xs text-slate-300 border border-slate-700">
            {run.testCaseTag}
          </span>
        )}

        <div className="mt-4 grid grid-cols-2 gap-3 text-xs md:grid-cols-4">
          <div>
            <span className="block text-[11px] text-slate-500">Database</span>
            <span className="font-semibold text-slate-200">{run.dbMaker}</span>{' '}
            <span className="font-mono text-slate-400">{run.dbVersion}</span>
          </div>
          <div>
            <span className="block text-[11px] text-slate-500">Suite</span>
            <span className="font-mono text-slate-200">{run.suiteName}</span>
          </div>
          <div>
            <span className="block text-[11px] text-slate-500">System / Host</span>
            <span className="font-mono text-slate-200">{run.hostName}</span>
            <div className="text-[10px] text-slate-500">{run.cpuModel}</div>
          </div>
          <div>
            <span className="block text-[11px] text-slate-500">Timestamp</span>
            <span className="font-mono text-slate-300">{run.testTimestamp}</span>
          </div>
          <div>
            <span className="block text-[11px] text-slate-500">Threads</span>
            <span className="font-mono text-slate-200">{run.threads.join(', ')}</span>
          </div>
          <div>
            <span className="block text-[11px] text-slate-500">Iterations</span>
            <span className="font-mono text-slate-200">{run.iterationCount ?? run.resultCount}</span>
          </div>
          <div>
            <span className="block text-[11px] text-slate-500">{alias}</span>
            <span className="font-mono text-slate-200">{run.isBaseline ? 'Yes' : 'No'}</span>
          </div>
          <div>
            <span className="block text-[11px] text-slate-500">Workload Hash</span>
            <span className="font-mono text-slate-200 text-[10px] break-all">{run.workloadHash || '—'}</span>
          </div>
        </div>
      </div>
    </div>
  );
}