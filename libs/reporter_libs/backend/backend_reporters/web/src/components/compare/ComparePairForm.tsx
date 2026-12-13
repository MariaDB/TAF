/**
 * #############################################################################
 * # web::src::components::compare::ComparePairForm.tsx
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
 * # Two-field form for pasting test_run IDs and jumping straight into the
 * # Compare view / diagnostics panel (used from a failed compare or triage note).
 * #############################################################################
 */

'use client';

import React, { useId, useState } from 'react';
import { useRouter } from 'next/navigation';
import { isSafeReturnPath } from '@/lib/navigation/returnUrl';

interface ComparePairFormProps {
  initialBaselineId?: string;
  initialCandidateId?: string;
  from?: string;
  variant?: 'compact' | 'hero';
}

export function ComparePairForm({
  initialBaselineId,
  initialCandidateId,
  from,
  variant = 'compact',
}: ComparePairFormProps) {
  const router = useRouter();
  const baselineInputId = useId();
  const candidateInputId = useId();

  const [baselineId, setBaselineId] = useState(initialBaselineId ?? '');
  const [candidateId, setCandidateId] = useState(initialCandidateId ?? '');
  const [error, setError] = useState<string | null>(null);

  const isHero = variant === 'hero';

  const handleSubmit = (event: React.FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    const baseline = baselineId.trim();
    const candidate = candidateId.trim();

    if (!/^\d+$/.test(baseline) || !/^\d+$/.test(candidate)) {
      setError('Enter numeric test_run IDs for both fields.');
      return;
    }
    if (baseline === candidate) {
      setError('Choose two different test_run IDs.');
      return;
    }

    setError(null);
    const params = new URLSearchParams();
    params.set('baseline', baseline);
    params.set('candidate', candidate);
    if (isSafeReturnPath(from)) params.set('from', from);
    router.push(`/compare?${params.toString()}`);
  };

  return (
    <form
      onSubmit={handleSubmit}
      aria-label="Compare two runs by ID"
      className={
        isHero
          ? 'w-full max-w-xl mx-auto rounded-2xl border border-slate-800 bg-slate-900/60 p-5 shadow-xl space-y-3'
          : 'rounded-xl border border-slate-800 bg-slate-900/50 p-3 shadow-lg flex flex-col sm:flex-row sm:items-end gap-3'
      }
    >
      {isHero && (
        <div>
          <h3 className="text-sm font-bold text-white">Have two run IDs already?</h3>
          <p className="mt-1 text-xs text-slate-400">
            Paste the baseline and candidate IDs from a failed compare to inspect their workload
            identity, baseline pairing, and result overlap.
          </p>
        </div>
      )}

      <div className={isHero ? 'grid grid-cols-1 sm:grid-cols-2 gap-3' : 'flex flex-1 flex-col sm:flex-row gap-3'}>
        <div className="flex-1">
          <label htmlFor={baselineInputId} className="block text-[10px] font-semibold uppercase tracking-wider text-slate-400 mb-1">
            Baseline run ID
          </label>
          <input
            id={baselineInputId}
            name="baseline"
            type="text"
            inputMode="numeric"
            pattern="[0-9]*"
            value={baselineId}
            onChange={(e) => setBaselineId(e.target.value)}
            placeholder="e.g. 42"
            className="w-full rounded-lg border border-slate-800 bg-slate-950 px-3 py-1.5 text-xs text-slate-100 placeholder-slate-500 focus:border-blue-500 focus:outline-none focus:ring-1 focus:ring-blue-500"
          />
        </div>
        <div className="flex-1">
          <label htmlFor={candidateInputId} className="block text-[10px] font-semibold uppercase tracking-wider text-slate-400 mb-1">
            Candidate run ID
          </label>
          <input
            id={candidateInputId}
            name="candidate"
            type="text"
            inputMode="numeric"
            pattern="[0-9]*"
            value={candidateId}
            onChange={(e) => setCandidateId(e.target.value)}
            placeholder="e.g. 43"
            className="w-full rounded-lg border border-slate-800 bg-slate-950 px-3 py-1.5 text-xs text-slate-100 placeholder-slate-500 focus:border-blue-500 focus:outline-none focus:ring-1 focus:ring-blue-500"
          />
        </div>
      </div>

      <button
        type="submit"
        className={`inline-flex items-center justify-center gap-2 rounded-xl bg-gradient-to-r from-blue-600 to-indigo-600 px-4 py-2 text-xs font-semibold text-white shadow-lg shadow-blue-500/25 hover:from-blue-500 hover:to-indigo-500 transition-all ${
          isHero ? 'w-full' : 'shrink-0'
        }`}
      >
        <svg className="w-3.5 h-3.5" fill="none" viewBox="0 0 24 24" stroke="currentColor" aria-hidden="true">
          <path strokeLinecap="round" strokeLinejoin="round" strokeWidth={2} d="M8 7h12m0 0l-4-4m4 4l-4 4m0 6H4m0 0l4 4m-4-4l4-4" />
        </svg>
        Compare &amp; Diagnose
      </button>

      {error && (
        <p role="alert" className={`text-xs text-rose-300 ${isHero ? '' : 'sm:max-w-[220px]'}`}>
          {error}
        </p>
      )}
    </form>
  );
}
