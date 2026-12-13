/**
 * #############################################################################
 * # web::src::lib::domain::types.ts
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
 * # Core domain interfaces, DTOs, and query response models for the TAF frontend.
 * #############################################################################
 */

import type { ComparisonStatus, Thresholds } from './status';
export type { ComparisonStatus, Thresholds };

export interface SystemUnderTest {
  id: string; // BIGINT string
  hostName: string;
  cpuModel: string;
  cpuCount: number;
  coreCount: number;
  socketCount: number;
  ramGb: number;
  ramRaw: string;
  osName: string;
  osVersion: string;
  osKernel: string;
  osArch: string;
  systemHash: string;
  createdAt?: string;
}

export interface DbConfigParam {
  parameterName: string;
  parameterValue: string;
}

export interface DbConfigSet {
  id: string;
  configName: string;
  configHash: string;
  createdAt?: string;
  parameters: DbConfigParam[];
}

export interface RunSummary {
  id: string;
  testName: string;
  systemId: string;
  hostName: string;
  cpuModel: string;
  suiteName: string;
  suiteVersion?: string;
  dbMaker: string;
  dbEngine: string;
  dbVersion: string;
  testCaseTag?: string | null;
  workloadHash?: string;
  isBaseline: boolean;
  baselineNotes?: string | null;
  testTimestamp: string;
  testDuration?: number;
  threadList?: string;
  threads: number[];
  resultCount: number;
  comparisonCount: number;
  iterationCount?: number;
}

export interface RunDetail extends RunSummary {
  tafHarnessName?: string;
  tafHarnessVersion?: string;
  clientProgram?: string;
  clientVersion?: string;
  dbUser?: string;
  dbPort?: number;
  databaseUnderTest?: string;
  configId?: string;
  config?: DbConfigSet;
  system?: SystemUnderTest;
  pctWarning: number;
  pctFail: number;
  pctGain: number;
  pctDurationDrift: number;
  testType?: string;
  comments?: string;
  testRunProperties?: string | null;
  testRunPropertiesContents?: string | null;
  autogenTags?: Record<string, unknown> | null;
  metadata?: Record<string, unknown> | null;
}

export interface MetricDescriptor {
  metricName: string;
  metricType: string | null;
  metricDimension: string | null;
  metricUnit: string | null;
}

export interface SeriesPoint {
  threads: number;
  avgValue: number;
  minValue: number;
  maxValue: number;
  stdDev: number;
  iterationsCount: number;
  unit: string;
}

export interface MetricSummaryRow {
  metricName: string;
  metricType: string | null;
  metricDimension: string | null;
  metricUnit: string | null;
  threads: number;
  count: number;
  minValue: number;
  maxValue: number;
  avgValue: number;
  stdDev: number;
}

export interface RawResultRow {
  iteration: number;
  threads: number;
  metricName: string;
  metricType: string | null;
  metricDimension: string | null;
  metricUnit: string | null;
  value: number;
}

export interface ComparisonDeltaRow {
  threads: number;
  metricName: string;
  baselineValue: number;
  candidateValue: number;
  rawDiff: number;
  changePct: number;
  metricUnit?: string;
  isMaxDelta?: boolean;
  baselineMin?: number;
  baselineMax?: number;
  baselineStdDev?: number;
  candidateMin?: number;
  candidateMax?: number;
  candidateStdDev?: number;
  iterationsCount?: number;
}

export interface ComparisonResult {
  baselineId: string;
  candidateId: string;
  compatible: boolean;
  incompatibleReason?: string;
  status: ComparisonStatus;
  thresholds: Thresholds;
  threadOfMaxChange: number;
  maxChangePct: number;
  maxChangeValue: number;
  baselineValueAtMax: number;
  candidateValueAtMax: number;
  rows: ComparisonDeltaRow[];
  storedComparison?: {
    id: string;
    status: ComparisonStatus;
    threadOfMaxChange: number;
    maxChangePct: number;
    maxChangeValue: number;
  } | null;
}

export interface DashboardRollup {
  status: ComparisonStatus;
  count: number;
  pctOfTotal: number;
}

export interface DashboardFeedItem {
  comparisonId: string;
  baselineRunId: string;
  candidateRunId: string;
  status: ComparisonStatus;
  threadOfMaxChange: number;
  maxChangePct: number;
  createdAt: string;
  candidateTestName: string;
  suiteName: string;
  dbMaker: string;
  dbVersion: string;
  testCaseTag?: string | null;
  hostName: string;
  baselineTestName: string;
  baselineTimestamp: string;
}

export interface DashboardDailyTimelinePoint {
  date: string;
  totalRuns: number;
  comparisonCount: number;
  regressedCount: number;
  warningCount: number;
  parCount: number;
  gainCount: number;
}

export interface DashboardSuiteHealth {
  suiteName: string;
  runCount: number;
  comparisonCount: number;
  regressedCount: number;
  warningCount: number;
  medianChangePct: number;
}

export interface DashboardSystemInventoryItem {
  systemId: string;
  hostName: string;
  cpuModel: string;
  architecture: string;
  totalRamGb: number;
  runCount: number;
}

export interface DashboardBaselineCoverage {
  totalRuns: number;
  baselineRunsCount: number;
  candidateWithBaselineCount: number;
  candidateWithoutBaselineCount: number;
  coveragePct: number;
}

/**
 * Workflow triage states selectable by engineers on a dashboard result cell
 * (DashboardResultsTable). Persisted in the `comparison_triage` table.
 */
export const WORKFLOW_STATUSES = [
  'Investigating',
  'Reproduced',
  'Documented',
  'Fix In Progress',
  'Fixed',
  'Blocked',
  'Decided to Leave As Is',
] as const;

export type WorkflowStatus = (typeof WORKFLOW_STATUSES)[number];

/**
 * One comparison record for the Dashboard Results Matrix table:
 * rows = candidate runs, columns = days in the active time window.
 */
export interface DashboardResultRow {
  comparisonId: string;
  baselineRunId: string;
  candidateRunId: string;
  status: ComparisonStatus;
  threadOfMaxChange: number;
  maxChangePct: number;
  /** Candidate run test timestamp (raw DATETIME string, dateStrings mode). */
  createdAt: string;
  candidateTestName: string;
  suiteName: string;
  dbMaker: string;
  dbVersion: string;
  testCaseTag?: string | null;
  hostName: string;
  baselineTestName: string;
}

/**
 * Latest engineer triage entry (comment + workflow action) attached to a
 * comparison, as stored in the `comparison_triage` table.
 */
export interface TriageEntry {
  id: string;
  comparisonId: string;
  engineer: string;
  comment: string;
  workflowStatus: WorkflowStatus;
  updatedAt: string;
}

export interface DashboardFilters {
  days?: number;
  suite?: string;
  host?: string;
  dbVersion?: string;
  workloadHash?: string;
  tag?: string;
  severity?: string;
  cursor?: string | null;
  limit?: number;
}

export interface DashboardData {
  timeWindowDays: number;
  filters: DashboardFilters;
  rollups: DashboardRollup[];
  feed: DashboardFeedItem[];
  feedCursor: string | null;
  hasMoreFeed: boolean;
  totalComparisons: number;
  multiHostWarning: boolean;
  distinctHostsCount: number;
  dailyTimeline: DashboardDailyTimelinePoint[];
  suiteHealth: DashboardSuiteHealth[];
  systemInventory: DashboardSystemInventoryItem[];
  baselineCoverage: DashboardBaselineCoverage;
  /** All filtered comparisons for the results matrix (DashboardResultsTable). */
  resultRows?: DashboardResultRow[];
  /** Latest engineer triage entries keyed by comparison id. */
  triageByComparison?: Record<string, TriageEntry>;
  /**
   * Dropdown options for the filter bar, scoped to the active Time Window so
   * only values present in the available runs can be selected.
   */
  facets: RunFacets;
}

export interface SystemFacet {
  id: string;
  hostName: string;
  cpuModel: string;
  architecture: string;
  totalRamGb: number;
  runCount: number;
}

export interface WorkloadHashFacet {
  workloadHash: string;
  suiteName: string;
  runCount: number;
}

export interface RunFacets {
  suites: Array<{ name: string; count: number }>;
  dbMakers: string[];
  dbVersions: string[];
  systems: SystemFacet[];
  workloadHashes: WorkloadHashFacet[];
  tags: string[];
  testTypes: string[];
  totalRuns: number;
}

