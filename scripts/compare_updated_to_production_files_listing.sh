#!/bin/bash
###############################################################################
# compare_updated_to_production_files_listing.sh
# Compare Updated TAF Files to a Production TAF Installation
#
# Created: December 2026
# Last Modified: December 2026
# Version: 1.0
#
# This file is part of the Test Automation Framework (TAF).
# Copyright (c) 2025-2026 MariaDB Foundation and Jonathan "jeb" Miller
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
# PURPOSE:
#     Provide a conservative file-level inventory for manually updating an
#     existing TAF production installation.
#
#     The updated TAF tree is authoritative for the comparison. Every regular
#     file in the updated tree is compared with the corresponding relative path
#     in the production tree.
#
#     Only files requiring operator consideration are displayed or written:
#
#         MISSING
#             The file exists in the updated TAF tree but does not exist at the
#             corresponding location in the production TAF tree.
#
#         DIFFERENT
#             The file exists in both trees, but the file contents differ.
#
#     Files that are identical are not listed.
#
#     Files that exist only in the production tree are intentionally ignored.
#     A production installation may contain host-specific configuration,
#     runtime state, logs, archives, credentials, or other files that are not
#     part of the updated TAF distribution.
#
# PRODUCTION UPDATE MODEL:
#     This script does not update production.
#
#     It does not copy, replace, remove, synchronize, or otherwise modify files
#     in either TAF tree.
#
#     Its purpose is to provide the operator with a review list during a
#     production maintenance period. The operator decides what action, if any,
#     should be taken for each MISSING or DIFFERENT file.
#
#     This deliberately avoids blindly overlaying an updated TAF distribution
#     onto an existing production installation where local configuration or
#     other intentional production differences may need to be preserved.
#
#     A normal maintenance workflow may first run the comparison without an
#     output file so the results can be reviewed on screen. The comparison can
#     then be run again with an output file to create a persistent maintenance
#     checklist for reviewing and updating production one file at a time.
#
# USAGE:
#
#     Display the comparison on screen:
#
#         compare_updated_to_production_files_listing.sh \
#             <updated_taf_directory> \
#             <production_taf_directory>
#
#     Write the comparison to a file:
#
#         compare_updated_to_production_files_listing.sh \
#             <updated_taf_directory> \
#             <production_taf_directory> \
#             <output_file>
#
#     Examples:
#
#         ./compare_updated_to_production_files_listing.sh \
#             ~/hold/taf-perl \
#             ~/taf-perl
#
#         ./compare_updated_to_production_files_listing.sh \
#             ~/hold/taf-perl \
#             ~/taf-perl \
#             ~/production_update_files.txt
#
# OUTPUT:
#     When no output file is supplied, MISSING and DIFFERENT entries are
#     written to standard output.
#
#     When an output file is supplied, the file is created or replaced and all
#     MISSING and DIFFERENT entries are written to that file.
#
#     Errors are always written to standard error and are not included in the
#     comparison output file.
#
#     Example comparison output:
#
#         MISSING    ./scripts/mariadb/production/taf_production_database_backup.sh
#         DIFFERENT  ./taf.pl
#         DIFFERENT  ./lib/TAF/BuildCommit.pm
#
#     No comparison output means that every regular file in the updated TAF
#     tree has an identical corresponding file in the production TAF tree.
#
#     No conclusion is made about files that exist only in production.
#
# EXIT STATUS:
#     0  Comparison completed successfully.
#     1  Invalid arguments, missing directories, unavailable commands, or
#        output-file creation failure.
###############################################################################

set -uo pipefail

#-------------------------------------------------------------------------------
# Usage
#-------------------------------------------------------------------------------

usage() {
    echo "Usage: $0 <updated_taf_directory> <production_taf_directory> [output_file]" >&2
}

#-------------------------------------------------------------------------------
# Input Validation
#-------------------------------------------------------------------------------

if [ "$#" -lt 2 ] || [ "$#" -gt 3 ]; then
    usage
    exit 1
fi

UPDATED_TAF="$1"
PRODUCTION_TAF="$2"
OUTPUT_FILE="${3:-}"

if [ ! -d "$UPDATED_TAF" ]; then
    echo "ERROR: Updated TAF directory does not exist: $UPDATED_TAF" >&2
    exit 1
fi

if [ ! -d "$PRODUCTION_TAF" ]; then
    echo "ERROR: Production TAF directory does not exist: $PRODUCTION_TAF" >&2
    exit 1
fi

if ! command -v find >/dev/null 2>&1; then
    echo "ERROR: Required command was not found: find" >&2
    exit 1
fi

if ! command -v cmp >/dev/null 2>&1; then
    echo "ERROR: Required command was not found: cmp" >&2
    exit 1
fi

#-------------------------------------------------------------------------------
# Output
#-------------------------------------------------------------------------------

if [ -n "$OUTPUT_FILE" ]; then
    if ! : > "$OUTPUT_FILE"; then
        echo "ERROR: Unable to create output file: $OUTPUT_FILE" >&2
        exit 1
    fi
fi

output() {
    if [ -n "$OUTPUT_FILE" ]; then
        printf '%s\n' "$*" >> "$OUTPUT_FILE"
    else
        printf '%s\n' "$*"
    fi
}

#-------------------------------------------------------------------------------
# Compare Updated TAF to Production
#-------------------------------------------------------------------------------

cd "$UPDATED_TAF" || {
    echo "ERROR: Unable to enter updated TAF directory: $UPDATED_TAF" >&2
    exit 1
}

while IFS= read -r -d '' file; do
    if [ ! -f "$PRODUCTION_TAF/$file" ]; then
        output "MISSING    $file"
        continue
    fi

    if ! cmp -s -- "$file" "$PRODUCTION_TAF/$file"; then
        output "DIFFERENT  $file"
    fi
done < <(
    find . -type f -print0
)

exit 0