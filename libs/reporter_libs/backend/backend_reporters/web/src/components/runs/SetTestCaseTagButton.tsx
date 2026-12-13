'use client';

/**
 * #############################################################################
 * # web::src::components::runs::SetTestCaseTagButton.tsx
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

interface SetTestCaseTagButtonProps {
  runId: string;
  currentTag?: string | null;
}

export function SetTestCaseTagButton({ runId, currentTag }: SetTestCaseTagButtonProps) {
  const router = useRouter();
  const [open, setOpen] = useState(false);
  const [tag, setTag] = useState(currentTag ?? '');
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const openModal = () => {
    setTag(currentTag ?? '');
    setError(null);
    setOpen(true);
  };

  const submit = async (e: React.FormEvent) => {
    e.preventDefault();
    const trimmed = tag.trim();
    if (trimmed.length > 255) return;

    setLoading(true);
    setError(null);
    try {
      const res = await fetch(`/api/runs/${runId}/tag`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ tag: trimmed }),
      });
      if (!res.ok) {
        const json = await res.json().catch(() => ({}));
        throw new Error(json?.error?.message || `HTTP ${res.status}`);
      }
      setOpen(false);
      router.refresh();
    } catch (err) {
      setError(err instanceof Error ? err.message : String(err));
    } finally {
      setLoading(false);
    }
  };

  return (
    <>
      <button
        type="button"
        onClick={openModal}
        className="inline-flex items-center gap-1.5 rounded-lg border border-blue-500/40 bg-blue-500/10 px-3 py-1.5 text-xs font-semibold text-blue-300 hover:bg-blue-500/20 transition-colors"
      >
        Set Test Case Tag
      </button>

      {open && (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/60 p-4">
          <form
            onSubmit={submit}
            className="w-full max-w-md rounded-xl border border-slate-700 bg-slate-900 p-5 shadow-2xl"
          >
            <h3 className="text-base font-bold text-white">Set Test Case Tag for Run #{runId}</h3>
            <p className="mt-1 text-xs text-slate-400">
              Set or replace the <code className="text-slate-300">test_case_tag</code> for this test run.
            </p>

            <div className="mt-4">
              <label className="block text-[11px] font-semibold text-slate-400 mb-1">
                Test Case Tag (leave empty to remove, max 255 chars)
              </label>
              <input
                type="text"
                value={tag}
                onChange={(e) => setTag(e.target.value)}
                maxLength={255}
                autoFocus
                className="w-full rounded-lg border border-slate-700 bg-slate-950 px-3 py-2 text-xs text-slate-100 focus:border-blue-500 focus:outline-none"
                placeholder="e.g. MDEV-12345_SINGLE_SOCKET"
              />
            </div>

            {error && (
              <div className="mt-3 rounded-lg border border-rose-500/40 bg-rose-500/10 px-3 py-2 text-xs text-rose-300">
                {error}
              </div>
            )}

            <div className="mt-4 flex justify-end gap-2">
              <button
                type="button"
                onClick={() => setOpen(false)}
                className="rounded-lg px-3 py-1.5 text-xs font-medium text-slate-400 hover:bg-slate-800 hover:text-slate-200"
              >
                Cancel
              </button>
              <button
                type="submit"
                disabled={loading || tag.trim().length > 255}
                className="rounded-lg bg-blue-600 px-3 py-1.5 text-xs font-semibold text-white hover:bg-blue-500 disabled:opacity-50"
              >
                {loading ? 'Saving…' : tag.trim().length === 0 ? 'Remove Tag' : 'Save Tag'}
              </button>
            </div>
          </form>
        </div>
      )}
    </>
  );
}
