/**
 * #############################################################################
 * # web::src::lib::db::queries::facets.spec.ts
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
 * # Integration tests for listFacets database query and semver-sorted versions.
 * #############################################################################
 */

import { describe, it, expect, afterAll } from 'vitest';
import { getPool, query } from '../pool';
import { compareSemverDesc } from '../../domain/semver';
import { listFacets } from './facets';

describe('facets queries', () => {
  afterAll(async () => {
    const p = getPool();
    await p.end();
  });

  it('retrieves distinct suites, systems, and workload hashes from database', async () => {
    const facets = await listFacets();
    const [countRow] = await query<Array<{ total: number }>>('SELECT COUNT(*) AS total FROM test_run');

    expect(facets.totalRuns).toBe(Number(countRow.total));
    expect(facets.totalRuns).toBeGreaterThan(0);

    // Suites
    expect(facets.suites.length).toBeGreaterThan(0);
    const sampleSuites = await query<Array<{ suite_name: string }>>(
      'SELECT DISTINCT suite_name FROM test_run LIMIT 1'
    );
    const suiteNames = facets.suites.map((s) => s.name);
    expect(suiteNames).toContain(sampleSuites[0].suite_name);
    for (const s of facets.suites) {
      expect(s.count).toBeGreaterThan(0);
    }

    // Systems
    expect(facets.systems.length).toBeGreaterThan(0);
    const sampleSystems = await query<Array<{ host_name: string }>>(
      'SELECT DISTINCT s.host_name FROM test_run r JOIN system_under_test s ON s.id = r.system_id LIMIT 1'
    );
    const hostNames = facets.systems.map((s) => s.hostName);
    expect(hostNames).toContain(sampleSystems[0].host_name);

    // DB Versions are present and sorted descending by semver
    expect(facets.dbVersions.length).toBeGreaterThan(0);
    const expectedSorted = [...facets.dbVersions].sort(compareSemverDesc);
    expect(facets.dbVersions).toEqual(expectedSorted);

    // Workload hashes
    expect(facets.workloadHashes.length).toBeGreaterThan(0);

    // Tags
    const sampleTags = await query<Array<{ test_case_tag: string }>>(
      "SELECT DISTINCT test_case_tag FROM test_run WHERE test_case_tag IS NOT NULL AND test_case_tag != '' LIMIT 1"
    );
    if (sampleTags.length > 0) {
      expect(facets.tags).toContain(sampleTags[0].test_case_tag);
    }
  });
});
