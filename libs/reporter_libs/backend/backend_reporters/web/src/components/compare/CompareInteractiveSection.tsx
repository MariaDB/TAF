'use client';

/**
 * #############################################################################
 * # web::src::components::compare::CompareInteractiveSection.tsx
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


import React, { useMemo, useState } from 'react';
import { StatusBadge } from './StatusBadge';
import { ThreadScalingChart } from './ThreadScalingChart';
import { DeltaTable } from './DeltaTable';
import type { ComparisonDeltaRow, Thresholds } from '@/lib/domain/types';

interface CompareInteractiveSectionProps {
  status: string;
  thresholds: Thresholds;
  baselineId: string;
  baselineName: string;
  candidateName: string;
  threadOfMaxChange: number;
  maxChangePct: number;
  maxChangeValue: number;
  maxMetricName?: string;
  maxMetricUnit?: string;
  chartRows: ComparisonDeltaRow[];
  comparisonRows: ComparisonDeltaRow[];
}

export function CompareInteractiveSection({
  status,
  thresholds,
  baselineId,
  baselineName,
  candidateName,
  threadOfMaxChange,
  maxChangePct,
  maxChangeValue,
  maxMetricName,
  maxMetricUnit,
  chartRows,
  comparisonRows,
}: CompareInteractiveSectionProps) {
  const metrics = useMemo(() => {
    const set = new Set<string>();
    for (const r of chartRows) set.add(r.metricName);
    return Array.from(set);
  }, [chartRows]);

  const [selectedMetric, setSelectedMetric] = useState<string>(() => {
    if (metrics.includes('tpmC')) return 'tpmC';
    if (metrics.includes('TPS')) return 'TPS';
    if (metrics.includes('QPS')) return 'QPS';
    return metrics[0] || '';
  });

  // Keep selected metric valid when metrics change
  const activeMetric = metrics.includes(selectedMetric) ? selectedMetric : metrics[0] || '';

  const selectedMaxRow = useMemo(() => {
    const rows = chartRows.filter((r) => r.metricName === activeMetric);
    if (rows.length === 0) return null;
    let max = rows[0];
    let maxAbs = Math.abs(rows[0].changePct);
    for (const r of rows.slice(1)) {
      const cur = Math.abs(r.changePct);
      if (cur > maxAbs) {
        maxAbs = cur;
        max = r;
      }
    }
    return max;
  }, [chartRows, activeMetric]);

  return (
    <>
      <StatusBadge
        status={status as any}
        thresholds={thresholds}
        baselineId={baselineId}
        maxChangePct={selectedMaxRow ? selectedMaxRow.changePct : maxChangePct}
        maxChangeValue={selectedMaxRow ? selectedMaxRow.rawDiff : maxChangeValue}
        threadOfMaxChange={selectedMaxRow ? selectedMaxRow.threads : threadOfMaxChange}
        metricName={selectedMaxRow ? selectedMaxRow.metricName : maxMetricName}
        metricUnit={selectedMaxRow ? selectedMaxRow.metricUnit : maxMetricUnit}
      />
      <ThreadScalingChart
        rows={chartRows}
        thresholds={thresholds}
        baselineName={baselineName}
        candidateName={candidateName}
        threadOfMaxChange={selectedMaxRow ? selectedMaxRow.threads : threadOfMaxChange}
        selectedMetric={activeMetric}
        onMetricChange={setSelectedMetric}
      />
      <DeltaTable
        rows={chartRows}
        thresholds={thresholds}
        selectedMetric={activeMetric}
      />
    </>
  );
}