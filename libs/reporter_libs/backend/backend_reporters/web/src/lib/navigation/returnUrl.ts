/**
 * #############################################################################
 * # web::src::lib::navigation::returnUrl.ts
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
 * # Shared URL builders and safe return-path validators so drill-down navigation
 * # into Compare view preserves the originating Dashboard path and active filters.
 * #############################################################################
 */

import type { DashboardFilters } from '@/lib/domain/types';

/**
 * Build a /dashboard URL preserving the active time window and all composable filters.
 */
export function buildDashboardUrl(days: number, filters: DashboardFilters): string {
  const params = new URLSearchParams();
  if (typeof days === 'number' && !Number.isNaN(days) && days >= 0) {
    params.set('days', String(days));
  }
  if (filters.suite) params.set('suite', filters.suite);
  if (filters.host) params.set('host', filters.host);
  if (filters.dbVersion) params.set('version', filters.dbVersion);
  if (filters.workloadHash) params.set('hash', filters.workloadHash);
  if (filters.tag) params.set('tag', filters.tag);
  if (filters.severity) params.set('severity', filters.severity);

  const queryStr = params.toString();
  return queryStr ? `/dashboard?${queryStr}` : '/dashboard';
}

/**
 * Build a /compare URL with optional force flag and safe return destination.
 */
export function buildCompareHref(
  baselineId: string,
  candidateId: string,
  options?: { from?: string; force?: boolean }
): string {
  const params = new URLSearchParams();
  params.set('baseline', baselineId);
  params.set('candidate', candidateId);
  if (options?.force) {
    params.set('force', 'true');
  }
  if (options?.from && isSafeReturnPath(options.from)) {
    params.set('from', options.from);
  }
  return `/compare?${params.toString()}`;
}

/**
 * Validate that a return path is a safe, same-origin relative path not pointing
 * back into /compare (or any caller-specified excluded prefix).
 */
export function isSafeReturnPath(
  value: unknown,
  excludePrefixes: string[] = ['/compare']
): value is string {
  if (typeof value !== 'string') return false;
  if (!value.startsWith('/') || value.startsWith('//')) return false;
  return !excludePrefixes.some(
    (prefix) => value === prefix || value.startsWith(`${prefix}?`) || value.startsWith(`${prefix}/`)
  );
}

/**
 * Return true when a return path targets the Automated Results Dashboard.
 */
export function isDashboardPath(href: string): boolean {
  return href === '/dashboard' || href.startsWith('/dashboard?') || href.startsWith('/dashboard/');
}
