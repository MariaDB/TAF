/**
 * #############################################################################
 * # web::src::app::api::runs::[id]::tag::route.ts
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

import { NextRequest } from 'next/server';
import { z } from 'zod';
import { setTestCaseTag, getRunById } from '@/lib/db/queries/runs';
import { apiSuccess, apiError } from '@/lib/api/envelope';

const BodySchema = z.object({
  tag: z
    .string()
    .trim()
    .max(255, 'Test case tag must be 255 characters or fewer'),
});

export async function POST(
  request: NextRequest,
  { params }: { params: Promise<{ id: string }> }
) {
  const { id } = await params;

  if (!id || !/^\d+$/.test(id)) {
    return apiError('INVALID_RUN_ID', 'Run ID must be a numeric integer string', null, 400);
  }

  let body: unknown;
  try {
    body = await request.json();
  } catch {
    return apiError('INVALID_BODY', 'Request body must be JSON', null, 400);
  }

  const parsed = BodySchema.safeParse(body);
  if (!parsed.success) {
    return apiError('INVALID_TAG_PAYLOAD', 'Invalid test case tag payload', parsed.error.format(), 400);
  }

  try {
    await setTestCaseTag(id, parsed.data.tag);
    const run = await getRunById(id);
    if (!run) {
      return apiError('RUN_NOT_FOUND', `Test run with ID #${id} not found`, null, 404);
    }
    return apiSuccess(run);
  } catch (err: any) {
    return apiError('SET_TEST_CASE_TAG_FAILED', 'Failed to update test case tag', err?.message, 500);
  }
}
