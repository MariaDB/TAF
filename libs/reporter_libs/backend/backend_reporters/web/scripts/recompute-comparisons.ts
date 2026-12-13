/**
 * #############################################################################
 * # web::scripts::recompute-comparisons.ts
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
 * # This program is distributed in the hope that it will be useful,
 * # but WITHOUT ANY WARRANTY; without even the implied warranty of
 * # MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
 * # GNU General Public License for more details.
 * #
 * # You should have received a copy of the GNU General Public License
 * # along with this program; if not, write to the Free Software
 * # Foundation, Inc., 51 Franklin St, Fifth Floor, Boston, MA 02110-1335
 * #
 * # Licensed under the GNU General Public License, version 2 or later (GPLv2+).
 * # See https://www.gnu.org/licenses/ for details.
 * #
 * # PURPOSE:
 * # Recompute the summary columns of existing test_run_comparison rows from
 * # the raw results table using the current Max Delta rule: the row with the
 * # largest ABS(change_pct), tie-broken by threads then metric_name.
 * #
 * # WHY:
 * # Comparisons written by older do_compare() versions picked the largest raw
 * # numeric diff instead. The dashboard reads these stored rows, so a stale
 * # row shows a different Max Delta than the Compare page (which recomputes
 * # from raw results). This script refreshes the stored summaries in place.
 * #
 * # USAGE:
 * #   npm run db:recompute-comparisons                 # dry run (default)
 * #   npm run db:recompute-comparisons -- --apply      # write the updates
 * #   npm run db:recompute-comparisons -- --config=/path/to/backend.conf
 * #############################################################################
 */

import mysql from 'mysql2/promise';
import { getBackendConfig } from '../src/lib/config/backendConf';
import {
  classifyChangePct,
  DEFAULT_THRESHOLDS,
  type Thresholds,
} from '../src/lib/domain/status';

interface StoredComparison {
  id: number | string;
  baseline_run_id: number | string;
  candidate_run_id: number | string;
  status: string;
  thread_of_max_change: number;
  max_change_pct: number;
  pct_warning: number | null;
  pct_fail: number | null;
  pct_gain: number | null;
}

interface DeltaRow {
  threads: number;
  metric_name: string;
  baseline_value: number;
  candidate_value: number;
  raw_diff: number;
  change_pct: number;
}

/**
 * Same pairing/averaging as do_compare() and computeComparison(): only
 * primary metrics, matched on threads/iteration/metric identity.
 */
const DELTA_SQL = `
  SELECT
    b.threads,
    b.metric_name,
    AVG(b.metric_value) AS baseline_value,
    AVG(c.metric_value) AS candidate_value,
    (AVG(c.metric_value) - AVG(b.metric_value)) AS raw_diff,
    CASE
      WHEN AVG(b.metric_value) = 0 THEN 0
      ELSE ((AVG(c.metric_value) - AVG(b.metric_value)) / AVG(b.metric_value)) * 100
    END AS change_pct
  FROM results b
  JOIN results c
    ON  c.test_run_id      = ?
    AND c.threads          = b.threads
    AND c.iteration        = b.iteration
    AND c.metric_name      = b.metric_name
    AND (c.metric_type      <=> b.metric_type)
    AND (c.metric_dimension <=> b.metric_dimension)
    AND (c.metric_unit      <=> b.metric_unit)
  WHERE b.test_run_id = ?
    AND (b.metric_type IS NULL OR b.metric_type = 'primary')
  GROUP BY b.threads, b.metric_name
  ORDER BY b.threads ASC, b.metric_name ASC;
`;

function thresholdsOf(row: StoredComparison): Thresholds {
  return {
    pctWarning: row.pct_warning !== null ? Number(row.pct_warning) : DEFAULT_THRESHOLDS.pctWarning,
    pctFail: row.pct_fail !== null ? Number(row.pct_fail) : DEFAULT_THRESHOLDS.pctFail,
    pctGain: row.pct_gain !== null ? Number(row.pct_gain) : DEFAULT_THRESHOLDS.pctGain,
  };
}

function pickMaxDelta(rows: DeltaRow[]): DeltaRow {
  // rows are ordered threads ASC, metric_name ASC, matching the app's
  // deterministic tie-break when two rows share the same ABS(change_pct).
  let maxRow = rows[0];
  let maxAbsPct = Math.abs(Number(maxRow.change_pct));
  for (let i = 1; i < rows.length; i++) {
    const cur = rows[i];
    const curAbsPct = Math.abs(Number(cur.change_pct));
    if (curAbsPct > maxAbsPct) {
      maxAbsPct = curAbsPct;
      maxRow = cur;
    }
  }
  return maxRow;
}

function fmtPct(value: number): string {
  return `${value > 0 ? '+' : ''}${value.toFixed(2)}%`;
}

async function main() {
  const apply = process.argv.includes('--apply');
  const conf = getBackendConfig();

  const connection = await mysql.createConnection({
    host: conf.host,
    port: conf.port,
    database: conf.database,
    user: conf.user,
    password: conf.password,
    connectTimeout: conf.timeoutSeconds * 1000,
    dateStrings: true,
    supportBigNumbers: true,
    bigNumberStrings: true,
    ...(conf.ssl && (conf.ssl.ca || conf.ssl.cert || conf.ssl.key)
      ? {
          ssl: {
            ca: conf.ssl.ca,
            cert: conf.ssl.cert,
            key: conf.ssl.key,
            rejectUnauthorized: true,
          },
        }
      : {}),
  });

  try {
    console.log(`[Config] Using ${conf.host}:${conf.port}/${conf.database}`);
    console.log(apply ? '[Mode] APPLY - stored rows will be updated' : '[Mode] DRY RUN - pass --apply to write');

    const [procedureRows] = await connection.query<any[]>(
      `SELECT ROUTINE_DEFINITION AS definition
         FROM information_schema.ROUTINES
        WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'do_compare';`
    );
    const definition = String(procedureRows[0]?.definition ?? '');
    if (/ORDER\s+BY\s+ABS\(raw_diff\)/i.test(definition)) {
      console.warn(
        '[Warning] The live do_compare() still orders by ABS(raw_diff). ' +
          'Re-apply create_backend.sql so future comparisons use ABS(change_pct).'
      );
    }

    const [comparisonRows] = await connection.query<any[]>(
      `SELECT
         c.id,
         c.baseline_run_id,
         c.candidate_run_id,
         c.status,
         c.thread_of_max_change,
         c.max_change_pct,
         b.pct_warning,
         b.pct_fail,
         b.pct_gain
       FROM test_run_comparison c
       JOIN test_run b ON b.id = c.baseline_run_id
       ORDER BY c.id ASC;`
    );
    const comparisons = comparisonRows as StoredComparison[];

    let changed = 0;
    let unchanged = 0;
    let skipped = 0;

    for (const comparison of comparisons) {
      const [rawDeltaRows] = await connection.query<any[]>(DELTA_SQL, [
        comparison.candidate_run_id,
        comparison.baseline_run_id,
      ]);
      const deltaRows = rawDeltaRows as DeltaRow[];

      if (deltaRows.length === 0) {
        skipped++;
        continue;
      }

      const maxRow = pickMaxDelta(deltaRows);
      const maxChangePct = Number(maxRow.change_pct);
      const next = {
        status: classifyChangePct(maxChangePct, thresholdsOf(comparison)),
        threadOfMaxChange: Number(maxRow.threads),
        maxChangePct,
        maxChangeValue: Number(maxRow.raw_diff),
        baselineValueAtMax: Number(maxRow.baseline_value),
        candidateValueAtMax: Number(maxRow.candidate_value),
      };

      const isDifferent =
        comparison.status !== next.status ||
        Number(comparison.thread_of_max_change) !== next.threadOfMaxChange ||
        Math.abs(Number(comparison.max_change_pct) - next.maxChangePct) > 1e-9;

      if (!isDifferent) {
        unchanged++;
        continue;
      }

      changed++;
      console.log(
        `#${comparison.id} (baseline ${comparison.baseline_run_id} -> candidate ${comparison.candidate_run_id}): ` +
          `${comparison.status} ${fmtPct(Number(comparison.max_change_pct))}@${comparison.thread_of_max_change}t ` +
          `=> ${next.status} ${fmtPct(next.maxChangePct)}@${next.threadOfMaxChange}t`
      );

      if (apply) {
        await connection.query(
          `UPDATE test_run_comparison
              SET status = ?,
                  thread_of_max_change = ?,
                  max_change_pct = ?,
                  max_change_value = ?,
                  baseline_value_at_max = ?,
                  candidate_value_at_max = ?
            WHERE id = ?;`,
          [
            next.status,
            next.threadOfMaxChange,
            next.maxChangePct,
            next.maxChangeValue,
            next.baselineValueAtMax,
            next.candidateValueAtMax,
            comparison.id,
          ]
        );
      }
    }

    console.log(
      `\nChecked ${comparisons.length} comparisons: ${changed} need updating, ` +
        `${unchanged} already correct, ${skipped} skipped (no matching results).` +
        (apply ? ` Updated ${changed}.` : ' Re-run with --apply to write the updates.')
    );
  } finally {
    await connection.end();
  }
}

main().catch((err) => {
  console.error('[Error] Recomputing comparisons failed:', err);
  process.exitCode = 1;
});
