'use client';

/**
 * #############################################################################
 * # web::src::contexts::BaselineAliasContext.tsx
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


import React, { createContext, useContext } from 'react';

export const DEFAULT_BASELINE_ALIAS = 'Current Marker';

const BaselineAliasContext = createContext<string>(DEFAULT_BASELINE_ALIAS);

export function BaselineAliasProvider({
  baselineAlias = DEFAULT_BASELINE_ALIAS,
  children,
}: {
  baselineAlias?: string;
  children: React.ReactNode;
}) {
  return (
    <BaselineAliasContext.Provider value={baselineAlias || DEFAULT_BASELINE_ALIAS}>
      {children}
    </BaselineAliasContext.Provider>
  );
}

export function useBaselineAlias(): string {
  return useContext(BaselineAliasContext);
}