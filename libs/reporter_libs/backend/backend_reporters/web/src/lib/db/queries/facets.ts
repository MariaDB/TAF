/**
 * #############################################################################
 * # web::src::lib::db::queries::facets.ts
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
 * # Read-only queries retrieving distinct facet values (suites, database versions,
 * # systems, workload hashes, tags) with numeric semver sorting for UI filters.
 * # Facets can be scoped to a time window so dashboard dropdowns only offer
 * # values that exist within the selected Time Window.
 * #
 * # ARCHITECTURAL ROLE:
 * # Query layer feeding GET /api/facets and the Run Browser FilterBar component.
 * #############################################################################
 */

import { query } from '../pool';
import { sortVersionsDesc } from '../../domain/semver';
import type { RunFacets, SystemFacet, WorkloadHashFacet } from '../../domain/types';

export interface FacetQueryOptions {
  /**
   * Restrict facet values to runs within the last N days, matching the
   * dashboard Time Window. `0`/`undefined` means all history.
   */
  days?: number;
}

export async function listFacets(options: FacetQueryOptions = {}): Promise<RunFacets> {
  const days = options.days ?? 0;
  const hasWindow = days > 0;
  const params = hasWindow ? [days] : [];
  const timeWhere = hasWindow ? 'WHERE r.test_timestamp >= NOW() - INTERVAL ? DAY' : '';
  const timeAnd = hasWindow ? 'AND r.test_timestamp >= NOW() - INTERVAL ? DAY' : '';

  const [
    suiteRows,
    makerRows,
    versionRows,
    systemRows,
    workloadRows,
    tagRows,
    testTypeRows,
    totalCountRows,
  ] = await Promise.all([
    query<Array<{ name: string; count: number }>>(
      `SELECT r.suite_name AS name, COUNT(*) AS count
       FROM test_run r
       ${timeWhere}
       GROUP BY r.suite_name
       ORDER BY count DESC, r.suite_name ASC`,
      params
    ),
    query<Array<{ db_maker: string }>>(
      `SELECT DISTINCT r.db_maker
       FROM test_run r
       WHERE r.db_maker IS NOT NULL AND r.db_maker != ''
       ${timeAnd}
       ORDER BY r.db_maker ASC`,
      params
    ),
    query<Array<{ db_version: string }>>(
      `SELECT DISTINCT r.db_version
       FROM test_run r
       WHERE r.db_version IS NOT NULL AND r.db_version != ''
       ${timeAnd}`,
      params
    ),
    query<any[]>(
      `SELECT
         s.id,
         s.host_name AS hostName,
         s.cpu_model AS cpuModel,
         s.os_arch AS architecture,
         s.ram_gb AS totalRamGb,
         COUNT(r.id) AS runCount
       FROM system_under_test s
       LEFT JOIN test_run r ON r.system_id = s.id
       ${timeWhere}
       GROUP BY s.id, s.host_name, s.cpu_model, s.os_arch, s.ram_gb
       ORDER BY runCount DESC, s.host_name ASC`,
      params
    ),
    query<any[]>(
      `SELECT
         r.workload_hash AS workloadHash,
         r.suite_name AS suiteName,
         COUNT(*) AS runCount
       FROM test_run r
       WHERE r.workload_hash IS NOT NULL AND r.workload_hash != ''
       ${timeAnd}
       GROUP BY r.workload_hash, r.suite_name
       ORDER BY runCount DESC`,
      params
    ),
    query<Array<{ tag: string }>>(
      `SELECT DISTINCT r.test_case_tag AS tag
       FROM test_run r
       WHERE r.test_case_tag IS NOT NULL AND r.test_case_tag != ''
       ${timeAnd}
       ORDER BY tag ASC`,
      params
    ),
    query<Array<{ testType: string }>>(
      `SELECT DISTINCT r.test_type AS testType
       FROM test_run r
       WHERE r.test_type IS NOT NULL AND r.test_type != ''
       ${timeAnd}
       ORDER BY testType ASC`,
      params
    ),
    query<Array<{ total: number }>>(
      `SELECT COUNT(*) AS total FROM test_run r ${timeWhere}`,
      params
    ),
  ]);

  const rawVersions = versionRows.map((r) => r.db_version);
  const sortedVersions = sortVersionsDesc(rawVersions);

  const systems: SystemFacet[] = systemRows.map((s) => ({
    id: String(s.id),
    hostName: s.hostName || 'unknown',
    cpuModel: s.cpuModel || 'unknown',
    architecture: s.architecture || 'x86_64',
    totalRamGb: Number(s.totalRamGb) || 0,
    runCount: Number(s.runCount) || 0,
  }));

  const workloadHashes: WorkloadHashFacet[] = workloadRows.map((w) => ({
    workloadHash: w.workloadHash,
    suiteName: w.suiteName,
    runCount: Number(w.runCount) || 0,
  }));

  return {
    suites: suiteRows.map((s) => ({ name: s.name, count: Number(s.count) })),
    dbMakers: makerRows.map((m) => m.db_maker),
    dbVersions: sortedVersions,
    systems,
    workloadHashes,
    tags: tagRows.map((t) => t.tag),
    testTypes: testTypeRows.map((t) => t.testType),
    totalRuns: Number(totalCountRows[0]?.total || 0),
  };
}
