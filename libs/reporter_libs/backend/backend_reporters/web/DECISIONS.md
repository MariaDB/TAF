<!--
#############################################################################
# web::DECISIONS.md
#
# Created: October 2026
# Last Modified: October 2026
#
# This file is part of the Test Automation Framework (TAF).
# Copyright (c) 2025-2026 MariaDB Foundation, Jonathan "jeb" Miller and Gerardo Fontes
#
# This program is free software; you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation; version 2 or later of the License.
#
# This program is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
# GNU General Public License for more details.
#
# You should have received a copy of the GNU General Public License
# along with this program; if not, write to the Free Software
# Foundation, Inc., 51 Franklin St, Fifth Floor, Boston, MA 02110-1335
#
# Licensed under the GNU General Public License, version 2 or later (GPLv2+).
# See https://www.gnu.org/licenses/ for details.
#
# PURPOSE:
# Architectural Decision Record (ADR) capturing foundation alignment, design
# constraints, and maintainer direction for the TAF Web Frontend.
#############################################################################
-->

# TAF Web Frontend — Architectural Decisions Record (ADR)

This document records the foundational decisions agreed upon with the TAF maintainer (Jonathan "jeb" Miller, MariaDB Foundation). Every design choice here reflects maintainer guidance.

---

## 1. Designated Location & Zero Perl Impact

- **Decision:** The web frontend lives exclusively at `libs/reporter_libs/backend/backend_reporters/web/`.
- **Date:** October 2026
- **Rationale:**
  TAF's core guarantee is that the Perl test harness requires no runtime to install, no virtual environments to manage, and has zero dependency chain. Quarantining all web application code inside `libs/reporter_libs/backend/backend_reporters/web/` ensures:
  1. The Perl framework never gains a single Node.js dependency.
  2. If the `web/` directory is deleted or absent, `taf.pl` and all test suites continue to run without error.
  3. No existing Perl (`.pm`, `.pl`), properties (`.properties`), or shell script files are modified.

---

## 2. Standalone, Moveable & Zero Docker Dependency

- **Decision:** The web frontend is a standalone Node.js application and must not depend on Docker.
- **Date:** October 2026
- **Rationale:**
  The frontend must be able to run in diverse execution environments: local laptops, dedicated database servers, remote sponsor hardware, or headless CI runners.
  - The entire `web/` directory is self-contained and moveable (it can be copied anywhere without assuming fixed parent directory paths).
  - Docker is treated strictly as an optional developer convenience for running a local test database (`taf-db`), never as a deployment or runtime prerequisite.

---

## 3. Native `backend.conf` Integration

- **Decision:** The frontend reads connection information from TAF's standard `backend.conf` file via `--config` CLI argument or `TAF_BACKEND_CONF` environment variable.
- **Date:** October 2026
- **Rationale:**
  TAF already defines database connection details, credentials, SSL paths (`backend_db_ssl_ca`, `_cert`, `_key`), timeouts, and retries in `backend.conf`. The frontend must not require hardcoded credentials or separate configuration formats.
  - Usage: `node server.js --config=/path/to/backend.conf` or `export TAF_BACKEND_CONF=/path/to/backend.conf`.
  - Fallback: Defaults to local standard development ports if no configuration is provided.

---

## 4. Read-Only-Core + Minimal Opt-In Curation Writes

- **Decision:** All reads use `SELECT`; benchmark data is read-only **except** a small set of explicit, user-initiated curation actions; no DDL; no `insert_*`; nothing hidden.
- **Date:** October 2026 (revised: writes added for baseline/tag/triage)
- **Rationale:**
  Reading can never corrupt benchmark data. The original "strictly read-only" posture was relaxed in a controlled way as the UI added triage and curation; every write is narrow, parameterized, and auditable:
  - `POST /api/runs/[id]/baseline` → `CALL set_baseline_with_comment` (`is_baseline=1`, `baseline_notes`, `baseline_set_at=NOW()`; non-empty audit comment; does not clear other baselines);
  - `DELETE /api/runs/[id]/baseline` → `UPDATE test_run SET is_baseline=FALSE, baseline_notes=NULL, baseline_set_at=NULL`;
  - `POST /api/runs/[id]/tag` → `CALL SetTestCaseTag` (`test_case_tag`, ≤255);
  - `POST /api/dashboard/triage` → `INSERT INTO comparison_triage` (only table inserted into; latest entry per comparison).
  - Promote/demote baseline can be disabled with `TAF_ALLOW_BASELINE_PROMOTION=0`. A **strictly read-only** deployment remains possible via DB grants (`SELECT` only) or by locking down the above. The header's **"Read-Only"** badge is a UI hint, not an enforcement boundary.

---

## 5. Exact `do_compare()` Parity

- **Decision:** The frontend must reproduce the exact comparison mathematics and classification defined in `create_backend.sql` (`CREATE PROCEDURE do_compare`).
- **Date:** October 2026
- **Rationale:**
  A web frontend that presents different comparison conclusions than the database itself would confuse performance engineers.
  - **Threshold Source:** Thresholds (`pct_warning`, `pct_fail`, `pct_gain`) must be read from the **baseline** run, not the candidate.
  - **Status Classification:** 6 states (`PAR`, `PAR-`, `PAR+`, `WARNING`, `REGRESSED`, `GAIN`).
  - **Max Change Selection:** Selected by largest **absolute percentage change** (`ORDER BY ABS(change_pct) DESC`), deterministic tie-break `threads`, then `metric_name`, matching TAF's SQL `do_compare`.
  - **Metric Type Filtering:** Only `metric_type IS NULL` or `metric_type = 'primary'` are compared (additional metrics are excluded from comparison).
  - **Workload Hash Guard:** Comparing runs with differing `workload_hash` values represents incomparable workloads; the frontend must guard against this and display an explicit warning.

---

## 6. Coexistence with Existing Reporters

- **Decision:** The web frontend complements, rather than replaces, existing TAF report generators.
- **Date:** October 2026
- **Rationale:**
  TAF already includes `json.pm`, `csv.pm`, `text.pm`, and static HTML reporters (`chart_and_tables_html.pm`). The web frontend provides a dynamic, interactive dashboard over the database without altering or deprecating existing report outputs.

---

## 7. Scalable Dashboard Architecture

- **Decision:** Support high-scale benchmark analysis with user-defined time windows, multi-dimensional `AND` filtering, keyset pagination, and dual drill-downs.
- **Date:** October 2026
- **Rationale:**
  TAF can generate thousands of test runs across dozens of hosts and suites.
  - **Time Window:** Default **2 days** (optimized for active regression triage), with presets (`1, 2, 3, 7, 14, 30` days) and custom numeric inputs.
  - **Multi-Dimensional AND Filtering:** Filter simultaneously by suite, host/system, db version, workload hash, tags, and severity.
  - **Keyset Pagination:** Cursor-based pagination on the regression feed to handle high-frequency runs without performance degradation.
  - **Dual Drill-Downs:** Clicking a run navigates to the Compare View; clicking a filter badge navigates to a pre-filtered Run Browser.

---

## 8. License & Attribution

- **Decision:** All new files carry the GPLv2+ license header attributing copyright to MariaDB Foundation, Jonathan "jeb" Miller and Gerardo Fontes.
- **Date:** October 2026
- **Rationale:**
  Preserves TAF's licensing terms (GPLv2 or later) and provides contributor attribution for the web frontend architecture.

---

## 9. Chart.js Coexistence & Modern Charting Architecture

- **Decision:** The web frontend implements its thread-scaling and comparison charts using its own isolated stack (`d3-scale`, `d3-shape`, and SVG) and leaves the existing Perl reporters (`chart_and_tables_html.pm`, `chart_and_test_info_results_tables_html.pm`, etc.) untouched.
- **Date:** October 2026
- **Rationale:**
  TAF's Perl reporter `chart_and_tables_html.pm` generates static HTML embedding Chart.js from a CDN (`<script src="https://cdn.jsdelivr.net/npm/chart.js">`). The web frontend does not replace, modify, or deprecate this reporter. Instead, the web frontend complements existing reporters by providing an interactive, accessible dashboard over the database within its own isolated Node.js/Next.js stack. The web frontend uses `d3-scale` and `d3-shape` directly for log₂-scaled doubling thread axes and threshold bands without installing the full D3 bundle or altering any Perl files.

---

## 10. Dashboard Aggregation Architecture & Leading Timestamp Index Proposal

- **Decision:** The dashboard executes single-round-trip parallelized aggregation queries over `test_run` and `test_run_comparison`, with an upstream proposal to add a leading index on `test_run.test_timestamp`.
- **Date:** October 2026
- **Rationale:**
  The automated results dashboard filters runs by time windows (`r.test_timestamp >= NOW() - INTERVAL ? DAY`). In `create_backend.sql`, the existing index covering timestamps on `test_run` is `uq_test_identity (system_id, config_id, suite_name, test_name, test_timestamp)`. Because `test_timestamp` is the 5th column in a compound key, range filtering on timestamp alone cannot take advantage of leading-column B-tree index pruning.
  - Rather than making unapproved DDL changes to the database schema in a frontend pull request, we propose `KEY idx_test_run_timestamp (test_timestamp)` as an upstream performance optimization for high-scale installations (>100,000 runs).

---

## 11. Automated Accessibility & Workflow Testing Architecture

- **Decision:** Automated accessibility compliance (WCAG 2.1 AA) and end-to-end integration workflows are validated using `vitest`, `@testing-library/react`, `jsdom`, and `axe-core`.
- **Date:** November 2026
- **Rationale:**
  The frontend UI serves MariaDB performance engineers, release managers, and community contributors across different browsers, devices, and assistive technologies.
  - Using `axe-core` directly inside our existing test runner guarantees fast, repeatable accessibility audits (WCAG 2.1 AA) for all views and interactive components without requiring external headless browser binaries or remote downloads.
  - Full interaction workflows (filtering, selection, swapping roles, threshold overriding, keyset loading, and navigation drill-downs) are comprehensively tested as unit and integration specs.



