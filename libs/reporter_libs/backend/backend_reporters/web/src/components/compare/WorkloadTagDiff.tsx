/**
 * #############################################################################
 * # web::src::components::compare::WorkloadTagDiff.tsx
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
 * # Accessible autogen_tags diff table with a "differences only" toggle and
 * # filter. This is the UI counterpart of compare_workload_hash_tags(), but
 * # type-aware and without aborting on missing/invalid JSON.
 * #############################################################################
 */

'use client';

import React, { useMemo, useState } from 'react';
import type { TagDiffRow } from '@/lib/domain/compareDiagnostics';

interface WorkloadTagDiffProps {
  rows: TagDiffRow[];
  baselineLabel: string;
  candidateLabel: string;
}

const STATUS_STYLES: Record<TagDiffRow['status'], string> = {
  equal: 'text-slate-400 bg-slate-800/40 border-slate-700/40',
  changed: 'text-amber-300 bg-amber-500/10 border-amber-500/30',
  'only-baseline': 'text-rose-300 bg-rose-500/10 border-rose-500/30',
  'only-candidate': 'text-emerald-300 bg-emerald-500/10 border-emerald-500/30',
};

export function WorkloadTagDiff({ rows, baselineLabel, candidateLabel }: WorkloadTagDiffProps) {
  const hasDifferences = rows.some((r) => r.status !== 'equal');
  const [onlyDifferences, setOnlyDifferences] = useState(hasDifferences);
  const [filter, setFilter] = useState('');

  const filtered = useMemo(() => {
    const q = filter.trim().toLowerCase();
    return rows.filter((r) => {
      if (onlyDifferences && r.status === 'equal') return false;
      if (!q) return true;
      return (
        r.key.toLowerCase().includes(q) ||
        r.baselineDisplay.toLowerCase().includes(q) ||
        r.candidateDisplay.toLowerCase().includes(q)
      );
    });
  }, [rows, onlyDifferences, filter]);

  if (rows.length === 0) {
    return (
      <p className="rounded-lg border border-slate-800 bg-slate-950/60 p-3 text-xs text-slate-400">
        No autogen_tags are available for both runs. The identity diff can only use test_run columns.
      </p>
    );
  }

  const changedCount = rows.filter((r) => r.status !== 'equal').length;

  return (
    <div className="space-y-2">
      <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-2">
        <p className="text-xs text-slate-400">
          <span className="font-semibold text-slate-200">{changedCount}</span> differing tag
          {changedCount === 1 ? '' : 's'} of {rows.length}. Missing keys are shown as{' '}
          <code className="font-mono text-slate-300">∅ (missing)</code>, distinct from JSON{' '}
          <code className="font-mono text-slate-300">null</code>.
        </p>
        <div className="flex items-center gap-2">
          <input
            type="text"
            value={filter}
            onChange={(e) => setFilter(e.target.value)}
            placeholder="Filter tags…"
            aria-label="Filter workload identity tags"
            className="w-44 rounded-lg border border-slate-800 bg-slate-950 px-2.5 py-1 text-xs text-slate-100 placeholder-slate-500 focus:border-blue-500 focus:outline-none focus:ring-1 focus:ring-blue-500"
          />
          <label className="inline-flex items-center gap-1.5 text-[11px] font-semibold text-slate-300">
            <input
              type="checkbox"
              checked={onlyDifferences}
              onChange={(e) => setOnlyDifferences(e.target.checked)}
              className="h-3.5 w-3.5 rounded border-slate-700 bg-slate-950 text-blue-500 focus:ring-blue-500"
            />
            Differences only
          </label>
        </div>
      </div>

      <div className="overflow-x-auto rounded-lg border border-slate-800">
        <table className="w-full text-left text-xs border-collapse" aria-label="Workload identity tag differences">
          <caption className="sr-only">
            Comparison of machine-generated workload identity tags between the baseline and candidate runs.
          </caption>
          <thead>
            <tr className="border-b border-slate-800 bg-slate-950 text-[10px] font-semibold text-slate-400 uppercase tracking-wider">
              <th scope="col" className="py-2.5 px-3">Tag</th>
              <th scope="col" className="py-2.5 px-3">{baselineLabel}</th>
              <th scope="col" className="py-2.5 px-3">{candidateLabel}</th>
              <th scope="col" className="py-2.5 px-3">Status</th>
            </tr>
          </thead>
          <tbody className="divide-y divide-slate-800/60">
            {filtered.map((row) => (
              <tr
                key={row.key}
                className={row.status === 'changed' ? 'bg-amber-500/5' : row.status !== 'equal' ? 'bg-slate-800/20' : ''}
              >
                <td className="py-2 px-3 font-mono text-slate-200 break-all">
                  {row.key}
                  {row.typeChanged && (
                    <span className="ml-1.5 rounded bg-purple-500/10 px-1 py-0.5 text-[9px] font-sans font-semibold text-purple-300 border border-purple-500/30">
                      type changed
                    </span>
                  )}
                </td>
                <td className="py-2 px-3 font-mono text-slate-300 break-all">{row.baselineDisplay}</td>
                <td className="py-2 px-3 font-mono text-slate-300 break-all">{row.candidateDisplay}</td>
                <td className="py-2 px-3">
                  <span className={`inline-flex rounded px-1.5 py-0.5 text-[9px] font-semibold border ${STATUS_STYLES[row.status]}`}>
                    {row.status}
                  </span>
                </td>
              </tr>
            ))}
            {filtered.length === 0 && (
              <tr>
                <td colSpan={4} className="py-5 text-center text-slate-500">
                  No tags match the current filter.
                </td>
              </tr>
            )}
          </tbody>
        </table>
      </div>
    </div>
  );
}
