/**
 * #############################################################################
 * # web::src::components::dashboard::DashboardFilterBar.tsx
 * #
 * # Created: October 2026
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
 * # Deep multi-dimensional AND filter bar for the dashboard (Milestone 5.2).
 * # Composable filtering across Suite, Host, DB Version, Workload Hash,
 * # Tag, and Severity status. Every dimension is a dropdown populated from
 * # the available test-run facets (RunFacets), so only values that exist in
 * # the stored test data can be selected.
 * #############################################################################
 */

'use client';

import React from 'react';
import type { DashboardFilters, RunFacets } from '@/lib/domain/types';

interface DashboardFilterBarProps {
  filters: DashboardFilters;
  facets: RunFacets;
  onChangeFilters: (newFilters: Partial<DashboardFilters>) => void;
  onClearFilters: () => void;
}

interface FilterOption {
  value: string;
  label: string;
}

/**
 * Keeps a currently-selected value selectable even when it is absent from
 * the facets (e.g. a value shared by URL that no longer exists in the data).
 */
function withCurrentOption(options: FilterOption[], current?: string): FilterOption[] {
  if (!current || options.some((o) => o.value === current)) return options;
  return [{ value: current, label: current }, ...options];
}

const SELECT_CLASS =
  'w-full rounded-lg border border-slate-800 bg-slate-950 px-2.5 py-1.5 text-xs text-white focus:border-blue-500 focus:outline-none';

export function DashboardFilterBar({
  filters,
  facets,
  onChangeFilters,
  onClearFilters,
}: DashboardFilterBarProps) {
  const hasActiveFilters = Boolean(
    filters.suite ||
    filters.host ||
    filters.dbVersion ||
    filters.workloadHash ||
    filters.tag ||
    filters.severity
  );

  // ---- Dropdown options derived from the available test-run facets ----
  const suiteOptions = withCurrentOption(
    facets.suites.map((s) => ({ value: s.name, label: `${s.name} (${s.count})` })),
    filters.suite
  );

  const hostOptions = withCurrentOption(
    Array.from(new Set(facets.systems.map((s) => s.hostName)))
      .sort((a, b) => a.localeCompare(b))
      .map((h) => ({ value: h, label: h })),
    filters.host
  );

  const dbVersionOptions = withCurrentOption(
    facets.dbVersions.map((v) => ({ value: v, label: v })),
    filters.dbVersion
  );

  // A workload hash can be shared by several suites; keep one entry per hash.
  const workloadOptions: FilterOption[] = [];
  const seenWorkloads = new Set<string>();
  for (const w of facets.workloadHashes) {
    if (seenWorkloads.has(w.workloadHash)) continue;
    seenWorkloads.add(w.workloadHash);
    workloadOptions.push({
      value: w.workloadHash,
      label: `${w.workloadHash.slice(0, 12)}${w.workloadHash.length > 12 ? '…' : ''} (${w.suiteName})`,
    });
  }
  const resolvedWorkloadOptions = withCurrentOption(workloadOptions, filters.workloadHash);

  const tagOptions = withCurrentOption(
    facets.tags.map((t) => ({ value: t, label: t })),
    filters.tag
  );

  return (
    <div className="rounded-xl border border-slate-800 bg-slate-900/50 p-4 backdrop-blur space-y-3">
      <div className="flex flex-wrap items-center justify-between gap-2 border-b border-slate-800/80 pb-2.5">
        <div className="flex items-center gap-2">
          <span className="text-xs font-bold text-white tracking-tight">Multi-Dimensional AND Filters</span>
          <span className="rounded bg-slate-800 px-1.5 py-0.5 text-[10px] font-mono text-slate-400">
            Composable
          </span>
        </div>

        {hasActiveFilters && (
          <button
            type="button"
            onClick={onClearFilters}
            className="text-[11px] font-semibold text-rose-400 hover:text-rose-300 transition-colors"
          >
            ✕ Clear All Filters
          </button>
        )}
      </div>

      <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-6 gap-2.5 text-xs">
        {/* Severity Status Filter */}
        <div>
          <label htmlFor="filter-severity" className="block text-[10px] font-medium text-slate-400 mb-1">Status / Severity</label>
          <select
            id="filter-severity"
            aria-label="Filter by Status / Severity"
            value={filters.severity || ''}
            onChange={(e) => onChangeFilters({ severity: e.target.value || undefined })}
            className={SELECT_CLASS}
          >
            <option value="">All Statuses</option>
            <option value="regressed">REGRESSED</option>
            <option value="warning">WARNING</option>
            <option value="gain">GAIN</option>
            <option value="par">PAR (Parity)</option>
            <option value="par-">PAR-</option>
            <option value="par+">PAR+</option>
          </select>
        </div>

        {/* Suite Filter */}
        <div>
          <label htmlFor="filter-suite" className="block text-[10px] font-medium text-slate-400 mb-1">Test Suite</label>
          <select
            id="filter-suite"
            aria-label="Filter by Test Suite"
            value={filters.suite || ''}
            onChange={(e) => onChangeFilters({ suite: e.target.value || undefined })}
            className={SELECT_CLASS}
          >
            <option value="">All Suites</option>
            {suiteOptions.map((o) => (
              <option key={o.value} value={o.value}>{o.label}</option>
            ))}
          </select>
        </div>

        {/* Host Filter */}
        <div>
          <label htmlFor="filter-host" className="block text-[10px] font-medium text-slate-400 mb-1">Host Machine</label>
          <select
            id="filter-host"
            aria-label="Filter by Host Machine"
            value={filters.host || ''}
            onChange={(e) => onChangeFilters({ host: e.target.value || undefined })}
            className={SELECT_CLASS}
          >
            <option value="">All Hosts</option>
            {hostOptions.map((o) => (
              <option key={o.value} value={o.value}>{o.label}</option>
            ))}
          </select>
        </div>

        {/* DB Version Filter */}
        <div>
          <label htmlFor="filter-dbversion" className="block text-[10px] font-medium text-slate-400 mb-1">Database Version</label>
          <select
            id="filter-dbversion"
            aria-label="Filter by Database Version"
            value={filters.dbVersion || ''}
            onChange={(e) => onChangeFilters({ dbVersion: e.target.value || undefined })}
            className={SELECT_CLASS}
          >
            <option value="">All Versions</option>
            {dbVersionOptions.map((o) => (
              <option key={o.value} value={o.value}>{o.label}</option>
            ))}
          </select>
        </div>

        {/* Workload Hash Filter */}
        <div>
          <label htmlFor="filter-hash" className="block text-[10px] font-medium text-slate-400 mb-1">Workload Hash</label>
          <select
            id="filter-hash"
            aria-label="Filter by Workload Hash"
            value={filters.workloadHash || ''}
            onChange={(e) => onChangeFilters({ workloadHash: e.target.value || undefined })}
            className={`${SELECT_CLASS} font-mono`}
          >
            <option value="">All Workloads</option>
            {resolvedWorkloadOptions.map((o) => (
              <option key={o.value} value={o.value}>{o.label}</option>
            ))}
          </select>
        </div>

        {/* Tag Filter */}
        <div>
          <label htmlFor="filter-tag" className="block text-[10px] font-medium text-slate-400 mb-1">Case Tag / Jira</label>
          <select
            id="filter-tag"
            aria-label="Filter by Case Tag or Jira"
            value={filters.tag || ''}
            onChange={(e) => onChangeFilters({ tag: e.target.value || undefined })}
            className={`${SELECT_CLASS} font-mono`}
          >
            <option value="">All Tags</option>
            {tagOptions.map((o) => (
              <option key={o.value} value={o.value}>{o.label}</option>
            ))}
          </select>
        </div>
      </div>
    </div>
  );
}
