<!--
#############################################################################
# web::README.md
#
# Created: October 2026
# Last Modified: December 2026
#
# This file is part of the Test Automation Framework (TAF).
# Copyright (c) 2025-2026 MariaDB Foundation, Jonathan "jeb" Miller and Gerardo Fontes
#
# This program is free software; you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation; version 2 or later of the License.
#
# Licensed under the GNU General Public License, version 2 or later (GPLv2+).
# See https://www.gnu.org/licenses/ for details.
#
# PURPOSE:
# User-oriented, complete documentation for the TAF Web Frontend:
# every page and section, what it does, how to use it, configuration,
# comparison semantics, data changes, REST API, accessibility, and troubleshooting.
#############################################################################
-->

# TAF Web Frontend — Complete User Guide

The **TAF Web Frontend** is an optional, standalone web application for the **Test Automation Framework (TAF)**. It turns the results that TAF benchmark runs store in a MariaDB database called `taf_backend` into an interactive, read-mostly dashboard you can browse in any modern browser.

With it you can:

- **Browse** every recorded benchmark run, filter and search them, and open a detailed per-run report.
- **Compare** any two runs side by side with the exact same comparison mathematics TAF itself uses (`do_compare()`), including a "workload incompatibility" safety check.
- **Triage regressions** on an always-current **Dashboard** that shows what regressed, what improved, on which suite, on which machine, and lets your team record who is working on what.
- **Export** comparison and per-run metric data as CSV, and **download** the auto-generated per-run properties file so a run can be reproduced exactly.
- **Curate** runs: promote a run to a **baseline** ("Current Marker", **requires an audit comment**), demote it, or edit its **test case tag**; record triage attribution.

Everything is served from a plain Node.js server. There is **no Docker requirement**, no login, no separate config format, and **nothing you do in this app can damage your benchmark data** except the small, explicit, optional write actions listed in [Data changes & persistence](#13-data-changes--persistence). Baseline promote/demote can be switched off with `TAF_ALLOW_BASELINE_PROMOTION=0`, and any can be blocked with database grants; see below.

> **Where this app lives in TAF**
> The entire frontend is a self-contained directory: `libs/reporter_libs/backend/backend_reporters/web/`.
> It is a **complement** to TAF's built-in Perl reporters (`json`, `csv`, `text`, `chart_and_tables_html`, …), not a replacement. The Perl harness (`taf.pl`, `test_suites/`, `properties/`) is never modified and gains no new dependencies; if the `web/` directory is deleted, TAF keeps working exactly as before.

---

## Table of contents

1. [What the TAF Web Frontend is](#1-what-the-taf-web-frontend-is)
2. [Getting started (installation & first run)](#2-getting-started-installation--first-run)
3. [Tour of the interface (elements on every page)](#3-tour-of-the-interface-elements-on-every-page)
4. [Understanding comparison results](#4-understanding-comparison-results)
5. [Page: Run Browser — `/`](#5-page-run-browser--)
6. [Page: Run Detail — `/runs/[id]`](#6-page-run-detail--runsid)
7. [Page: Compare — `/compare`](#7-page-compare--compare)
8. [Page: Dashboard — `/dashboard`](#8-page-dashboard--dashboard)
9. [Exact comparison methodology (`do_compare()` parity)](#9-exact-comparison-methodology-do_compare-parity)
10. [Exports (CSV, properties dump, provenance)](#10-exports-csv-properties-dump-provenance)
11. [Baseline & tag curation](#11-baseline--tag-curation)
12. [Regression triage workflow](#12-regression-triage-workflow)
13. [Data changes & persistence](#13-data-changes--persistence)
14. [REST API reference](#14-rest-api-reference)
15. [Configuration reference](#15-configuration-reference)
16. [Keyboard navigation & accessibility](#16-keyboard-navigation--accessibility)
17. [Troubleshooting](#17-troubleshooting)
18. [Glossary](#18-glossary)
19. [For administrators & operators](#19-for-administrators--operators)
20. [For developers & contributors](#20-for-developers--contributors)
21. [Companion documentation](#21-companion-documentation)
22. [Notes on documentation accuracy](#22-notes-on-documentation-accuracy)
23. [License & attribution](#23-license--attribution)

---

## 1. What the TAF Web Frontend is

### What it is

- A **Next.js 16** web application (React 19, TypeScript, Tailwind CSS 4) that renders its own UI and talks to your MariaDB server directly. There is no separate backend service to run.
- **Standalone & moveable.** The whole `web/` directory can be copied anywhere on any host (laptop, benchmark runner, dedicated server, CI machine). The production build emits a self-contained bundle (`output: 'standalone'`).
- **No Docker.** Docker is never a runtime or deployment prerequisite (a local throwaway test database is the only optional use).
- **No login / no auth of its own.** Anyone who can reach the port can read everything. Protect it with your network, firewall, or a reverse proxy. Because write actions have no per-user login either, treat database-level grants as your security boundary (see [§13](#13-data-changes--persistence)).
- **No Perl impact.** All code is quarantined under `libs/reporter_libs/backend/backend_reporters/web/`. Nothing else in TAF changes.
- **Reads the standard TAF config.** Database connection details come from TAF's usual `backend.conf` properties file; no new config format.
- **Exact parity.** The comparison engine reproduces TAF's native MariaDB stored procedure `do_compare()` (in `libs/reporter_libs/backend/backend_sql/create_backend.sql`) step for step, and re-uses the same `set_baseline_with_comment` and `SetTestCaseTag` stored procedures for curation. See [§9](#9-exact-comparison-methodology-do_compare-parity).

### What it is *not*

- Not a results **generator**. TAF's Perl runners create `test_run`, `results`, `test_run_comparison`, etc. This app only *reads* them (plus the small optional writes in [§13](#13-data-changes--persistence)). Enable backend reporting in TAF itself (`backend_reporting = 1` / `enable_backend_reporting = 1` in your TAF properties; `backend.conf` for the backend reporter) so runs are ingested.
- Not a replacement for the static HTML/JSON/CSV/text reports TAF already produces per run.
- Not a multi-user system with roles. Attribution for triage and baseline comments is a **typed name**, not a verified identity.
- Not a schema editor. It never runs DDL.

### Pages at a glance

| Route        | Page                                                           | Purpose                                                                                                                                                                                                                   |
| ------------ | -------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `/`          | **Run Browser**                                                | Searchable, filterable, paginated list of every benchmark run; pick two runs to compare.                                                                                                                                  |
| `/runs/[id]` | **Run Detail**                                                 | Everything about one run: metadata, thresholds, metric summary, charts, database config, config diff vs. nearest baseline, raw per-iteration results, system/host details; curation actions; CSV export; properties dump. |
| `/compare`   | **Compare**                                                    | Side-by-side diff of two runs: overall status, per-thread/per-metric delta matrix, thread-scaling charts, database-config diff; CSV export; role swap.                                                                    |
| `/dashboard` | **Dashboard** ("Automated Results Dashboard", "Active Triage") | Regression-triage view over a time window: status roll-ups, results matrix, severity-sorted feed, daily timeline, suite health, system inventory, baseline coverage; live auto-refresh; per-comparison triage.            |
| `/api/*`     | **REST API**                                                   | JSON API backing the UI (see [§14](#14-rest-api-reference)).                                                                                                                                                              |

Navigation in the app header has exactly two links: **Run Browser** (`/`) and **Dashboard** (`/dashboard`). The **Compare** page (`/compare`) is reached by selecting two runs, clicking **Compare →** in the feed, etc.; **Run Detail** (`/runs/[id]`) is reached by clicking a run name/`#id`.

---

## 2. Getting started (installation & first run)

> This section consolidates the step-by-step setup that ships separately as `SETUP.md`. It takes about 15 minutes.

### 2.1 What you need

| Requirement                                     | Notes                                                                            |
| ----------------------------------------------- | -------------------------------------------------------------------------------- |
| **Node.js 22.12 or newer** (22 LTS recommended) | Next.js needs ≥ 20.9; the test runner (Vitest 5) needs ≥ 22.12. Check `node -v`. |
| **npm**                                         | Ships with Node.                                                                 |
| **git**                                         | To clone the repo.                                                               |
| **A MariaDB server**                            | Local or remote. You need permission to create a database (or a DBA who can).    |
| **A modern browser**                            | Current Chrome, Firefox, Edge, or Safari.                                        |

No Docker, no Python, no Perl needed for the frontend itself.

### 2.2 Get the code

```bash
git clone https://github.com/MariaDB/TAF.git  # or your fork/mirror
cd TAF/libs/reporter_libs/backend/backend_reporters/web
```

All remaining commands run from this `web/` directory unless stated otherwise.

### 2.3 Prepare the database

The app reads a database named `taf_backend` with TAF's schema (tables `test_run`, `results`, `system_under_test`, `test_run_comparison`, config tables, plus stored procedures `do_compare`, `set_baseline_with_comment`, `SetTestCaseTag`, `get_candidate_baselines`, …; and the triage table `comparison_triage`). Pick **one** path:

**Path A — fresh local database (most people).**

```bash
mariadb -u root -p < ../../backend_sql/create_backend.sql
# (use `mysql` instead of `mariadb` if that is your client binary)
```

> ⚠️ **Destructive.** `create_backend.sql` begins with `DROP DATABASE IF EXISTS taf_backend;`. Running it **erases any existing `taf_backend`** on that server. Never run it against a server holding real benchmark results.

This creates `taf_backend`, all tables (including `comparison_triage`), and the stored procedures.

**Path B — you already have a `taf_backend`.** Do **not** re-run `create_backend.sql`. Only add the triage table if it is missing:

```sql
USE taf_backend;

CREATE TABLE IF NOT EXISTS comparison_triage (
    id BIGINT PRIMARY KEY AUTO_INCREMENT,
    comparison_id BIGINT NOT NULL,
    engineer VARCHAR(255) NOT NULL,
    comment TEXT,
    workflow_status VARCHAR(64) NOT NULL,
    updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_triage_comparison FOREIGN KEY (comparison_id) REFERENCES test_run_comparison(id),
    INDEX idx_triage_comparison (comparison_id)
);
```

**Database permissions.** The app issues `SELECT` on everything. For the full feature set, grant additionally (see [§13](#13-data-changes--persistence) for exactly what runs):

```sql
GRANT SELECT ON taf_backend.* TO 'taf_web'@'%';
GRANT INSERT ON taf_backend.comparison_triage TO 'taf_web'@'%';
-- for baseline curation & tag editing (omit these, or set TAF_ALLOW_BASELINE_PROMOTION=0, to lock them down):
GRANT EXECUTE ON PROCEDURE taf_backend.set_baseline_with_comment TO 'taf_web'@'%';
GRANT EXECUTE ON PROCEDURE taf_backend.SetTestCaseTag TO 'taf_web'@'%';
GRANT UPDATE ON taf_backend.test_run TO 'taf_web'@'%';   -- needed for direct demote UPDATE (the procedures use their own definer rights; EXECUTE still required to CALL them)
FLUSH PRIVILEGES;
```

If you connect as `root` on a local dev DB you can skip grants. Without `INSERT` on `comparison_triage`, saving triage fails with `INSERT command denied`. (Some documentation describes a strictly read-only posture; see [§22](#22-notes-on-documentation-accuracy).)

### 2.4 Configure the connection

The app reads TAF's standard `backend.conf` format (`key = value`, `#`/`;` comments, `*`-nothing fancy).

```bash
cp ../../working/backend.conf.example ../../working/backend.conf
```

Fill in at least:

```properties
enable_backend_reporting = 1
backend_db_host = 127.0.0.1
backend_db_port = 3306
backend_db_name = taf_backend
backend_db_user = taf_web
backend_db_pass = your_password
```

Optional SSL: `backend_db_ssl_ca`, `backend_db_ssl_cert`, `backend_db_ssl_key` (PEM file paths; if a file exists it is read; TLS verification is on). Optional `backend_timeout` (seconds, default 5), `backend_retries` (default 1).

**Point the app at the file** (most reliable, works with `npm run dev` and standalone):

```bash
# macOS / Linux
export TAF_BACKEND_CONF=/absolute/path/to/backend.conf
# Windows PowerShell
$env:TAF_BACKEND_CONF = "C:\path\to\backend.conf"
```

**Resolution order** (first match wins):

1. `--config=/path/to/backend.conf` CLI argument (read from `process.argv`; reliable for the standalone `node server.js`).
2. `TAF_BACKEND_CONF` environment variable.
3. If neither is set, individual `TAF_DB_*` environment variables, else local defaults: host `127.0.0.1`, port `3306`, database `taf_backend`, user `root`, password `taf`, timeout `5`, retries `1`.

See [§15](#15-configuration-reference) for every property and variable. The configuration is read once and cached; restart after editing.

> 🔒 `backend.conf` contains a database password and is **not** git-ignored by default. Never `git add .`/`git add -A` without checking `git status`, or keep it outside the repo. `backend.conf.example` ships blank.

### 2.5 Install and run

```bash
npm ci          # or: npm install
npm run dev     # development server
```

Then open:

- **Dashboard:** http://localhost:3000/dashboard
- **Run Browser:** http://localhost:3000/
- **Health check:** http://localhost:3000/api/health → `{"data":{"ok":true,"service":"taf-web-backend","database":"up","latencyMs":...}}`

If `database: down`, fix the connection first (see [§17](#17-troubleshooting)). Port in use? `npm run dev -- -p 3001`.

**Production standalone build:**

```bash
npm run build                 # `next build` + `scripts/prepare-standalone.mjs` (copies static + public into .next/standalone)
npm start                     # `next start`
# or, fully standalone, moveable bundle:
npm run start:standalone      # node scripts/prepare-standalone.mjs && node .next/standalone/server.js
node .next/standalone/server.js --config=/path/to/backend.conf   # or `cd .next/standalone && node server.js ...`; or set TAF_BACKEND_CONF
```

### 2.6 Load demo data (optional, development databases only!)

An empty database renders empty states. On a **scratch** database:

```bash
npm run db:reset              # adds synthetic systems, configs, runs, comparisons (despite the name, NOT destructive)
npm run db:seed-history       # appends 60 days × N candidate runs/day; e.g. npm run db:seed-history -- --days=14 --runs-per-day=4
npm run db:seed-history -- --days=14 --runs-per-day=4
# seeders read TAF_BACKEND_CONF, or accept -- --config=/path/to/backend.conf
npm run db:recompute-comparisons            # dry run: refresh stored Max Delta summaries after a do_compare() upgrade
npm run db:recompute-comparisons -- --apply # write the refreshed summaries
npm run typecheck && npm test # sanity checks (query tests need the seeded DB)
```

> ⚠️ **Never** run `db:reset` / `db:seed-history` against a database with real results. `db:reset` **adds** synthetic rows (does not wipe); `db:seed-history` **appends** each run, growing the dataset. `db:recompute-comparisons` only updates `test_run_comparison` summary columns from existing raw results (dry-run by default).

### 2.7 Suggested first tour

1. Open `/api/health` → `database: up`.
2. Open `/dashboard` — look at the six status cards, the **Results Matrix**, the **Regression Feed**, **Daily Timeline**, **Suite Health**, **Baseline Coverage**, **Active Systems**. Note the **LIVE / 60 s** refresh (or **Pause Live**).
3. Open `/` (Run Browser) — filter by suite/host/version, search, then select **two runs** (click rows) and press **Compare 2 Runs**.
4. On the **Compare** page, read the status, scan the **delta matrix**, toggle **metric**, **Linear/Log Y**, **Small Multiples**, **View Data Table**, then **Export CSV**.
5. Open a run's **Run Detail** (`/runs/[id]`), inspect **Metric Summary**, **Database Configuration**, **Config Diff**, **raw per-iteration values**, **System Detail**, try **Export CSV**, **Dump User Test Case Properties**, **Set Test Case Tag**, **Promote to Current Marker**.
6. Back on the **Dashboard**, click a matrix cell background to open **triage**, enter your name + workflow action + comment, **Save triage**; reload and confirm it persists.

---

## 3. Tour of the interface (elements on every page)

### 3.1 Application header (sticky, on every page)

Rendered once by `src/app/layout.tsx` (`components/layout/Header.tsx`):

- **Brand** — MariaDB Foundation logo + **TAF** + **WEB** badge + subtitle "MariaDB Foundation Benchmark Reporter"; clicking goes to `/`. On light themes a dark-lettering logo variant is used automatically. The whole page title is **"TAF — Test Automation Framework Web Frontend"**; meta description "Automated database benchmarking run browser, comparison analysis, and regression dashboard."
- **Navigation** — **Run Browser** (`/`) and **Dashboard** (`/dashboard`); the active page is highlighted. (On narrow screens nav collapses.)
- **Database indicator** — "Database: **taf_backend**" with a green pulse. (It reflects configuration; see health endpoint for real connectivity.)
- **Read-Only badge** — an amber **"Read-Only"** pill, shown only when `TAF_ALLOW_BASELINE_PROMOTION=0/false`. **Not a complete guarantee** — triage and tag edits aren't disabled by that flag; enforce read-only with DB grants. See [§13](#13-data-changes--persistence).
- **Theme switcher** — see below.

### 3.2 Themes

A dropdown in the header picks one of **9** themes; choice is persisted in `localStorage` key `taf-theme` and applied as `data-theme` on `<html>`; a tiny inline script restores it before first paint to avoid a flash; default **MariaDB Foundation** (`mariadb`).

| id         | Name                             | Style                                                                                |
| ---------- | -------------------------------- | ------------------------------------------------------------------------------------ |
| `mariadb`  | **MariaDB Foundation** (default) | Official mariadb.org palette; cool blue-grey on ivory; slate-blue ink + rust accents |
| `seafoam`  | **Seafoam Sky**                  | Pale blue-grey + sky-blue accents (light)                                            |
| `paper`    | **Paper Indigo**                 | Crisp white paper + classic indigo (light)                                           |
| `dune`     | **Dune Sand**                    | Warm sand + burnt-orange (light)                                                     |
| `midnight` | **Midnight Indigo**              | Deep slate + indigo (dark)                                                           |
| `ocean`    | **Abyss Teal**                   | Navy + bright teal/cyan (dark)                                                       |
| `forest`   | **Pine Emerald**                 | Charcoal green + emerald (dark)                                                      |
| `ember`    | **Ember Amber**                  | Warm dark brown + amber/orange (dark)                                                |
| `violet`   | **Violet Dusk**                  | Purple-tinted + violet/fuchsia (dark)                                                |

### 3.3 "Baseline" vs "Candidate" vocabulary, and the "Current Marker" alias

- A **baseline** is a run flagged `is_baseline = TRUE` in the database — a known-good reference. A **candidate** is any other run being evaluated **against** a baseline.
- In this UI the baseline is labeled **"Current Marker"**. That is the built-in default alias (`DEFAULT_BASELINE_ALIAS = 'Current Marker'`); developers can rename it via `BaselineAliasProvider`, but nothing at runtime does. You'll see it in filter labels ("Current Marker Role", "Current Markers Only"), slot names ("SLOT 1: CURRENT MARKER"), action names ("Promote to Current Marker", "Demote Current Marker"), threshold notes ("inherited from Current Marker #N"), chart legends ("Current Marker (solid)"), and a star **"Current Marker"** badge on baseline runs. The rest of this guide calls it "baseline (Current Marker)".
- A run can be a candidate *and* a baseline at the same time.
- **Comparison selection** (Run Browser) uses a separate, transient notion of roles: slot **B** ("Baseline"/slot 1, `baseline`) and slot **C** ("Candidate"/slot 2, `candidate`) chosen in the browser. These are *not* the same as `is_baseline` in the DB; you can compare any two runs. Selection is kept in `sessionStorage` (`taf-run-selection`, max 2) so it survives navigation in the tab but not across tabs/sessions. Roles can be **swapped**; selection **cleared**; **Esc** clears.

### 3.4 Navigation model & preserved context

- Everything is URL-addressable: all filters, time window, pagination cursor, comparison pair, force flag, and triage context live in **query params**, so you can bookmark or share any view. Unknown extra params are ignored. Pages render **dynamically** (always fresh data; no caching of page output).
- **Back navigation is context-preserving.** When you open Compare or Run Detail, `?from=<safe-return-path>` carries where you came from; otherwise the app restores your last Run Browser / Dashboard URL from `sessionStorage`/`localStorage` (`taf.runs.lastBrowserUrl`); only **same-origin relative** paths are accepted, and `/compare` is excluded as a return target. Buttons read **"← Back to Run Browser"** or **"← Back to Dashboard"** depending on origin. Returning from Compare preserves your exact Dashboard filters/time window, or your filtered Run Browser URL.
- **Drill-downs** go both ways: status cards / suite rows / coverage → filtered Run Browser; feed rows / matrix cells / "Open Compare" → Compare; Compare's back → origin.

---

## 4. Understanding comparison results

### 4.1 The six comparison statuses

TAF classifies each comparison into exactly **one** of six states (`ComparisonStatus`). The same vocabulary, colors, and **glyphs** are used everywhere (status badge, dashboard cells, feed, timeline, chart bands). Glyphs are deliberate so it works in **greyscale / screen readers**.

| Status        | Glyph | Meaning             | When it applies                                                                                                                         |
| ------------- | ----- | ------------------- | --------------------------------------------------------------------------------------------------------------------------------------- |
| **GAIN**      | `▲▲`  | Clear improvement   | `changePct ≥ +pctGain` (default **+5%**)                                                                                                |
| **PAR+**      | `▲`   | Tiny improvement    | `+1% < changePct < +pctGain`                                                                                                            |
| **PAR**       | `■`   | Parity              | `−1% ≤ changePct ≤ +1%` (neutral band), **or** non-numeric/zero-baseline edge cases; also the fallback when no comparable metrics exist |
| **PAR-**      | `▼`   | Tiny regression     | `−pctWarning < changePct < −1%` (default `−3% < changePct < −1%`)                                                                       |
| **WARNING**   | `▼▼`  | Moderate regression | `−pctFail ≤ changePct ≤ −pctWarning` (default `−5%…−3%`)                                                                                |
| **REGRESSED** | `▼▼▼` | Severe regression   | `changePct < −pctFail` (default `< −5%`)                                                                                                |

Direction caveat: status is computed on the **raw percentage change**, *not* on whether a metric is "higher-is-better" or "lower-is-better" (see [§9, item 8](#9-exact-comparison-methodology-do_compare-parity)). For a latency/cost metric, an increase shows as a regression in TAF's own scoring. TAF's schema currently has no per-metric direction column; the app **never guesses** direction (see `SCHEMA_PROPOSAL.md`).

### 4.2 Thresholds (`pctWarning`, `pctFail`, `pctGain`, `pctDurationDrift`)

- Three percentage thresholds decide statuses; defaults **`pctWarning = 3`**, **`pctFail = 5`**, **`pctGain = 5`** (a run can override these; values are read from the database per run, defaulting to 3/5/5/10 if null).
- **Always inherited from the baseline run**, never the candidate. The status badge prints them: `-X% warn / -Y% fail / +Z% gain (inherited from Current Marker #N)`.
- **`pctDurationDrift`** (default **10**, `pct_duration_drift` in DB) — allowed test-duration drift percentage. It's loaded from the baseline, shown in the chart, and used by TAF's upstream baseline-pairing logic (`check_for_baseline`); **it is not part of the six-state `classifyChangePct`** scoring.
- The REST API `GET /api/compare` can override `pctWarning`/`pctFail`/`pctGain` per request; the **UI does not expose** that. `pctDurationDrift` cannot be overridden there.

### 4.3 Which runs are compared, and which metrics

- You always pick exactly **two** runs. Overall status and "Max Delta" use **only "primary" metrics**: `metric_type IS NULL OR metric_type = 'primary'`; `metric_type = 'additional'` (and other non-primary types) are **excluded from scoring**.
- **Metric scope in the visuals:** the **chart** and **Delta Matrix** on Compare show **every recorded metric** (primary + additional + untyped), not just scored ones; a metric appears only if present in **both** runs at a given thread count.
- **Pairing rule:** baseline and candidate results are matched on `threads` + `iteration` + `metric_name` + null-safe `metric_type` + null-safe `metric_dimension` + null-safe `metric_unit`. Metrics present in only one run are dropped. (On the single-run pages, nothing needs pairing.)
- **Iteration averaging:** multiple iterations per thread are **averaged server-side** (`AVG`), with `MIN`, `MAX`, `STDDEV`, and counts returned for variance display.
- **Workload compatibility ("Workload Hash Guard"):** a comparison is only *valid* if both runs have the **same non-empty `workload_hash`**. Otherwise `compatible=false`, scoring is withheld, and you get a warning + suggested compatible baselines; you can **force** it (`force=true`) to inspect anyway, clearly flagged. Differing workload shapes (scale factor, tables, benchmark parameters…) are "mathematically invalid" in TAF.
- **Suggested compatible baselines:** baselines (`is_baseline=TRUE`) with matching `workload_hash`, timestamp **earlier** than the candidate, newest first (`getCandidateBaselines`, matching `get_candidate_baselines`).
- **Stored cross-check:** if TAF already recorded a `test_run_comparison` row for this pair, its `id/status/thread_of_max_change/max_change_pct/max_change_value` is returned as `storedComparison` alongside the app's own computation. The UI uses the app's computation; a parity test checks agreement.

See [§9](#9-exact-comparison-methodology-do_compare-parity) for full formulas.

---

## 5. Page: Run Browser — `/`

**Route `/`, title "Test Run Browser".** Server-rendered; always fresh. Shows **every recorded test run** in `taf_backend`, filterable, searchable, paginated; pick **two** to compare. Header line: **"Browse and filter benchmark runs across test suites, systems, and database versions. Select any 2 runs to compare."**, a **`{N} total runs`** badge (unfiltered total), and an optional **`test type: X`** badge when a test-type filter is active. Page size **25**.

### 5.1 Sections, top to bottom

1. **Title & context banner** (above).
2. **Filter bar** (`FilterBar`) — [§5.2](#52-filter-bar-section-by-section).
3. **Run listing table** (`RunTable`) **or** **empty state** (`RunTableEmpty`) — [§5.3](#53-run-listing-table-section-by-section), [§5.4](#54-empty-states).
4. **Floating comparison action bar** (`CompareActionBar`) — appears once ≥1 run is selected — [§5.5](#55-floating-2-run-comparison-action-bar).

### 5.2 Filter bar, section by section

A rounded panel. All controls write to **URL query params**, **reset pagination** (`cursor` is cleared), trim whitespace, and update live; a **"Loading…"** hint shows while transitioning. Changing a filter resets to page 1. `activeFilterCount` shows **"N active filter(s)"** + a **Reset** button (clears all filters → `/`).

**Top row:**

- **Search** (text input, placeholder *"Search runs by test name, tag, or notes…"*, `search` param). Submit with **Enter** or it applies on blur. Searches `test_name`, `test_case_tag`, `test_type` (`LIKE %term%`, case-insensitive per DB collation, OR-combined); a clear (×) button empties it. Typing is remembered: up to **10 recent searches** are kept in both `localStorage` and `sessionStorage`, offered via a `<datalist>` and a **"Recent searches…"** dropdown; picking one re-applies it.
- **Include notes/comments** (checkbox, `includeComments=true`). When on, search **also** matches `comments`. Off by default. (The API accepts aliases `searchComments`, `includeNotes`, `searchNotes`, `comments`, `notes`.)
- **Filter count & Reset.**

**Dropdown grid (8 filters; values come from `/api/facets`, which reflects your actual data; empty = "All…"):**

| #   | Label                   | Param                       | Options                                                                                                                                                                            |
| --- | ----------------------- | --------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1   | **Suite**               | `suite`                     | All Suites; `suite_name (count)`, sorted by count desc then name                                                                                                                   |
| 2   | **Host / System**       | `host`                      | All Systems; `host_name (first CPU word)`, by run count desc                                                                                                                       |
| 3   | **DB Version**          | `dbVersion`                 | All Versions; `db_version`, **semver-sorted newest first**                                                                                                                         |
| 4   | **Time Window**         | `days`                      | **All Time** (default); **Last 24 Hours** `1`; **Last 2 Days** `2`; **Last 7 Days** `7`; **Last 14 Days** `14`; **Last 30 Days** `30`. `test_timestamp >= NOW() - INTERVAL N DAY`. |
| 5   | **Current Marker Role** | `baseline`                  | **All Runs**; **Current Markers Only** `true`; **Candidates Only** `false`.                                                                                                        |
| 6   | **Tag**                 | `tag`                       | All Tags; distinct non-empty `test_case_tag`, A→Z                                                                                                                                  |
| 7   | **Test Type**           | `testType` (or `test_type`) | All Test Types; distinct non-empty `test_type`, A→Z; also shows a `test type: X` badge.                                                                                            |
| 8   | **Workload**            | `workloadHash`              | All Hashes; `workload_hash (first 10 chars…) (suite)`, by count desc; only non-empty hashes.                                                                                       |

### 5.3 Run listing table, section by section

Accessible table, `aria-label="Benchmark test runs listing"`, caption, scoped headers. **Clicking anywhere on a row toggles selection** (without opening the run); clicks on the select button / links don't bubble. Rows are keyboard-focusable. Selected rows are tinted (blue for baseline slot, purple for candidate slot). Sorted **`test_timestamp DESC`, `id DESC`**.

**Columns:**

1. **Select** — button showing role: **`B`** (baseline slot), **`C`** (candidate slot), or `+` (on hover, unselected); tooltips; `aria-label`. Toggling logic (see [§5.5](#55-floating-2-run-comparison-action-bar)).
2. **Timestamp** — `test_timestamp`; below, `Ns duration` if `test_duration` is set.
3. **Run & Tag** — `#id` (link to `/runs/[id]`) + `test_name` (link to `/runs/[id]`); amber star **"Current Marker"** badge if `is_baseline` (tooltip = `baseline_notes`); optional `test_case_tag` chip.
4. **Suite** — `suite_name`.
5. **Database** — `db_maker` + `db_version`.
6. **System / Host** — `host_name` + `cpu_model`.
7. **Threads** — sorted numeric thread counts; first 4 shown + `+N`.
8. **Results** (right) — top: `result_count` (total raw `results` rows; tooltip); bottom: `N comp(s)` = `comparison_count` (how many `test_run_comparison` rows have this run as **candidate**; tooltip).

**Keyboard** on rows: see [§16](#16-keyboard-navigation--accessibility).

**Pagination (keyset, not offset):** **"Showing N test runs"**; **Load Previous Page** (if `cursor` set); **Load Next Page** (if `hasMore` + `nextCursor`); opaque base64url cursor `{t,i}` over `(test_timestamp,id)`; a per-tab stack preserves previous cursors; page size 25; changing filters clears `cursor`. (API allows `limit` up to 100.)

### 5.4 Empty states

- **No runs match your filter criteria** — shown when filters are active; "Try expanding the time window, clearing suite or version filters, or removing the search term." + **Clear All Filters** button.
- **No benchmark data found in taf_backend** — shown when the DB has zero runs; explains `npm run db:reset`, or "enable `backend_reporting = 1` in your TAF test suite properties."

### 5.5 Floating 2-run comparison action bar

Appears bottom-center when ≥1 run selected; `aria-label="Run comparison selection toolbar"`. **Max 2** runs. Persists in `sessionStorage`.

- **Slot 1: Current Marker (baseline)** — `#id` + name; remove (×); or *"Select from table"*.
- **Slot 2: Candidate** — `#id` + name; remove (×); or *"Select second run"*.
- **Swap** — exchanges roles (needs both).
- **Clear (Esc)** — clears both; **Esc** key also clears.
- **Compare 2 Runs →** — `/compare?baseline=<id>&candidate=<id>`; disabled as **"Select 1 More Run"** until both slots filled.
- **Selection rules:** click unselected → fill baseline, then candidate; click selected baseline → remove it and shift candidate into baseline; click selected candidate → remove it; if both full → **replace candidate**. (Row **Enter** key can also jump straight to Compare.)

---

## 6. Page: Run Detail — `/runs/[id]`

**Route `/runs/[id]`, `id` = numeric run id.** Always fresh. `?from=<url>` (or stored last-viewed URL) sets the **← Back to Run Browser** target.

**Invalid id** (non-numeric) → **"Invalid Run ID"**. **Unknown id** → **"Test Run Not Found — Could not find run #N in taf_backend."** Unknown run ids are never created.

### 6.1 Sections, top to bottom

1. **Run Detail Header** (`RunDetailHeader`) — back link + `Run #N`; `test_name`; optional `test_case_tag`; 8-field grid: **Database** (`db_maker` + `db_version`), **Suite**, **System / Host** (+`cpu_model`), **Timestamp**, **Threads** (list), **Iterations** (`COUNT(DISTINCT iteration)`, else `result_count`), **Current Marker** (`Yes/No`, i.e. `is_baseline`), **Workload Hash** (or `—`). (Run-level `comments`, `test_type`, thresholds, harness/client info, etc. are returned by the API but not all shown here.)
2. **Curation action buttons** (right-aligned; [§11](#11-baseline--tag-curation)):
   - **Demote Current Marker** if `is_baseline`, else **Promote to Current Marker** (hidden if `TAF_ALLOW_BASELINE_PROMOTION=0`).
   - **Set Test Case Tag**.
   - **Dump User Test Case Properties** (disabled if nothing recorded).
3. **Export CSV** (`CsvExportButton`) — with **Include raw iterations** checkbox; [§10](#10-exports-csv-properties-dump-provenance).
4. **Thread-Scaling Performance Curves** (`ThreadScalingChart`, `singleRun` mode) — one solid line for this run; iteration variance bands; `log₂ threads`; thresholds from **this run**; **no baseline overlay, no status bands, no direction picker** in single-run mode; same controls otherwise; [§7.5](#thread-scaling-performance-curves-threadscalingchart). Uses **all** metrics, **every** thread count.
5. **Metric Summary** (`MetricSummaryTable`) — "Every collected metric aggregated by thread count (Count, Min, Max, Avg)." [§6.2](#62-metric-summary).
6. **Database Configuration** (`RunConfigPanel`) or **"No database configuration parameters recorded for this run."** [§6.3](#63-database-configuration).
7. **Database Configuration Diff** (`ConfigDiff`, vs **nearest baseline**) — only if a compatible baseline exists **and** both have parameters; label `Baseline Run #N` vs `Run #M`. [§7.7](#77-database-configuration-diff).
8. **Raw per-iteration values** (`RawResultsDrawer`) — **Show raw per-iteration values** / **Hide…**; [§6.4](#64-raw-per-iteration-values).
9. **System Detail** (`SystemDetailTable`) or **"No system / host details recorded for this run."** [§6.5](#65-system-detail).

### 6.2 Metric Summary

- Table of **every metric × thread count**: `Metric`, `Type`, `Dimension`, `Unit`, `Threads`, `Count` (distinct iterations), `Min`, `Max`, `Avg`. Unknowns shown `—`.
- **"Filter metrics…"** input matches metric name / type / dimension / unit.
- Grouped under **"Thread Count: N"** headers; metrics A→Z within group; threads ascending; numbers formatted `max 4` fraction digits; **"No metrics match the filter."**
- Data = `getRunMetricMatrix()`; **primary metrics first**, then name, then threads; **nothing is filtered out** (additional + untyped metrics included); `stdDev` is computed but not shown here (it is on charts/API).

### 6.3 Database Configuration

- **"Full resolved configuration for this run."** Table `Parameter` | `Value`, A→Z; **filter** input ("Search parameters…"); **"No parameters match the filter."**
- Values are the run's **fully resolved** DB configuration (from `db_config`, archived with the run per TAF 4.0). Empty value → blank. Only shown if `config.parameters` non-empty.
- On Compare, baseline vs candidate versions are diffed (next page).

### 6.4 Raw per-iteration values

- Collapsible; on first open fetches `/api/runs/[id]/results?raw=true&limit=100&offset=N`; **Load more**; **100 per page** (API allows 1000).
- Table `Metric | Type | Threads | Iteration | Value | Unit`, grouped by thread count, sorted iteration then name; sticky header; scrollable. Also feeds **Export CSV → Include raw iterations**.

### 6.5 System Detail

`system_under_test` for this run: **System ID, Host Name, CPU Model, CPU Count, Core Count, Socket Count, RAM (GB), RAM (Raw), OS Name, OS Version, OS Kernel, OS Architecture, System Hash, Created At** (if recorded).

### 6.6 Baseline matching on this page

`getCandidateBaselines(id)` finds baselines with matching `workload_hash`, `is_baseline=TRUE`, timestamp **before** this run, newest first; the **first** is used as "nearest baseline" for the **Config Diff** section and to decide whether suggested-baseline info appears. (On Compare, you choose the baseline yourself.)

---

## 7. Page: Compare — `/compare`

**Route `/compare`.** Always fresh. Requires exactly **two** runs.

### 7.1 URL parameters

| Param            | Meaning                                                                                                                             |
| ---------------- | ----------------------------------------------------------------------------------------------------------------------------------- |
| `baseline=<id>`  | **Required.** Slot 1 / "Current Marker" run id (numeric).                                                                           |
| `candidate=<id>` | **Required.** Slot 2 / Candidate run id (numeric).                                                                                  |
| `force=true`     | Opt-in: compute & show comparison **despite workload-hash mismatch** (incompatibility guard bypass). Toggle button adds/removes it. |
| `from=<url>`     | Safe same-origin return path (e.g. a filtered `/` or `/dashboard?...`); sets back-link + label; `/compare` itself is excluded.      |

**Missing either id** → "Select Two Runs to Compare — Comparison analysis requires both a baseline run and a candidate run. Please return to the Dashboard / Run Browser and select two runs." + **← Open Run Browser** / **← Back to Dashboard**.
**Unknown id(s)** → "Test Run Not Found — Could not find run records in taf_backend for baseline #A and candidate #B." + return link.
**Non-numeric ids** → rejected by the API (`INVALID_COMPARE_PARAMS`); the page treats them as not found.
The REST API additionally accepts `pctWarning`, `pctFail`, `pctGain` threshold overrides; the page does not.

### 7.2 Sections, top to bottom

1. **Quick pair entry** (`ComparePairForm`) — paste a baseline and candidate `test_run` ID; submits to `/compare?baseline=…&candidate=…` (also rendered as the hero form in the missing-params empty state).
2. **Side-by-side run header pair** (`RunHeaderPair`) + top action bar — [§7.3](#73-run-header-pair).
3. **Workload Incompatibility Guard** (`CompatibilityGuard`) — only if `compatible=false`; includes a compact differing-tag preview whose **Open full diagnostics ↓** link scrolls to the diagnostics panel at the bottom — [§7.4](#74-workload-incompatibility-guard).
4. **Comparison content** (only if `compatible` **or** `force=true`):
   a. **Status badge** (`StatusBadge`) — [§7.5](#status-badge-statusbadge).
   b. **Thread-Scaling Performance Curves** (`ThreadScalingChart`) — [§7.5](#thread-scaling-performance-curves-threadscalingchart). *(Note ordering in current build: status → chart → matrix.)*
   c. **Comparison Delta Matrix** (`DeltaTable`) — [§7.6](#76-comparison-delta-matrix).
5. **Database Configuration Diff** (`ConfigDiff`) — if either run has parameters, now also shown for incompatible pairs — [§7.7](#77-database-configuration-diff).
6. **Compare Diagnostics** (`CompareDiagnostics`) — always rendered for a valid pair at the bottom of the page; failed-compare RCA — [§7.8](#78-compare-diagnostics-failed-compare-rca).
7. Empty/error states above.

### 7.3 Run header pair

Top bar: **← Back to Run Browser** / **← Back to Dashboard**; **Swap Roles** (exchanges `baseline`/`candidate`, keeps other params); **Export CSV** (`/api/compare/export?baseline=…&candidate=…`, download). Two cards:

- **SLOT 1: CURRENT MARKER** (blue): `Run #`, `test_name`, `test_case_tag`, **Database**, **Suite**, **System / Host** (+cpu), **Timestamp**; **verbatim "…" baseline notes** (`baseline_notes`) if set.
- **SLOT 2: CANDIDATE** (purple): same fields; **"Candidate Comments"** (`comments`) if set.

### 7.4 Workload Incompatibility Guard

Amber banner **"Workload Incompatibility Guard Active"**: baseline hash vs candidate hash (first 12 chars, `none` if empty); explanation that workloads differ (scale factor, tables, benchmark params) and "Comparisons between differing workloads are mathematically invalid in TAF"; **Show Comparison Anyway (Opt-in)** / **Hide Forced Comparison** (`force=true`); when forced, `incompatibleReason` notes "Comparing anyway as requested". **"Suggested Compatible Current Markers for Candidate #N"** list (matching hash, baseline, earlier timestamp, newest first) with **Switch →** links. When incompatible **and not forced**, scoring sections are hidden. (See note in [§22](#22-notes-on-documentation-accuracy) about CSV export.)

### 7.5 Status badge & thread-scaling chart

#### Status badge (`StatusBadge`)

- Glyph + label + color for the six statuses ([§4.1](#41-the-six-comparison-statuses)); `role="status"`.
- Description sentence per status (e.g. `Moderate drop exceeding -X% warning threshold`, `Slight positive change within +1% to +Y%`, `Performance parity within neutral ±1% band`, `Severe regression exceeding -Z% failure threshold`, `Performance improved beyond +W% gain threshold`).
- Thresholds line: `-X% warn / -Y% fail / +Z% gain (inherited from Current Marker #N)`.
- **Max Delta** callout: `changePct` `%` + raw-diff value + unit + `at N threads`, colored by sign/severity; **tracks the currently selected metric** when you pick one on the chart (uses max-|Δ%| row for that metric in that case).

#### Thread-Scaling Performance Curves (`ThreadScalingChart`)

Shared by Run Detail (single-run) and Compare (two-run). Title + **"log₂ threads"** badge. `viewBox` 800×360 SVG, `role="img"` + full **accessible summary** (scaling numbers, max change) + collapsible **data-table alternative**.

- **Metric picker** (pills) — every metric; default **tpmC → TPS → QPS → first**; shared with delta matrix selection.
- **Detail View** vs **Small Multiples (N)** toggle (N = `min(#metrics, 8)`; grid shows **up to 8** tiles, `4-col`, independent Y per metric, shared log₂ X, click a tile → Detail; note "Showing 8 of N metrics…" when capped).
- **Linear Y** / **Log Y** toggle (detail only; log clamps to smallest positive).
- **📊 View Data Table** / **Hide Data Table** — `ChartDataTable`: `Threads`, `Avg`, `Iterations [Min,Max]`, and (two-run) `Baseline Avg`, `Baseline Iterations [Min,Max]`, `Candidate Avg`, `Candidate Iterations [Min,Max]`, `Raw Diff`, `Delta %`, `Status`; MAX row highlighted.
- **X axis:** `Concurrent Threads (log₂ spacing)`; one vertical grid per thread; **amber dashed line + `MAX` ring** at `threadOfMaxChange`; labels.
- **Series:** baseline **solid blue** + **circle**; candidate **dashed purple** + **diamond**; **iteration variance bands** `[Min,Max]` shaded for each; baseline area gradient; **max-delta thread amber**. (single-run: one blue line + band.)
- **Legend**, incl. `Iteration Variance [Min, Max]`, `Max Delta (Nt)`.
- **Direction:** `No bands (raw data)` / `Higher is better (throughput)` / `Lower is better (latency/cost)`; per-metric; saved `localStorage taf_metric_dir_<metric>`; **threshold bands hidden by default** + hint + quick-enable links; when enabled, shaded **GAIN / WARNING / REGRESSED** zones (+`+X%`/`−X%`/`−Y%` legend) drawn relative to baseline per your direction; **never guessed** (see [§9, item 8](#9-exact-comparison-methodology-do_compare-parity)).
- **Hover:** crosshair + tooltip `N Threads`, values + `[min,max]`, `Delta % (+raw)`, `Max Delta`, baseline/candidate. Large invisible hit targets.
- Single-run hides direction/bands/`Max Delta`; note "Throughput across concurrent thread workloads with iteration variance bands." vs "Overlaid … baseline vs candidate …".
- **Number formatting:** `k`/`M`/`B`, exponential for tiny, 2-dp; `+X.XX%`.

### 7.6 Comparison Delta Matrix

**"Comparison Delta Matrix — Per-metric iterations averaged server-side. Delta represents percentage difference relative to Current Marker."** Rows = **every metric**; columns = **every thread count** (`N Threads`); `—` for missing cells. **Filter metrics…**; reflects selected metric. Per cell: **candidate value**, `base: X`, **Δ% pill** (signed, color-coded by six-state classification with `title="Raw diff: …"`), **MAX** badge for `isMaxDelta` + max-|Δ%| for selected metric; raw numbers `max 2` dp. (Scored `PAR/…` uses primary-only; chart/matrix include all.)

### 7.7 Database Configuration Diff

**"Database Configuration Diff"**; `N changed, M added, K removed`; search; filter pills **All / Changed / Added / Removed / Unchanged**; table `Parameter | baseline | candidate | Status`; `—` when absent; row tinting; sorted A→Z; labels `Run #X`/`Run #Y` on Compare, `Baseline Run #N`/`Run #M` on Run Detail. `status`: `unchanged`, `changed`, `added` (baseline lacks it), `removed` (candidate lacks it).

### 7.8 Compare Diagnostics (failed-compare RCA)

**"Compare Diagnostics"** panel (`CompareDiagnostics`, fed by `getComparisonDiagnostics()`), rendered at the bottom of the page for every valid pair. It is read-only and explains why TAF's `check_for_baseline()` / `do_compare()` may not have produced a comparison.

- **Verdict banner** (`blocking` / `warning` / `info`) + **Copy as Markdown** export for Jira/triage notes.
- **Findings** with stable codes: missing run, same run, missing `workload_hash`, missing/invalid `autogen_tags`, workload hash mismatch, PM-file difference, candidate not newer than baseline, no baseline for candidate, pair not the baseline TAF would auto-select, baseline not marked `is_baseline`, no results, no result overlap, no primary-metric overlap, thread/iteration/metric-set mismatches, autogen `iteration_count` drift, same hardware/config content under different `system_id`/`config_id`, threshold differences, already-stored or reversed comparison, and an explicit indeterminate fallback pointing at the TAF run log.
- **Workload identity diff** (`WorkloadTagDiff`): the UI equivalent of `compare_workload_hash_tags()` over `autogen_tags`, with differences-only toggle, filter, missing-key vs JSON-`null` distinction, and type-change badges. Additional hash-only inputs (notably `test_suite_pm_file`) are listed separately.
- **Baseline selection:** candidate hash, the baseline TAF would auto-select (newest earlier matching hash), same-hash baselines marked earlier/newer/same-time, and the nearest earlier baselines with a hash-match badge.
- **Result overlap:** baseline/candidate row counts, matched rows (all and primary-only), common threads/iterations/metric names, and sample unmatched result rows using the exact `do_compare()` pairing keys.
- **Stored comparison:** existing `test_run_comparison` row (status, direction, max Δ) when present.
- The TAF run log (`logs/run.log` on the runner, including the parser's `No baseline exists for this test.` message and Java stack traces) is **not** stored in `taf_backend`; the panel says so when no DB evidence explains the failure.

---

## 8. Page: Dashboard — `/dashboard`

**Route `/dashboard`, title "Automated Results Dashboard", badge "Active Triage".** *"Real-time telemetry and regression tracking across automated benchmark runs. Click any feed item to inspect comparison details."* Regression-triage view; **server pre-fetches** everything in one round trip, then the client **auto-refreshes**. **Default time window: last 2 days.** **Feed page size 50.**

**Dashboard telemetry unavailable** error panel if the DB query fails; client shows **"Dashboard refresh failed: … — showing last successful data."** and keeps previous data; **3 attempts** with `500ms → 1000ms` backoff; never blanks the screen.

### 8.1 URL parameters

`days` (default **2**; `all`/`0` → **0 = full history**; `N`; invalid → 2); `suite`; `host`; `version` **or** `dbVersion`; `hash` **or** `workloadHash`; `tag`; `severity`; `cursor`; `limit` (default 50; page uses 50). **Multi-dimensional AND**: all active filters combine. The client rewrites the URL (`history.replaceState`, no reload) as you change controls and preserves everything when drilling into Compare/Run Browser.

### 8.2 Sections, top to bottom

1. **DashboardHeader** — [§8.3](#83-header-time-window--live-controls).
2. **Multi-Host warning** (`MultiHostWarning`) — if the window spans **>1 distinct machine** (`multiHostWarning`, `distinctHostsCount`): **"Multi-Host Telemetry Detected (N distinct machines)" / "Hardware Variance Warning"**; results across different hardware can mislead; *use the Host filter to isolate identical hardware*. `role="alert"`.
3. **Six-state status roll-up cards** (`StatusRollupCards`) — [§8.4](#84-status-roll-up-cards).
4. **Multi-Dimensional AND filter bar** (`DashboardFilterBar`) — [§8.5](#85-filter-bar).
5. **Results Matrix** (`DashboardResultsTable`) — [§8.6](#86-results-matrix) + **triage popup** [§8.7](#87-triage-popup).
6. **Severity-Sorted Regression Feed** (`RegressionFeed`) — [§8.8](#88-regression-feed).
7. **Daily Activity & Status Timeline** (`DailyTimelineChart`) + **Suite Health Scorecard** (`SuiteHealthTable`), 2-col — [§8.9](#89-daily-timeline--suite-health).
8. **Baseline Coverage Metric** + **Active Systems Inventory** (`SystemInventoryAndCoverage`), 2-col — [§8.10](#810-baseline-coverage--system-inventory).

### 8.3 Header: time window & live controls

- **Automated Results Dashboard** + `Active Triage`; filtering label `Past N Days` / `Full History`.
- **LIVE / PAUSED** indicator + **`Updated: HH:MM:SS`**; **⏸ Pause Live** / **▶ Resume Live**; **↻ Refresh**. **Auto-refresh every 60 s** + immediate refresh when the tab regains visibility; pause stops both. Manual filter/window changes fetch immediately. **Spinner** while fetching. (A just-saved triage isn't reverted by the next 60 s poll.)
- **Time window presets:** **24h** `1`, **2d (Default)** `2`, **3d** `3`, **7d** `7`, **14d** `14`, **30d** `30`, **All Time** `0`, and **+ Custom Days** numeric input (min 1 / max 365; `0` = all time via preset/URL). Selecting a window keeps filters.

### 8.4 Status roll-up cards

Six cards (`REGRESSED ▼▼▼`, `WARNING ▼▼`, `PAR- ▼`, `PAR ■`, `PAR+ ▲`, `GAIN ▲▲`): **count** + **% of total**; distinct styles; accessible label. **Click card / "Filter feed"** to set severity filter on the **feed & matrix** (toggle; `Filtered ✓`); **"Browser →"** opens Run Browser `/?days=N`. Active card highlighted. **Roll-up counts always show full-context totals** (window + non-severity filters; severity itself is *not* applied to the cards, timeline, suite health, inventory, or coverage); severity filters only **feed + matrix**.

### 8.5 Filter bar

**"Multi-Dimensional AND Filters"** `Composable`; **✕ Clear All Filters**; six dropdowns whose options are the test-run facets **scoped to the active Time Window** (refreshed with the dashboard payload via `/api/dashboard` → `listFacets({ days })`); **AND** semantics; changes fetch immediately; window preserved. Non-severity filters apply to **all** telemetry; **Status/Severity applies only to the Results Matrix + Regression Feed** (not roll-ups/timeline/health/inventory/coverage).

| Field                 | Type   | Notes                                                                    |
| --------------------- | ------ | ------------------------------------------------------------------------ |
| **Status / Severity** | select | All Statuses; `regressed`, `warning`, `gain`, `par`, `par-`, `par+`      |
| **Test Suite**        | select | All Suites; available suite names with run counts                         |
| **Host Machine**      | select | All Hosts; distinct host names from the available runs                   |
| **Database Version**  | select | All Versions; available versions, semver-sorted descending                |
| **Workload Hash**     | select | All Workloads; available hashes (truncated, labelled with suite)          |
| **Case Tag / Jira**   | select | All Tags; available case tags                                            |

### 8.6 Results Matrix

**"Results Matrix"**; *"Click a percentage to open Compare. Click the cell background to add a comment or set a workflow action."*; `Showing N comparisons across M candidate runs`. **Empty:** "No results match the active filters…". Rows come from stored `test_run_comparison`.

- **Rows = candidate runs** (one per `candidateRunId`, newest first; `Candidate #N · vMAJOR.MINOR`; test name + suite + host + db tooltip); **tag chip** (test case tag, truncated to the width of the run-info line, full value in the tooltip) when the run has one; **columns = every day `MM/dd`** in window + days with data; today highlighted; **sticky row header + sticky day header**; opens scrolled right; horizontal+vertical scroll; stacked cells if multiple comparisons in a cell.
- **Cell:** colored by status; glyph + **`+X.XX%`/`−X.XX%`**; **click % → Compare** (`baseline=…&candidate=…&from=<dashboard-url>`); **click background → triage popup**; tooltip `status at N threads [+ triage]`; optional **workflow status** label; `aria-label`.
- Counts comparisons in window/filtered set.

### 8.7 Triage popup

Modal (portal, `role="dialog"`, `aria-modal`, `aria-labelledby`, Esc/scrim-close, scroll-lock): candidate test + `Candidate #A vs Current Marker #B`; status + max-Δ% + `at N threads`; **Open Compare**; last-update info `Last updated by X on …`. Fields:

- **Your name** (required; remembered `localStorage taf.dashboard.engineer`),
- **Workflow action** (radio) — one of **Investigating, Reproduced, Documented, Fix In Progress, Fixed, Blocked, Decided to Leave As Is**; default `Investigating` (or current),
- **Comment** (optional; suggest linking Jira / bisect / rationale),
- **Cancel** / **Save triage**; error shown.

Saves via `POST /api/dashboard/triage` → `INSERT INTO comparison_triage`. **One current entry per comparison** (latest id wins; not history). See [§12](#12-regression-triage-workflow).

### 8.8 Regression Feed

**"Severity-Sorted Regression Feed"** `FIELD(status) & ABS(Δ%) DESC`; *"Click any row to open the detailed Compare View between Current Marker and candidate."*; `Showing N comparison records`. Columns: **Status**, **Candidate Run / Test** (tag-or-name + `Candidate #N`), **Suite & Host**, **DB Version** (`db_maker db_version`), **Max Delta @ Threads** (`±X.XX% @ N threads`, colored), **Linked Current Marker**, **Compare →**. **Sorted severity-first (`FIELD(status…)`), then |Δ%| desc, `id` desc; reads stored `test_run_comparison`.** **Keyset pagination:** **"Load More Comparisons (Keyset Pagination) ↓"** / `Loading Next Batch...`, `cursor`; page 50. **Empty:** "No comparisons found matching active filters…". **Compare preserves** time window + all filters in `from`. **Sorting/labels note:** Suite Health's **Avg Delta** column renders `medianChangePct`; see §22.

### 8.9 Daily timeline & suite health

**Daily Activity & Status Timeline** — per-day `totalRuns`, stacked `regressed/warning/parity/gain` (+uncompared filler); bar height ∝ runs; scrollable; hover callout; `MM-dd`; legend Regressed/Warning/Parity/Gain. **Empty** message. (`parCount` covers PAR/PAR-/PAR+.)
**Suite Health Scorecard** — per `suite_name`: **Suite Name** (click → filter suite), **Runs**, **Compared**, **Regressed**, **Warning**, **Avg Delta** (`medianChangePct`, signed %), **Browser →** `/?suite=…&days=N`. **Empty** message.

### 8.10 Baseline coverage & system inventory

**Baseline Coverage Metric** — **"Proportion of incoming candidate runs successfully paired with an official baseline."** `coveragePct%`; progress bar; `Total Runs`, `Paired Current Markers`, `Unpaired Runs`; if unpaired >0: **"N candidate runs lack a compatible Current Marker."** + **Pair Runs →** `/?baseline=false&days=N`. (Runs themselves aren't counted as candidates.)
**Active Systems Inventory** — `N machines`; host + `cpuModel • RAM GB` + `N runs`, scrollable.

---

## 9. Exact comparison methodology (`do_compare()` parity)

The app reimplements TAF's MariaDB `do_compare()` (`CREATE PROCEDURE do_compare` in `create_backend.sql`) in TypeScript + SQL. **If a web frontend showed different conclusions than the database, that would confuse performance engineers.**

**Where each page gets its numbers:** the **Compare** page (`/compare`) **recomputes** everything live via `computeComparison()` (the steps below), using raw `results`, and only *cross-checks* any stored `test_run_comparison`. The **Dashboard** (`/dashboard`) **reads TAF's already-computed `test_run_comparison` rows** (status, `max_change_pct`, `thread_of_max_change`, `baseline_run_id`, `candidate_run_id`, …) filtered by window/filters — it does not recompute `do_compare()`. The **storedComparison** on Compare likewise reads `test_run_comparison`. Run Detail shows raw `results` aggregation; Config Diff reads stored `db_config`. **Multi-host warning** counts distinct systems in the window (only `days` applied, not other filters). **Steps, exactly as in the app:**

1. **Load thresholds from the baseline run** (`pct_warning`, `pct_fail`, `pct_gain`, `pct_duration_drift`; defaults **3 / 5 / 5 / 10**); never from candidate. (REST callers may override 3 of them; UI can't.)
2. **Workload compatibility:** require non-empty `workload_hash` equality; else `compatible=false`, no scoring, `status='PAR'`, empty rows, `incompatibleReason`, unless `force`.
3. **Per-thread, per-metric pairing:** match baseline↔candidate on `threads`, `iteration`, `metric_name`, `metric_type <=>`, `metric_dimension <=>`, `metric_unit <=>`; drop unpaired; `metric_type IS NULL OR 'primary'` for scoring; `GROUP BY threads, metric_name`.
4. **Iteration averaging:** `AVG(metric_value)`; also `MIN`, `MAX`, `STDDEV` (0 if none), `COUNT`; unit `COALESCE(MAX(metric_unit),'')`.
5. **Delta:** `raw_diff = AVG(candidate) − AVG(baseline)`; `change_pct = raw_diff / AVG(baseline) * 100`, **`change_pct = 0` if baseline avg = 0**. `NaN`/non-finite classify as `PAR`. `ordered threads ASC, metric ASC`. `raw_diff` and `change_pct` returned.
6. **Max change ("Max Delta"):** pick row with **largest `ABS(change_pct)`** (`ORDER BY ABS(change_pct) DESC LIMIT 1`), deterministic tie-break `threads`, then `metric_name`. `threadOfMaxChange`, `maxChangePct`, `maxChangeValue` (raw diff at that row), `baselineValueAtMax`, `candidateValueAtMax`, `isMaxDelta`. *(See discrepancy note [§22](#22-notes-on-documentation-accuracy): older docs say `ABS(raw_diff)`.)* If no rows → `PAR`, zeros. The chart's per-metric "max" uses same rule within the selected metric.
7. **Six-state classification** (`classifyChangePct(maxChangePct, thresholds)`, matching `do_compare` Step 6):
   - `−1 ≤ Δ ≤ +1` → **PAR**
   - `Δ < 0`: `|Δ| < pctWarning` → **PAR-**; `|Δ| < pctFail` → **WARNING**; else **REGRESSED** (`|Δ| = pctFail` → REGRESSED; `|Δ| = pctWarning` → WARNING)
   - `Δ > 0`: `Δ < pctGain` → **PAR+**; else **GAIN** (`Δ = pctGain` → GAIN)
8. **Metric direction — never guess.** TAF's schema has **no** per-metric direction column. Status is on raw Δ%; a "lower is better" metric shows "regression" on increase. The chart **hides threshold bands** until you explicitly pick direction (`None / raw`, `Higher is better`, `Lower is better`, per metric, `localStorage`). **`SCHEMA_PROPOSAL.md`** proposes adding `metric_direction` (`higher_is_better`/`lower_is_better`) upstream. **Scored status is *not* adjusted by direction.**
9. **Stored cross-check:** `test_run_comparison` row for the pair → `storedComparison`. Parity tests assert app == DB.
10. **Single-run pages** need no pairing; they show raw aggregation + variance; thresholds shown are that run's.

**Chart threshold bands** (when direction chosen): shaded **GAIN** `+pctGain%`, **WARNING** `−pctWarning%`, **REGRESSED** `−pctFail%` relative to baseline curve; flipped for lower-is-better; none for single-run. Separately, `pctDurationDrift` is surfaced but doesn't change six-state scoring.

---

## 10. Exports (CSV, properties dump, provenance)

### 10.1 Compare → **Export CSV** (`GET /api/compare/export`)

`/api/compare/export?baseline=<id>&candidate=<id>[&force=true]`. `text/csv`, `Content-Disposition: attachment; filename="taf-comparison-<baseline>-vs-<candidate>.csv"`, `no-store`; **always computes with `force=true`** internally (see [§22](#22-notes-on-documentation-accuracy)); adds **`# WARNING: … incompatible … under force mode.`** if hashes differ. Leading **`#` provenance comments**: generated-at UTC; baseline & candidate `ID|Suite|Test|DB|Host|WorkloadHash`; `Thresholds (Inherited from Baseline): Warning=-X% | Fail=-Y% | Gain=+Z%`; `Overall Status`; `Max Change: …% (raw diff: …) at N threads`. Header `metric_name,threads,metric_unit,baseline_value,candidate_value,raw_diff,change_pct,is_max_delta`; rows = **scored primary metrics**; `TRUE/FALSE`; 4-dp values, 2-dp %; quoted/escaped. Errors → 400 / 404 / 500 plain text.

### 10.2 Run Detail → **Export CSV**

Client-side file `run-<id>-metrics.csv`: header `Metric,Type,Dimension,Unit,Threads,Count,Min,Max,Avg,StdDev`; sorted metric + threads; proper CSV quoting; **nothing filtered out**. With **Include raw iterations**: also `GET /api/runs/<id>/results?raw=true&limit=1000`, appends `=== RAW ITERATIONS ===` + `Metric,Type,Dimension,Unit,Threads,Iteration,Value`, `run-<id>-metrics-and-raw.csv`. (Failure logs to console.)

### 10.3 Run Detail → **Dump User Test Case Properties**

Downloads the run's **autogenerated test case user properties** (`test_run_properties_contents`, `|`-separated in DB → **newlines**; type `text/plain`). **File name** dialog; default `test_run_properties` basename or `run-<id>-user-test-properties.properties`. Button **disabled** if nothing recorded; alert if empty. This is TAF 4.0's self-contained artifact: original props − `db_config_file`, CLI overrides, **resolved DB config**, `test_case_tag`, enough to **re-run without the original file**. (See TAF core `README.md`.)

---

## 11. Baseline & tag curation

### 11.1 Promote to Current Marker — `POST /api/runs/[id]/baseline`

On a run not currently a baseline. Button **"Promote to Current Marker"**; hidden if `TAF_ALLOW_BASELINE_PROMOTION=0/false`. Modal **"Promote Run #N to Current Marker"**: *"Requires a non-empty audit comment. This updates the run's baseline status."*; **Comment (required)** (`min 1`, trim; example `MDEV-12345: accepted as new baseline after fix`); **Cancel** / **Promote** (disabled until comment non-empty; `Promoting…`); error shown. On success page refreshes.

**Effect:** `CALL set_baseline_with_comment(id, comment)` → `is_baseline=TRUE`, `baseline_notes=<comment>`, `baseline_set_at=NOW()`. **Does not clear other baselines** (multiple baselines may coexist). **Note:** there is no `engineer` field; `set_baseline_with_comment` has no such param and nothing is persisted about who promoted. `baseline_notes` then shows verbatim on Compare ("Verbatim Current Marker Notes"). Requires numeric id; `400 INVALID_RUN_ID`, `400 INVALID_BASELINE_PAYLOAD`, `400 Baseline comment is required`, `403 BASELINE_PROMOTION_DISABLED`, `404 RUN_NOT_FOUND`, `500`. **`test_timestamp < candidate` matters for suggested baselines.**

### 11.2 Demote Current Marker — `DELETE /api/runs/[id]/baseline`

On a baseline run. Button **"Demote Current Marker"**; **`window.confirm("Remove Current Marker status from run #N?")`**; `Demoting…`. **Effect:** `UPDATE test_run SET is_baseline=FALSE, baseline_notes=NULL, baseline_set_at=NULL`. Same `TAF_ALLOW_BASELINE_PROMOTION` flag (button hidden when disabled; server `403`s). Same error handling. Demote removes it from suggested-baseline pools.

### 11.3 Set Test Case Tag — `POST /api/runs/[id]/tag`

**"Set Test Case Tag"** modal; **"Set or replace the `test_case_tag` for this test run."**; input `max 255`, **leave empty to remove**; **Save Tag** / **Remove Tag** / **Cancel**; `Saving…`; error. **Effect:** `CALL SetTestCaseTag(tag, id)` (no-op if id unknown). Tag `trim`; empty string clears; **`max 255` chars**; `400 INVALID_TAG_PAYLOAD`, `400 INVALID_RUN_ID`, `404`, `500`. Tag is shown in Run Browser, Run Detail, Compare, Dashboard; **filterable** (`tag` filter / "Case Tag / Jira"); tag is **TAF core** vocabulary (`taf.test_case_tag`, `--test-case-tag`, e.g. `MDEV39497_BASELINE`, `MDEV-39497`), included in run metadata, README, backend ingestion, comparison/baseline workflows. On triage, `test_case_tag` is displayed.

---

## 12. Regression triage workflow

The Dashboard is built for triage:

1. Narrow scope: **time window** + **suite/host/version/hash/tag** + **severity**.
2. Read **status cards**; **multi-host** warning.
3. Scan **Results Matrix** (`status` + `maxChangePct` + `threadOfMaxChange` + linked baseline); open **Compare**; inspect **Delta Matrix**, **chart**, **Config Diff**; **Export CSV**.
4. Scan **Regression Feed** (severity + |Δ%| sort); **Load More**.
5. Record a decision on a comparison: **triage popup** → name + **workflow action** + comment → saved to `comparison_triage`; reopen to see `Last updated by …`; **not** a history; one latest per comparison; attribution is self-entered.
6. Organize runs themselves: **promote/demote baseline**; **set test case tag** (Jira e.g. `MDEV-39497`); link evidence in triage comments.
7. Cross-check **Daily Timeline**, **Suite Health**, **Baseline Coverage**, **Systems**; pair unpaired runs; isolate hosts.

**Workflow actions:** `Investigating`, `Reproduced`, `Documented`, `Fix In Progress`, `Fixed`, `Blocked`, `Decided to Leave As Is`.
**Triage persists** across reload/60 s refresh; engineer name remembered per browser; last-writer-wins; requires `INSERT` on `comparison_triage`; `POST /api/dashboard/triage`. (No GET triage endpoint; it comes embedded in `/api/dashboard`.)

---

## 13. Data changes & persistence

### 13.1 What can be written, and where

**Reads:** everything is `SELECT`. **Writes** are small, explicit, optional actions; nothing is ever `DELETE`d from benchmark tables, no DDL, no schema changes, no bulk edits, nothing hidden:

| Action                | HTTP                             | SQL executed                                                                                  | Persisted fields                                                                                                  |
| --------------------- | -------------------------------- | --------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------- |
| **Promote baseline**  | `POST /api/runs/[id]/baseline`   | `CALL set_baseline_with_comment(?,?)`                                                         | `test_run.is_baseline=1`, `baseline_notes`, `baseline_set_at=NOW()` (+ audit comment)                             |
| **Demote baseline**   | `DELETE /api/runs/[id]/baseline` | `UPDATE test_run SET is_baseline=FALSE, baseline_notes=NULL, baseline_set_at=NULL WHERE id=?` | clears those three                                                                                                |
| **Set test case tag** | `POST /api/runs/[id]/tag`        | `CALL SetTestCaseTag(?,?)`                                                                    | `test_run.test_case_tag` (empty string clears it; ≤255)                                                           |
| **Save triage**       | `POST /api/dashboard/triage`     | `INSERT INTO comparison_triage (...)`                                                         | append-only row; latest id wins; `comparison_id` FK; `engineer`, `comment`, `workflow_status`, `updated_at=NOW()` |

**Required DB grants for full features:** `SELECT` on `taf_backend.*`; `INSERT` on `taf_backend.comparison_triage`; `EXECUTE` on `set_baseline_with_comment`, `SetTestCaseTag`; `UPDATE` on `taf_backend.test_run` (the app calls it directly for demote). **Lock down:** `TAF_ALLOW_BASELINE_PROMOTION=0` (or `false`) disables promote **and** demote (`403`, both buttons hidden; header **Read-Only** pill shown); with only `SELECT`+`INSERT comparison_triage`, baseline/tag actions will error; reads still work. The header **Read-Only** pill is gated on `TAF_ALLOW_BASELINE_PROMOTION=0/false`; it isn't a complete guarantee (triage/tag still write); enforce read-only with DB grants. (Docs saying "strictly read-only / never INSERT/UPDATE / don't call `set_baseline*`" describe a stricter posture; see [§22](#22-notes-on-documentation-accuracy).) Triage is the **only** table the app inserts into; nothing else is created.

### 13.2 Browser-side persistence (nothing sensitive; no DB writes)

`localStorage`: `taf-theme`; `taf.runs.lastBrowserUrl`; recent-search keys (`taf-recent-searches`, `taf.recentSearches`, `taf_recent_searches`, `recentSearches`, `taf.runs.recentSearches`, `taf.runs.recent-searches`, any key matching `/search|recent/i`); `taf_metric_dir_<metric>`; `taf.dashboard.engineer`. `sessionStorage`: `taf-run-selection`; `taf.runs.cursorStack`; `taf.runs.lastBrowserUrl`; return-path keys. No passwords or tokens are stored client-side.

---

## 14. REST API reference

Base URL = app origin. All `/api/*` are `force-dynamic`. JSON. Content type `application/json`.

### 14.1 Envelope

- **Success:** `{ "data": …, "meta": { "tookMs"?: number, "cursor"?: string|null, "hasMore"?: boolean, … } }` (HTTP 200).
- **Error:** `{ "error": { "code": string, "message": string, "details"?: unknown } }` (4xx/5xx).
- Unknown routes → framework 404. Invalid query → `400 INVALID_QUERY_PARAMS` / `INVALID_DASHBOARD_PARAMS` / etc.
- **Read-only exception** endpoints in [§14.3](#143-write-endpoints). CSV endpoints return `text/csv`, not the envelope.

### 14.2 Read endpoints (`GET`)

| Route                    | Query params                                                                                                    | Returns                                                                                                                                                                                                                                                                                   |
| ------------------------ | --------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `/api/health`            | —                                                                                                               | `{ok, service:"taf-web-backend", database:"up"                                                                                                                                                                                                                                            |
| `/api/facets`            | —                                                                                                               | `{suites[{name,count}], dbMakers, dbVersions, systems[…], workloadHashes[…], tags, testTypes, totalRuns}`.                                                                                                                                                                                |
| `/api/runs`              | `suite, host, systemId, dbMaker, dbVersion, workloadHash, tag, testType                                         | test_type, isBaseline(true/1/false), days, search, includeComments(+aliases), cursor, limit(1..100,def 25)`                                                                                                                                                                               |
| `/api/runs/[id]`         | `id` numeric                                                                                                    | full `RunDetail`. `400 INVALID_RUN_ID`, `404 RUN_NOT_FOUND`.                                                                                                                                                                                                                              |
| `/api/runs/[id]/metrics` | `id`                                                                                                            | `MetricDescriptor[]` `{metricName,metricType,metricDimension,metricUnit}`; **primary first**; NULL preserved.                                                                                                                                                                             |
| `/api/runs/[id]/series`  | `id`, `metric` (**required**), `type?`                                                                          | `SeriesPoint[]` `{threads,avgValue,minValue,maxValue,stdDev,iterationsCount,unit}` per thread. `400 MISSING_METRIC_PARAM`.                                                                                                                                                                |
| `/api/runs/[id]/results` | `id`, `raw`, `metric`, `threads`, `limit(1..1000,def100)`, `offset(0,def0)`                                     | `{matrix, raw}`; `matrix` = `MetricSummaryRow[]`; `raw` only if `raw=true/1`.                                                                                                                                                                                                             |
| `/api/compare`           | `baseline`, `candidate` (**required**, numeric), `force`, `pctWarning`, `pctFail`, `pctGain`                    | `ComparisonResult`. **Incompatible → `200` with `compatible:false`.** `400 MISSING_COMPARE_PARAMS`/`INVALID_COMPARE_PARAMS`, `500 COMPARISON_FAILED`.                                                                                                                                     |
| `/api/dashboard`         | `days(def2;all/0→0)`, `suite`, `host`, `dbVersion`, `workloadHash`, `tag`, `severity`, `cursor`, `limit(def50)` | `DashboardData`: `rollups`, `resultRows`, `triageByComparison`, `feed`, `feedCursor`, `hasMoreFeed`, `dailyTimeline`, `suiteHealth`, `systemInventory`, `baselineCoverage`, `multiHostWarning`, `distinctHostsCount`, `timeWindowDays`, `facets` (dropdown options scoped to `days`), … `meta.requestId`. `500 DASHBOARD_QUERY_FAILED`. |

`ComparisonResult`: `{baselineId,candidateId,compatible,incompatibleReason?,status,thresholds{pctWarning,pctFail,pctGain,pctDurationDrift},threadOfMaxChange,maxChangePct,maxChangeValue,baselineValueAtMax,candidateValueAtMax,rows[…],storedComparison}`; `ComparisonDeltaRow`: `{threads,metricName,metricUnit?,baselineValue,candidateValue,rawDiff,changePct,isMaxDelta,baselineMin/Max/StdDev?,candidateMin/Max/StdDev?,iterationsCount?}`.
`RunSummary`: `id,testName,systemId,hostName,cpuModel,suiteName,suiteVersion?,dbMaker,dbEngine,dbVersion,testCaseTag?,workloadHash?,isBaseline,baselineNotes?,testTimestamp,testDuration?,threadList?,threads,resultCount,comparisonCount,iterationCount?`. `RunDetail` adds `tafHarnessName/Version,clientProgram,clientVersion,dbUser,dbPort,databaseUnderTest,configId,config{id,configName,configHash,parameters[{parameterName,parameterValue}]},system{…},pctWarning,pctFail,pctGain,pctDurationDrift,testType?,comments?,testRunProperties?,testRunPropertiesContents?,autogenTags?,metadata?`.

### 14.3 Write endpoints

| Route                     | Method      | Body                                                                                                    | Effect                                                                                      |
| ------------------------- | ----------- | ------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------- |
| `/api/runs/[id]/baseline` | `POST`      | `{comment (required, non-empty)}`                                                                       | promote; `403` if `TAF_ALLOW_BASELINE_PROMOTION` off; `400`/`404`.                          |
| `/api/runs/[id]/baseline` | `DELETE`    | —                                                                                                       | demote; `403` if disabled.                                                                  |
| `/api/runs/[id]/tag`      | `POST`      | `{tag (string, trimmed, ≤255; empty removes)}`                                                          | set tag.                                                                                    |
| `/api/dashboard/triage`   | `POST`      | `{comparisonId (string, non-empty), engineer (non-empty), comment (default ""), workflowStatus (enum)}` | insert triage; `400 INVALID_TRIAGE_BODY`/`INVALID_TRIAGE_PARAMS`, `500 TRIAGE_SAVE_FAILED`. |
| `/api/compare/export`     | `GET` (CSV) | query `baseline`, `candidate` (required), `force?`                                                      | CSV export (see §10.1).                                                                     |

### 14.4 Pagination

Keyset, opaque base64url cursor `{"t":timestamp,"i":id}`; `test_timestamp DESC, id DESC`; `cursor` + `limit`; `meta.cursor`/`nextCursor`, `meta.hasMore`, or `feedCursor`/`hasMoreFeed`. Malformed cursor → treated as page 1. Feed sorting `FIELD(status…) & ABS(Δ%) DESC`. **Dashboard feed keyset** `(statusRank, absPct, id)`; Results Matrix isn't paginated.

---

## 15. Configuration reference

### 15.1 `backend.conf` properties (all optional; `key = value`, `#`/`;` comments)

| Property                   | Maps to                                                                                        | Default                            |
| -------------------------- | ---------------------------------------------------------------------------------------------- | ---------------------------------- |
| `enable_backend_reporting` | `enableReporting` (`1`/`true`); *parsed; does not gate reads* (TAF core uses it for ingestion) | `true` if unset; example ships `0` |
| `backend_db_host`          | host                                                                                           | `127.0.0.1`                        |
| `backend_db_port`          | port                                                                                           | `3306`                             |
| `backend_db_name`          | database                                                                                       | `taf_backend`                      |
| `backend_db_user`          | user                                                                                           | `root`                             |
| `backend_db_pass`          | password                                                                                       | `taf`                              |
| `backend_db_ssl_ca`        | PEM CA file (read if exists)                                                                   | —                                  |
| `backend_db_ssl_cert`      | PEM cert file                                                                                  | —                                  |
| `backend_db_ssl_key`       | PEM key file                                                                                   | —                                  |
| `backend_timeout`          | connect timeout seconds                                                                        | `5`                                |
| `backend_retries`          | transient-error retries (extra attempts; exponential `50ms·2^n`)                               | `1`                                |

### 15.2 CLI / environment

| Name                                                                                                              | Effect                                                               |
| ----------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------- |
| `--config=/path/to/backend.conf`                                                                                  | config file path (argv; wins over env)                               |
| `TAF_BACKEND_CONF`                                                                                                | config file path env var                                             |
| `TAF_DB_HOST`, `TAF_DB_PORT`, `TAF_DB_NAME`, `TAF_DB_USER`, `TAF_DB_PASSWORD`, `TAF_DB_TIMEOUT`, `TAF_DB_RETRIES` | per-field env fallback **when no config file**                       |
| `TAF_ALLOW_BASELINE_PROMOTION`                                                                                    | `0`/`false` disables promote+demote; anything else / unset = enabled |
| `PORT` / `npm run dev -- -p N`, `HOSTNAME`                                                                        | Next.js server binding (framework)                                   |
| `NODE_ENV`                                                                                                        | Next.js (framework)                                                  |

**Defaults if nothing set:** `127.0.0.1:3306`, `taf_backend`, `root`/`taf`, timeout `5`, retries `1`, no TLS. **Config read once, cached; restart after changes.** `Configuration file not found: <abs path>` if path invalid. **DB pool:** `mysql2`, `connectionLimit 10`, `queueLimit 0`, `waitForConnections`, `dateStrings` (no TZ shifts), `supportBigNumbers` + `bigNumberStrings`, TLS `rejectUnauthorized: true`, transient-error retry on reads.

### 15.3 Per-run values read from the DB (not app config)

`pct_warning`(3)/`pct_fail`(5)/`pct_gain`(5)/`pct_duration_drift`(10); `workload_hash`; `is_baseline`; `baseline_notes`; `baseline_set_at`; `test_case_tag`; `comments`; `test_type`; `test_run_properties(_contents)`; resolved `db_config` params; `system_under_test`; `test_duration`; `thread_list`; `test_timestamp`.

---

## 16. Keyboard navigation & accessibility

**Run Browser table:** `ArrowDown`/`ArrowUp` move; `Home`/`End` first/last; `Space` toggle selection; `Enter` open Compare (if 2 selected; or if 1 selected + focus row, pair it with the focused row; otherwise no-op on the row); links inside rows are separately focusable; focus ring; `aria-selected`. **`Esc`** clears comparison selection (also in action bar). **Filters:** labeled controls, `aria-label`, datalist; **"Clear search text"**; `aria-label`s. **Compare action bar** labeled region. **Modals:** labeled, `aria-modal`, focus handling; **Esc** closes (triage; not while saving); **Cancel**; scrim-close; scroll-lock. **Triage** `role="radiogroup"`, `role="radio"`, `aria-checked`, `aria-labelledby`, `role="alert"`. **Chart:** `role="img"` + summary; **📊 View Data Table** full text table; screen-reader-only captions; legends; not color-only (glyphs, solid/dashed, shapes, labels); status badge `role="status"`. **Dashboard matrix:** keyboard-Tab-able cells; `aria-label`; sticky headers; stacked items. **Themes** don't break contrast targets. **Reduced data:** **Log Y**, variance, tables…

**Standards:** targets **WCAG 2.1 AA**; automated `axe-core` audits (`src/e2e/a11y.spec.tsx`) + workflow tests (`src/e2e/workflows.spec.tsx`, Vitest + Testing Library + jsdom). `html lang="en"`. `sr-only` text. `Escape` behaviors. `aria-*`. `:focus-visible`. **Screen-reader-friendly number/format** + `title` tooltips.

---

## 17. Troubleshooting

| Symptom                                                                                    | Likely cause & fix                                                                                                                                                                                                     |
| ------------------------------------------------------------------------------------------ | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `/api/health` `database: down` / 503                                                       | Wrong host/port/user/password; `backend.conf` not picked up; **`TAF_BACKEND_CONF`** same shell + absolute path; restart `npm run dev`; check MariaDB running, firewall, `bind-address`, port; `ECONNREFUSED`/timeouts. |
| Connects to wrong DB / `root`+`taf`                                                        | config path not picked up; set `TAF_BACKEND_CONF` (or `--config=`); `TAF_DB_*` ignored when a config file is set.                                                                                                      |
| `Configuration file not found`                                                             | wrong/relative path; use absolute.                                                                                                                                                                                     |
| `npm ci`/startup Node errors                                                               | Node < 22.12; `node -v`; upgrade.                                                                                                                                                                                      |
| Port 3000 in use                                                                           | `npm run dev -- -p 3001`; `npm run start:standalone` → `PORT`.                                                                                                                                                         |
| **Dashboard empty**                                                                        | no data in window; **All Time**; seed (`npm run db:reset`, `db:seed-history`); check `enable_backend_reporting`/backend ingestion in TAF.                                                                              |
| Run Browser **No benchmark data found** / filters match nothing                            | empty DB / filters too narrow; **Clear All Filters**; `npm run db:reset`.                                                                                                                                              |
| **No comparisons found matching active filters** / **No results match the active filters** | window too short / filters; widen; clear.                                                                                                                                                                              |
| **Workload Incompatibility Guard**                                                         | differing `workload_hash`; pick suggested compatible baseline; **Show Comparison Anyway (Opt-in)** (`force=true`); filter by Workload.                                                                                 |
| **Compare "Select Two Runs"** / not found / invalid id                                     | need `baseline`+`candidate` numeric existing ids.                                                                                                                                                                      |
| **Dashboard Telemetry Unavailable** / refresh failed                                       | DB error; auto-retry; "showing last successful data"; fix connection; check server logs.                                                                                                                               |
| **No metrics match the filter** / no config / no raw / no system                           | nothing recorded for run / filter too narrow; clear filter; untyped `metric_type` still shown on Run Detail, excluded from scoring.                                                                                    |
| **No matching baseline for Config Diff**                                                   | no compatible baseline (`workload_hash`, earlier, `is_baseline`); diff hidden.                                                                                                                                         |
| **Matrix no triage**                                                                       | `comparison_triage` table missing; add it (Path B).                                                                                                                                                                    |
| **Save triage fails `Failed to persist triage record (…)`**                                | `doesn't exist`→create table; **`INSERT command denied`**→`GRANT INSERT ON taf_backend.comparison_triage`; **foreign key**→bad `comparison_id` (report); engineer name required; invalid workflow status.              |
| **Promote/Demote/Tag fails**                                                               | `TAF_ALLOW_BASELINE_PROMOTION=0`; **UPDATE/EXECUTE** grants; `COMMENT required`; `INVALID_RUN_ID`; non-empty trimmed comment; tag ≤255; stored procedures present.                                                     |
| **Dump properties disabled**                                                               | no `test_run_properties_contents` recorded.                                                                                                                                                                            |
| **CSV export issues**                                                                      | compare export needs both ids; unpaired metrics dropped; raw cap 1000; **force** behavior; see §22.                                                                                                                    |
| **Stale data**                                                                             | 60 s poll; **Refresh**; filters refetch; page dynamic; hard reload; check DB.                                                                                                                                          |
| **Theme not persisting**                                                                   | `localStorage` blocked; `taf-theme`.                                                                                                                                                                                   |
| **Back link goes to `/` not my filters**                                                   | filters not in `from`; open Compare from a filtered view; stored URL needs same-origin `/`.                                                                                                                            |
| **Tests fail**                                                                             | query tests need reachable **seeded** DB (steps 3–4 & seeding); `npm run typecheck`, `lint`, `test`, `db:explain`.                                                                                                     |

---

## 18. Glossary

- **TAF** — Test Automation Framework (Perl; MariaDB Foundation). **taf_backend** — MariaDB DB. **`test_run` / `results` / `test_run_comparison` / `system_under_test` / `db_config` / `comparison_triage`** tables. **`do_compare()`** native procedure. **`set_baseline_with_comment` / `SetTestCaseTag` / `get_candidate_baselines`.**
- **Run** — one benchmark execution (`test_run`). **Candidate** vs **Baseline (Current Marker, `is_baseline`)**. **`baseline_notes`** audit comment. **`test_case_tag`** free-form label (≤255; Jira-style; TAF `--test-case-tag`). **`comments`** run comments.
- **Suite / test type / `test_name`.** **System / host** (`system_under_test`: CPU, cores, sockets, RAM, OS…). **DB maker / version.** **Test duration.** **Iterations** repeated measurements. **Threads** concurrency; **log₂** X-axis. **Metrics**: name, type (`primary`/`additional`/NULL), dimension, unit; **primary** scored; **additional** not scored; **paired** metrics.
- **`workload_hash`** — identity of workload shape; **compatibility guard**. **Metric value / raw diff / change %.** **`pctWarning` / `pctFail` / `pctGain` / `pctDurationDrift`.** **Six statuses.** **Max Delta / thread of max change.** **`force`.** **Compatible baseline.** **`storedComparison`.**
- **Single-run** vs **two-run** charts. **Variance bands** `[min,max]`. **Small Multiples.** **Data table.** **Direction**. **Threshold bands.**
- **Results Matrix**, **Regression Feed**, **Triage**, **workflow status**, **engineer attribution**, **Baseline Coverage**, **Suite Health**, **System Inventory**, **Multi-Host warning**, **Live**, **keyset pagination**.
- **Current Marker** — UI name for baseline. **Slot B / Slot C** (selection) vs `is_baseline`.
- **CSV / properties dump.** **Standalone.** **Read-only header (gated)** vs **optional writes.** **WCAG 2.1 AA.** **`TAF_BACKEND_CONF` / `backend.conf`.**

---

## 19. For administrators & operators

- **Deploy:** copy `web/`; `npm ci`; `npm run build`; `npm run start` or `npm run start:standalone`; point `TAF_BACKEND_CONF` (or `--config=`) at a readable `backend.conf`; ensure DB reachable + schema + `comparison_triage`. No Docker. `output:'standalone'`. `scripts/prepare-standalone.mjs` runs `postbuild`. `GET /api/health` for liveness.
- **Secure:** no built-in auth → network/firewall/reverse proxy + TLS; **DB least privilege**: `SELECT` + optional `INSERT comparison_triage` + optional baseline/tag; `TAF_ALLOW_BASELINE_PROMOTION=0`; **don't expose write grants** if you want pure read-only; `backend.conf` secret handling; `rejectUnauthorized`. Understand the app **isn't strictly read-only** (§13).
- **Data quality:** nothing here creates runs; ingestion is TAF core. Populate `comparison_triage` for triage. Multiple baselines allowed. Unpaired/unknown-metric runs reduce comparability; **workload hash** discipline. `KNOWN issue`: proposed index `KEY idx_test_run_timestamp (test_timestamp)` for >100k runs (`DECISIONS.md` #10; not applied). Duration drift. No DDL by app.
- **Operate:** dashboard **60 s** polling; pause; `db:explain`; `backend_retries`; logs; **500** request ids; "keep last good data."
- **License/attribution:** GPLv2+; see §23.

---

## 20. For developers & contributors

**Stack:** Next.js 16 App Router, React 19, TypeScript strict, Tailwind 4, Zustand, `mysql2`, `zod`, `d3-scale`, `d3-shape`. **Location:** `libs/reporter_libs/backend/backend_reporters/web/`. **Pages** under `src/app/**/page.tsx`; **API** `src/app/api/**/route.ts`; **components** `src/components/**`; **shared** `src/lib/**` (`domain`, `db/queries`, `api`, `config`, `charts`, `navigation`, `themes`), `src/stores`, `src/contexts`. **`src/app/layout.tsx`.** DB queries `src/lib/db/queries/*`. Parity `classifyChangePct` + `computeComparison`. **No changes outside `web/`.**

**npm scripts** (`package.json`): `dev`, `build` (+`postbuild` `prepare-standalone`), `start`, `start:standalone`, `lint`, `test` (Vitest), `typecheck`, `db:reset`, `db:seed-history`, `db:recompute-comparisons`, `db:explain`.

**Packaging & tooling:** `package.json` has no `main`. `eslint` **`^10.16.0`** (not deprecated `eslint@9.39.5`; `eslint-config-next@16.4.6` peer `eslint>=9` but bundled `eslint-plugin-{import,react,jsx-a11y}` peer `eslint<=9`). **`web/.npmrc` `legacy-peer-deps=true`** → `npm ci` warning-free, `0 vulnerabilities`; peers not auto-installed, so **`@testing-library/dom@^10`** + **`vite@^8.4.1`** explicit. **`axe-core@^4.14.1`**. `package-lock.json` committed; `npm ci` verified. `vitest` `setupFiles`, `onConsoleLog`, `@testing-library/dom`, `@vitejs/plugin-react`.
**Verification (PR):** `npm run typecheck`, `npm run lint`, `npm test`, `npm run build`, `npm run db:explain`. **Tests:** Vitest + Testing Library + jsdom; `*.spec.ts(x)` unit/parity/pagination; `src/e2e/workflows.spec.tsx`; `src/e2e/a11y.spec.tsx` axe WCAG 2.1 AA. **`vitest.config.ts` `setupFiles: ['./vitest.setup.ts']`** + `globals`; **`vitest.setup.ts`** sets `IS_REACT_ACT_ENVIRONMENT=true`; stubs `HTMLCanvasElement.prototype.getContext`→`null` (jsdom has no canvas; a11y `color-contrast` disabled; silences `Not implemented`). a11y renders via `await act(async()=>{render(...)})` + `await act(async()=>{})` flush before/after `axe.run` (no `not wrapped in act(...)`); **`color-contrast` disabled** (jsdom lacks layout). `npm test` output is clean (14/104). **Seeding** for query tests. **Parity** vs `create_backend.sql`. **Golden rules:** zero Perl impact; **read-only-core + narrow writes** (see §13/§22); standalone/no-Docker; native `backend.conf`; **exact `do_compare()` parity**; complement reporters; **never guess metric direction**; keyset pagination; **GPLv2+ header** on every new file; **WCAG 2.1 AA**; explicit labels; no nested interactive; accessible tables; commit format + `Signed-off-by`. **Contributing:** see `CONTRIBUTING.md`. **Architecture decisions:** `DECISIONS.md`. **Setup/feedback:** `SETUP.md`. **Schema proposal:** `SCHEMA_PROPOSAL.md`. **Performance:** `performance.md`. **AGENTS.md** notes the local Next.js version has breaking changes; read `node_modules/next/dist/docs/`.

---

## 21. Companion documentation

This README consolidates everything; the following **companion files** ship in the repo (nothing here removes them):

| File                                                                             | Contents                                                                                                                                                                                                                                                                                                                                          |
| -------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **`README.md`** (this file, `web/`)                                              | complete user guide + pages + API + config + semantics + troubleshooting                                                                                                                                                                                                                                                                          |
| **`SETUP.md`** (repo root)                                                       | ~15-min setup + DB grants + demo data + **Results Matrix & triage** tour + troubleshooting + **feedback template** (links here); note it references `web-frontend` branch & `[README.md](README.md)`.                                                                                                                                             |
| **`CONTRIBUTING.md`** (`web/`)                                                   | contributor rules, **read-only** claim, standalone, GPLv2+ headers, `do_compare()` parity, verification checklist, WCAG 2.1 AA, commit format. *(See §22 re read-only.)*                                                                                                                                                                          |
| **`DECISIONS.md`** (`web/`)                                                      | ADR: location, standalone/no-Docker, `backend.conf`, **read-only-core + minimal writes** (#4, corrected), `do_compare()` parity (#5, `ORDER BY ABS(change_pct) DESC`; see §22), coexistence, scalable dashboard, license, D3/Chart.js coexistence, dashboard aggregation + `idx_test_run_timestamp` proposal, accessibility/testing. *(See §22.)* |
| **`SCHEMA_PROPOSAL.md`** (`web/`)                                                | proposal: `metric_direction` `higher_is_better`/`lower_is_better`; never-guess-direction mitigation; threshold bands; upstream `SCHEMA_PROPOSAL`.                                                                                                                                                                                                 |
| **`performance.md`** (`web/`)                                                    | Phase-4 perf report: datasets, server aggregation, memoization, render timings, bundle sizes.                                                                                                                                                                                                                                                     |
| **`AGENTS.md`** (`web/`)                                                         | "not the Next.js you know"; read bundled Next.js docs.                                                                                                                                                                                                                                                                                            |
| TAF core `README.md` / `SETUP.md` (repo root / `libs/reporter_libs/backend/...`) | TAF itself; `create_backend.sql`; `backend.conf`; `backend_reporting`; `test_case_tag`; `db_config`; `do_compare`; `set_baseline_with_comment`; `SetTestCaseTag`.                                                                                                                                                                                 |

---

## 22. Notes on documentation accuracy

Where sources disagree with shipped code, **code wins**. Findings while compiling this README:

1. **"Strictly read-only" vs actual writes.** The shipped code reads with `SELECT` and performs a small set of explicit, optional curation writes: `CALL set_baseline_with_comment`, direct `UPDATE test_run` (demote), `CALL SetTestCaseTag`, `INSERT INTO comparison_triage`. No DDL, no `insert_*`, no bulk edits, no deletes of benchmark data. We document actual behavior. **`TAF_ALLOW_BASELINE_PROMOTION=0`** disables promote/demote; **DB grants** (`SELECT` only) enforce pure read-only; the header **"Read-Only"** badge is a UI hint, not enforcement. No other writes exist. (Earlier versions of `CONTRIBUTING.md`/`DECISIONS.md`/this README claimed strict read-only; `CONTRIBUTING.md` rule 2, `DECISIONS.md` #4, `SETUP.md`, and this README have been corrected, and `DECISIONS.md` #5 / `CONTRIBUTING.md` corrected to `ABS(change_pct)`.)
2. **Max-change criterion.** **Actual `do_compare()` (SQL) and this app use `ORDER BY ABS(change_pct) DESC`** + deterministic tie-break (`threads`, then `metric_name`); `maxChangeValue`/`max_change_value` is the **raw diff at that row**. The branch's `create_backend.sql` changes `ORDER BY ABS(raw_diff) DESC`→`ORDER BY ABS(change_pct) DESC`, restoring parity. Older `CONTRIBUTING.md`/`DECISIONS.md` wording `ABS(raw_diff)` has been corrected. `test_run_comparison` rows written before that change keep the old raw-diff maximum; run **`npm run db:recompute-comparisons -- --apply`** to refresh them (the dashboard reads those stored rows, while Compare recomputes). (Single per-metric max in chart uses max-|Δ%| within metric.)
3. **Compare CSV `force`.** `/api/compare/export` accepts a `force` query param but doesn't read it; it always calls `computeComparison(..., {force:true})`; incompatible exports still happen with a warning comment. UI always uses it; incompatible Compare UI itself is hidden unless `force=true`.
4. **No `engineer` on baseline promote.** `set_baseline_with_comment` has no such param; only **triage `engineer`** is persisted (in `comparison_triage`). (Applies shipped removal of `engineer` from `PromoteBaselineButton` + `POST /api/runs/[id]/baseline`.)
5. **Suite Health "Avg Delta"** renders `medianChangePct`. **Timeline "Parity"** = `parCount` (PAR+PAR-+PAR). **"Read-Only" badge** gated on `TAF_ALLOW_BASELINE_PROMOTION=0/false`; hint, not full enforcement (triage/tag still write). **"Baseline Coverage `Paired …`"** counts candidates paired with a baseline. **Dashboard "custom days"** min 1 in UI; `0`=all-time via preset/URL.
6. **`SETUP.md` location** repo root vs `web::SETUP.md` header; link to `README.md`. **Clone URL/branch** in `SETUP.md` (`github.com/gerardo-fontes/TAF`, `web-frontend`); TAF core README uses `<TBA>`. **`npm start`** = `next start`; standalone = `npm run start:standalone` / `node .next/standalone/server.js`.
7. **`backend_reporting`** vs **`enable_backend_reporting`**: TAF core uses `backend_reporting=1` for ingestion; the **app** reads `enable_backend_reporting` but does **not** gate reads on it.
8. **`npm run db:reset`** "adds synthetic data; does **not** wipe." `db:seed-history` **appends**. `create_backend.sql` **`DROP DATABASE`** — **destructive**.
9. **Metric scope:** scoring primary-only; **Detail + Compare chart/matrix** show all metrics. **CSV compare export** = scored rows; **CSV run export** = all. **`storedComparison`** separate. **Unpaired dropped.**
10. **read-only posture corrected** in `CONTRIBUTING` rule 2 / `DECISIONS` #4 / `SETUP` / this README (see #1); `ABS(change_pct)` corrected (see #2). **Older original `web/README.md`** also listed `db:reset`/`db:explain` etc.; this README **supersedes** it and adds pages, sections, triage, curation, config, API, keyboard, a11y, troubleshooting; **no separate original content was dropped**; companion docs still authoritative for their depth.

---

## 23. License & attribution

**Test Automation Framework (TAF)** — maintained by the **MariaDB Foundation**. **Copyright (c) 2025-2026 MariaDB Foundation, Jonathan "jeb" Miller and Gerardo Fontes.** Web Frontend attribution per `DECISIONS.md` #8. **License: GNU GPL v2 or later (GPLv2+)**; every source file carries the header; `LICENSE` at repo root. No warranty. This app is part of TAF; same terms. Contributions per `CONTRIBUTING.md` (DCO `Signed-off-by`). Full license: https://www.gnu.org/licenses/ .
