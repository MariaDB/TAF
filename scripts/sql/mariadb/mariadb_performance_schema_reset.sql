-- ============================================================================
-- MariaDB Performance Schema Reset
--
-- Purpose:
--     Reset accumulated Performance Schema statistics immediately before a
--     measured test iteration.
--
-- Notes:
--     Performance Schema remains enabled and configured.
--     Only accumulated history and summary statistics are cleared.
-- ============================================================================

CALL sys.ps_truncate_all_tables(FALSE);