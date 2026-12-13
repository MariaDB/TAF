/**
 * #############################################################################
 * # web::src::components::runs::FilterBar.tsx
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
 * # Filter bar component for the Run Browser. Ingests dynamic facets (suites,
 * # versions, systems, workload hashes, tags) and binds cleanly to URL searchParams.
 * #############################################################################
 */

'use client';

import React, { useState, useTransition, useEffect } from 'react';
import { useRouter, useSearchParams, usePathname } from 'next/navigation';
import { SearchIcon, FilterIcon, CloseIcon } from '../ui/icons';
import type { RunFacets } from '@/lib/domain/types';
import { useBaselineAlias, DEFAULT_BASELINE_ALIAS } from '@/contexts/BaselineAliasContext';

interface FilterBarProps {
  facets: RunFacets;
  baselineAlias?: string;
}


const RECENT_SEARCH_KEYS = [
  'taf-recent-searches',
  'taf.recentSearches',
  'taf_recent_searches',
  'recentSearches',
  'taf.runs.recentSearches',
  'taf.runs.recent-searches',
];

function isRecentSearchKey(key: string): boolean {
  return /search|recent/i.test(key);
}

function parseRecentSearches(raw: string | null): string[] {
  if (!raw) return [];
  const trimmed = raw.trim();
  if (!trimmed) return [];
  if (trimmed.startsWith('[')) {
    try {
      const parsed = JSON.parse(trimmed);
      if (Array.isArray(parsed)) {
        return parsed.filter((v) => typeof v === 'string' && v.trim() !== '').map((v) => v.trim());
      }
    } catch {
      /* fall through */
    }
  }
  // Support comma/newline separated or single value
  return trimmed
    .split(/[\n,]/)
    .map((v) => v.trim())
    .filter(Boolean);
}

function loadRecentSearches(): string[] {
  if (typeof window === 'undefined') return [];
  const collected: string[] = [];
  const seen = new Set<string>();
  const storages: Storage[] = [];
  try { storages.push(localStorage); } catch { /* ignore */ }
  try { storages.push(sessionStorage); } catch { /* ignore */ }
  const consider = (raw: string | null) => {
    for (const term of parseRecentSearches(raw)) {
      if (!seen.has(term)) {
        seen.add(term);
        collected.push(term);
      }
    }
  };
  for (const storage of storages) {
    for (const key of RECENT_SEARCH_KEYS) {
      try { consider(storage.getItem(key)); } catch { /* ignore */ }
    }
    try {
      for (let i = 0; i < storage.length; i++) {
        const key = storage.key(i);
        if (key && isRecentSearchKey(key)) {
          consider(storage.getItem(key));
        }
      }
    } catch {
      /* ignore */
    }
  }
  return collected.slice(0, 10);
}

function persistRecentSearches(terms: string[]): void {
  if (typeof window === 'undefined') return;
  const payload = JSON.stringify(terms);
  const storages: Storage[] = [];
  try { storages.push(localStorage); } catch { /* ignore */ }
  try { storages.push(sessionStorage); } catch { /* ignore */ }
  for (const storage of storages) {
    for (const key of RECENT_SEARCH_KEYS) {
      try { storage.setItem(key, payload); } catch { /* ignore */ }
    }
  }
}

export function FilterBar({ facets, baselineAlias }: FilterBarProps) {
  const contextAlias = useBaselineAlias();
  const alias = baselineAlias || contextAlias || DEFAULT_BASELINE_ALIAS;
  const router = useRouter();
  const pathname = usePathname();
  const searchParams = useSearchParams();
  const [isPending, startTransition] = useTransition();

  const currentSuite = searchParams.get('suite') || '';
  const currentHost = searchParams.get('host') || '';
  const currentVersion = searchParams.get('dbVersion') || '';
  const currentWorkload = searchParams.get('workloadHash') || '';
  const currentTag = searchParams.get('tag') || '';
  const currentTestType = searchParams.get('testType') || searchParams.get('test_type') || '';
  const currentDays = searchParams.get('days') || '';
  const currentBaseline = searchParams.get('baseline') || '';
  const currentSearch = searchParams.get('search') || '';
  const currentIncludeComments = searchParams.get('includeComments') === 'true' || searchParams.get('includeComments') === '1';

  const [searchInput, setSearchInput] = useState(currentSearch);

  const [recentSearches, setRecentSearches] = useState<string[]>([]);

  useEffect(() => {
    setRecentSearches(loadRecentSearches());
  }, []);

  const addRecentSearch = (term: string) => {
    const trimmed = term.trim();
    if (!trimmed) return;
    setRecentSearches((prev) => {
      const next = [trimmed, ...prev.filter((t) => t !== trimmed)].slice(0, 10);
      persistRecentSearches(next);
      return next;
    });
  };

  // Retain the current Run Browser URL so "Back to Run Browser" can restore filters.
  useEffect(() => {
    if (typeof window === 'undefined') return;
    try {
      const url = window.location.pathname + window.location.search;
      sessionStorage.setItem('taf.runs.lastBrowserUrl', url);
      localStorage.setItem('taf.runs.lastBrowserUrl', url);
    } catch {
      /* ignore */
    }
  }, [searchParams]);

  const activeFilterCount = [
    currentSuite,
    currentHost,
    currentVersion,
    currentWorkload,
    currentTag,
    currentTestType,
    currentDays,
    currentBaseline,
    currentSearch,
    currentIncludeComments ? '1' : '',
  ].filter(Boolean).length;

  const updateParam = (key: string, value: string) => {
    const params = new URLSearchParams(searchParams.toString());
    // Clear cursor whenever filters change to start at page 1
    params.delete('cursor');

    if (value && value.trim() !== '') {
      params.set(key, value.trim());
    } else {
      params.delete(key);
    }

    startTransition(() => {
      router.push(`${pathname}?${params.toString()}`);
    });
  };

  const clearAllFilters = () => {
    setSearchInput('');
    startTransition(() => {
      router.push(pathname);
    });
  };

  const handleSearchSubmit = (e: React.FormEvent) => {
    e.preventDefault();
    addRecentSearch(searchInput);
    updateParam('search', searchInput);
  };

  const handleRecentSearchSelect = (value: string) => {
    if (!value) return;
    setSearchInput(value);
    addRecentSearch(value);
    updateParam('search', value);
  };

  return (
    <div className="space-y-3 rounded-xl border border-slate-800 bg-slate-900/60 p-4 backdrop-blur shadow-lg">
      <div className="flex flex-col lg:flex-row items-stretch lg:items-center justify-between gap-3">
        {/* Search input */}
        <form onSubmit={handleSearchSubmit} className="relative flex-1">
          <SearchIcon className="absolute left-3 top-1/2 -translate-y-1/2 w-4 h-4 text-slate-400" />
          <input
            type="text"
            value={searchInput}
            onChange={(e) => setSearchInput(e.target.value)}
            onBlur={() => {
              addRecentSearch(searchInput);
              updateParam('search', searchInput);
            }}
            placeholder="Search runs by test name, tag, or notes..."
            aria-label="Search runs by test name, tag, or notes"
            list="recent-searches"
            className="w-full rounded-lg border border-slate-800 bg-slate-950/80 py-2 pl-9 pr-8 text-sm text-slate-100 placeholder-slate-500 focus:border-blue-500 focus:outline-none focus:ring-1 focus:ring-blue-500 transition-colors"
          />
          {searchInput && (
            <button
              type="button"
              onClick={() => {
                setSearchInput('');
                updateParam('search', '');
              }}
              className="absolute right-2.5 top-1/2 -translate-y-1/2 text-slate-500 hover:text-slate-300"
              aria-label="Clear search text"
            >
              <CloseIcon className="w-3.5 h-3.5" />
            </button>
          )}
          <datalist id="recent-searches">
            {recentSearches.map((term, idx) => (
              <option key={`${term}-${idx}`} value={term} />
            ))}
          </datalist>
        </form>
        {recentSearches.length > 0 && (
          <select
            aria-label="Recent searches"
            value=""
            onChange={(e) => handleRecentSearchSelect(e.target.value)}
            className="rounded-lg border border-slate-800 bg-slate-950/80 py-2 pl-3 pr-8 text-sm text-slate-100 focus:border-blue-500 focus:outline-none focus:ring-1 focus:ring-blue-500 transition-colors"
          >
            <option value="">Recent searches…</option>
            {recentSearches.map((term, idx) => (
              <option key={`${term}-${idx}`} value={term}>
                {term}
              </option>
            ))}
          </select>
        )}

        {/* Include notes/comments in search (disabled by default) */}
        <label className="flex items-center gap-2 text-xs text-slate-400 whitespace-nowrap">
          <input
            type="checkbox"
            checked={currentIncludeComments}
            onChange={(e) => updateParam('includeComments', e.target.checked ? 'true' : '')}
            className="h-3.5 w-3.5 rounded border-slate-700 bg-slate-950 text-blue-500 focus:ring-blue-500"
            aria-label="Include notes and comments in search"
          />
          Include notes/comments
        </label>

        {/* Filter count & Reset CTA */}
        <div className="flex items-center gap-2 self-end lg:self-center">
          {activeFilterCount > 0 && (
            <div className="flex items-center gap-2">
              <span className="inline-flex items-center rounded-full bg-blue-950 px-2.5 py-0.5 text-xs font-medium text-blue-300 border border-blue-800/60">
                {activeFilterCount} active filter{activeFilterCount > 1 ? 's' : ''}
              </span>
              <button
                type="button"
                onClick={clearAllFilters}
                className="flex items-center gap-1 text-xs text-slate-400 hover:text-rose-400 transition-colors"
              >
                <CloseIcon className="w-3.5 h-3.5" />
                Reset
              </button>
            </div>
          )}
          {isPending && (
            <span className="text-xs text-blue-400 animate-pulse font-mono">
              Loading...
            </span>
          )}
        </div>
      </div>

      {/* Dropdown Filters Grid */}
      <div className="grid grid-cols-2 sm:grid-cols-3 md:grid-cols-4 lg:grid-cols-8 gap-2 pt-2 border-t border-slate-800/80">
        {/* 1. Test Suite */}
        <div>
          <label htmlFor="filter-suite-select" className="block text-[11px] font-medium text-slate-400 mb-1">Suite</label>
          <select
            id="filter-suite-select"
            aria-label="Filter by Test Suite"
            value={currentSuite}
            onChange={(e) => updateParam('suite', e.target.value)}
            className="w-full rounded-md border border-slate-800 bg-slate-950 py-1.5 px-2 text-xs text-slate-200 focus:border-blue-500 focus:outline-none focus:ring-1 focus:ring-blue-500"
          >
            <option value="">All Suites</option>
            {facets.suites.map((s) => (
              <option key={s.name} value={s.name}>
                {s.name} ({s.count})
              </option>
            ))}
          </select>
        </div>

        {/* 2. System / Host */}
        <div>
          <label htmlFor="filter-system-select" className="block text-[11px] font-medium text-slate-400 mb-1">Host / System</label>
          <select
            id="filter-system-select"
            aria-label="Filter by Host or System"
            value={currentHost}
            onChange={(e) => updateParam('host', e.target.value)}
            className="w-full rounded-md border border-slate-800 bg-slate-950 py-1.5 px-2 text-xs text-slate-200 focus:border-blue-500 focus:outline-none focus:ring-1 focus:ring-blue-500"
          >
            <option value="">All Systems</option>
            {facets.systems.map((s) => (
              <option key={s.id} value={s.hostName}>
                {s.hostName} ({s.cpuModel.split(' ')[0]})
              </option>
            ))}
          </select>
        </div>

        {/* 3. DB Version */}
        <div>
          <label htmlFor="filter-version-select" className="block text-[11px] font-medium text-slate-400 mb-1">DB Version</label>
          <select
            id="filter-version-select"
            aria-label="Filter by Database Version"
            value={currentVersion}
            onChange={(e) => updateParam('dbVersion', e.target.value)}
            className="w-full rounded-md border border-slate-800 bg-slate-950 py-1.5 px-2 text-xs text-slate-200 focus:border-blue-500 focus:outline-none focus:ring-1 focus:ring-blue-500"
          >
            <option value="">All Versions</option>
            {facets.dbVersions.map((v) => (
              <option key={v} value={v}>
                {v}
              </option>
            ))}
          </select>
        </div>

        {/* 4. Time Window */}
        <div>
          <label htmlFor="filter-days-select" className="block text-[11px] font-medium text-slate-400 mb-1">Time Window</label>
          <select
            id="filter-days-select"
            aria-label="Filter by Time Window"
            value={currentDays}
            onChange={(e) => updateParam('days', e.target.value)}
            className="w-full rounded-md border border-slate-800 bg-slate-950 py-1.5 px-2 text-xs text-slate-200 focus:border-blue-500 focus:outline-none focus:ring-1 focus:ring-blue-500"
          >
            <option value="">All Time</option>
            <option value="1">Last 24 Hours</option>
            <option value="2">Last 2 Days</option>
            <option value="7">Last 7 Days</option>
            <option value="14">Last 14 Days</option>
            <option value="30">Last 30 Days</option>
          </select>
        </div>

        {/* 5. Baseline Filter */}
        <div>
          <label htmlFor="filter-baseline-select" className="block text-[11px] font-medium text-slate-400 mb-1">{alias} Role</label>
          <select
            id="filter-baseline-select"
            aria-label="Filter by Baseline Role"
            value={currentBaseline}
            onChange={(e) => updateParam('baseline', e.target.value)}
            className="w-full rounded-md border border-slate-800 bg-slate-950 py-1.5 px-2 text-xs text-slate-200 focus:border-blue-500 focus:outline-none focus:ring-1 focus:ring-blue-500"
          >
            <option value="">All Runs</option>
            <option value="true">{alias}s Only</option>
            <option value="false">Candidates Only</option>
          </select>
        </div>

        {/* 6. Tag */}
        <div>
          <label htmlFor="filter-tag-select" className="block text-[11px] font-medium text-slate-400 mb-1">Tag</label>
          <select
            id="filter-tag-select"
            aria-label="Filter by Test Case Tag"
            value={currentTag}
            onChange={(e) => updateParam('tag', e.target.value)}
            className="w-full rounded-md border border-slate-800 bg-slate-950 py-1.5 px-2 text-xs text-slate-200 focus:border-blue-500 focus:outline-none focus:ring-1 focus:ring-blue-500"
          >
            <option value="">All Tags</option>
            {facets.tags.map((t) => (
              <option key={t} value={t}>
                {t}
              </option>
            ))}
          </select>
        </div>

        {/* 7. Test Type */}
        <div>
          <label htmlFor="filter-test-type-select" className="block text-[11px] font-medium text-slate-400 mb-1">Test Type</label>
          <select
            id="filter-test-type-select"
            aria-label="Filter by Test Type"
            value={currentTestType}
            onChange={(e) => updateParam('testType', e.target.value)}
            className="w-full rounded-md border border-slate-800 bg-slate-950 py-1.5 px-2 text-xs text-slate-200 focus:border-blue-500 focus:outline-none focus:ring-1 focus:ring-blue-500"
          >
            <option value="">All Test Types</option>
            {facets.testTypes.map((t) => (
              <option key={t} value={t}>
                {t}
              </option>
            ))}
          </select>
        </div>

        {/* 8. Workload Hash */}
        <div>
          <label htmlFor="filter-hash-select" className="block text-[11px] font-medium text-slate-400 mb-1">Workload</label>
          <select
            id="filter-hash-select"
            aria-label="Filter by Workload Hash"
            value={currentWorkload}
            onChange={(e) => updateParam('workloadHash', e.target.value)}
            className="w-full rounded-md border border-slate-800 bg-slate-950 py-1.5 px-2 text-xs text-slate-200 focus:border-blue-500 focus:outline-none focus:ring-1 focus:ring-blue-500"
          >
            <option value="">All Hashes</option>
            {facets.workloadHashes.map((w) => (
              <option key={w.workloadHash} value={w.workloadHash}>
                {w.workloadHash.slice(0, 10)}... ({w.suiteName})
              </option>
            ))}
          </select>
        </div>
      </div>
    </div>
  );
}
