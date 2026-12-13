/**
 * #############################################################################
 * # web::vitest.setup.ts
 * #
 * # This file is part of the Test Automation Framework (TAF).
 * # Copyright (c) 2025-2026 MariaDB Foundation, Jonathan "jeb" Miller and Gerardo Fontes
 * #
 * # Licensed under the GNU General Public License, version 2 or later (GPLv2+).
 * # See https://www.gnu.org/licenses/ for details.
 * #
 * # PURPOSE:
 * # Vitest global test setup. jsdom does not implement HTMLCanvasElement.getContext
 * # (no `canvas` package); axe-core has color-contrast disabled in a11y tests, so a
 * # null 2D context stub silences jsdom's "Not implemented" noise.
 * #############################################################################
 */

// Tell React it's in an `act`-capable test environment so state updates are checked.
(globalThis as { IS_REACT_ACT_ENVIRONMENT?: boolean }).IS_REACT_ACT_ENVIRONMENT = true;

if (typeof HTMLCanvasElement !== 'undefined') {
  // jsdom lacks canvas; tests don't render real pixels. Return null instead of
  // letting jsdom print "Not implemented: HTMLCanvasElement.getContext".
  Object.defineProperty(HTMLCanvasElement.prototype, 'getContext', { value: () => null, configurable: true });
}
