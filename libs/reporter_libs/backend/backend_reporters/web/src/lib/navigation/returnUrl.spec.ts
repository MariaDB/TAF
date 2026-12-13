/**
 * #############################################################################
 * # web::src::lib::navigation::returnUrl.spec.ts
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
 * # Unit tests for dashboard/compare URL construction and return-path validation.
 * #############################################################################
 */

import { describe, it, expect } from 'vitest';
import {
  buildCompareHref,
  buildDashboardUrl,
  isDashboardPath,
  isSafeReturnPath,
} from './returnUrl';

describe('returnUrl navigation helpers', () => {
  it('buildDashboardUrl preserves time window (including 0 for All Time) and all filters', () => {
    expect(buildDashboardUrl(2, {})).toBe('/dashboard?days=2');
    expect(buildDashboardUrl(0, { suite: 'sysbench' })).toBe('/dashboard?days=0&suite=sysbench');

    const fullUrl = buildDashboardUrl(14, {
      suite: 'hammerdb-tpcc',
      host: 'benchmark-epyc01',
      dbVersion: '11.8.1',
      workloadHash: 'abc123',
      tag: 'MDEV-39497',
      severity: 'regressed',
    });

    const parsed = new URL(fullUrl, 'http://localhost');
    expect(parsed.pathname).toBe('/dashboard');
    expect(parsed.searchParams.get('days')).toBe('14');
    expect(parsed.searchParams.get('suite')).toBe('hammerdb-tpcc');
    expect(parsed.searchParams.get('host')).toBe('benchmark-epyc01');
    expect(parsed.searchParams.get('version')).toBe('11.8.1');
    expect(parsed.searchParams.get('hash')).toBe('abc123');
    expect(parsed.searchParams.get('tag')).toBe('MDEV-39497');
    expect(parsed.searchParams.get('severity')).toBe('regressed');
  });

  it('buildCompareHref encodes safe from return URL and rejects unsafe ones', () => {
    const href = buildCompareHref('101', '102', {
      from: '/dashboard?days=7&suite=hammerdb-tpcc',
    });
    const parsed = new URL(href, 'http://localhost');
    expect(parsed.pathname).toBe('/compare');
    expect(parsed.searchParams.get('baseline')).toBe('101');
    expect(parsed.searchParams.get('candidate')).toBe('102');
    expect(parsed.searchParams.get('from')).toBe('/dashboard?days=7&suite=hammerdb-tpcc');

    const unsafe = buildCompareHref('101', '102', { from: 'https://evil.example/phish' });
    expect(new URL(unsafe, 'http://localhost').searchParams.get('from')).toBeNull();
  });

  it('isSafeReturnPath rejects protocol-relative, external, and /compare URLs', () => {
    expect(isSafeReturnPath('/dashboard?days=7')).toBe(true);
    expect(isSafeReturnPath('/?suite=tpcc')).toBe(true);
    expect(isSafeReturnPath('//evil.com')).toBe(false);
    expect(isSafeReturnPath('https://evil.com')).toBe(false);
    expect(isSafeReturnPath('/compare?baseline=1&candidate=2')).toBe(false);
    expect(isSafeReturnPath(undefined)).toBe(false);
  });

  it('isDashboardPath matches /dashboard and /dashboard?... only', () => {
    expect(isDashboardPath('/dashboard')).toBe(true);
    expect(isDashboardPath('/dashboard?days=7&suite=tpcc')).toBe(true);
    expect(isDashboardPath('/')).toBe(false);
    expect(isDashboardPath('/?suite=dashboard')).toBe(false);
    expect(isDashboardPath('/runs/101')).toBe(false);
  });
});
