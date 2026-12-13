'use client';

/**
 * #############################################################################
 * # web::src::components::runs::DemoteBaselineButton.tsx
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
import { useRouter } from 'next/navigation';
import { useBaselineAlias, DEFAULT_BASELINE_ALIAS } from '@/contexts/BaselineAliasContext';

interface DemoteBaselineButtonProps {
  runId: string;
  isBaseline: boolean;
  enabled?: boolean;
  baselineAlias?: string;
}

export function DemoteBaselineButton({ runId, isBaseline, enabled = true, baselineAlias }: DemoteBaselineButtonProps) {
  const contextAlias = useBaselineAlias();
  const alias = baselineAlias || contextAlias || DEFAULT_BASELINE_ALIAS;
  const router = useRouter();
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState<string | null>(null);

  if (!isBaseline || !enabled) return null;

  const demote = async () => {
    if (!window.confirm(`Remove ${alias} status from run #${runId}?`)) return;
    setLoading(true);
    setError(null);
    try {
      const res = await fetch(`/api/runs/${runId}/baseline`, { method: 'DELETE' });
      if (!res.ok) {
        const json = await res.json().catch(() => ({}));
        throw new Error(json?.error?.message || `HTTP ${res.status}`);
      }
      router.refresh();
    } catch (err) {
      setError(err instanceof Error ? err.message : String(err));
      window.alert(err instanceof Error ? err.message : String(err));
    } finally {
      setLoading(false);
    }
  };

  return (
    <div className="flex flex-col items-end gap-1">
      <button
        type="button"
        onClick={demote}
        disabled={loading}
        className="inline-flex items-center gap-1.5 rounded-lg border border-rose-500/40 bg-rose-500/10 px-3 py-1.5 text-xs font-semibold text-rose-300 hover:bg-rose-500/20 transition-colors disabled:opacity-50"
      >
        {loading ? 'Demoting…' : 'Demote ' + alias}
      </button>
      {error && <span className="text-[10px] text-rose-300">{error}</span>}
    </div>
  );
}