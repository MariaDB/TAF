#!/bin/bash

###############################################################################
# taf_fix_executable_permissions.sh
#
# Created: November 2026
# Last Modified: November 2026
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
# You should have received a copy of the GNU General Public License
# along with this program; if not, write to the Free Software
# Foundation, Inc., 51 Franklin St, Fifth Floor, Boston, MA 02110-1335
#
# Licensed under the GNU General Public License, version 2 or later (GPLv2+).
# See https://www.gnu.org/licenses/ for details.
#
# PURPOSE:
#     Apply required executable permissions to files in a TAF distribution
#     before committing, publishing, or packaging the framework.
#
# USAGE:
#     ./taf_fix_executable_permissions.sh ./taf-perl
#
# NOTES:
#     - The TAF root directory is supplied as the first argument.
#     - Paths in EXECUTABLE_FILES are relative to the TAF root.
#     - All *.sh files under EXECUTABLE_SH_DIRS are made executable.
#     - Missing required files or directories are treated as errors.
#     - Executable files are set to mode 0755.
###############################################################################

set -u

#-------------------------------------------------------------------------------
# Input
#-------------------------------------------------------------------------------

TAF_ROOT="${1:-}"

if [ -z "$TAF_ROOT" ]; then
    echo "ERROR: TAF root directory was not supplied."
    echo
    echo "Usage:"
    echo "    $0 <taf-root-directory>"
    echo
    echo "Example:"
    echo "    $0 ./taf-perl"
    exit 1
fi

if [ ! -d "$TAF_ROOT" ]; then
    echo "ERROR: TAF root directory does not exist: $TAF_ROOT"
    exit 1
fi

TAF_ROOT="$(cd "$TAF_ROOT" && pwd)"

#-------------------------------------------------------------------------------
# Required Individual Executables
#-------------------------------------------------------------------------------

EXECUTABLE_FILES=(
    # BMK sysbench
    "client_source/BMK/sysbench-1.1-mysql80-ssl111L-arm64"
    "client_source/BMK/sysbench-1.1-mysql80-ssl111L-x64"

    # HammerDB 5.0
    "client_source/hammerdb/HammerDB-5.0/hammerdbcli"
    "client_source/hammerdb/HammerDB-5.0/agent/agent"

    # HammerDB 6.0
    "client_source/hammerdb/HammerDB-6.0/hammerdbcli"
    "client_source/hammerdb/HammerDB-6.0/agent/agent"

    # sysbench-lua
    #"client_source/sysbench-lua/sysbench"
)

#-------------------------------------------------------------------------------
# Required Executable Shell-Script Trees
#-------------------------------------------------------------------------------

# Every *.sh file anywhere beneath these directories is executable.
EXECUTABLE_SH_DIRS=(
    "scripts"
    "properties/mariadb/profiles"
    "libs/reporter_libs/backend"
)

#-------------------------------------------------------------------------------
# Apply Individual Executable Permissions
#-------------------------------------------------------------------------------

echo
echo "TAF executable permission update"
echo "TAF root: $TAF_ROOT"
echo

echo "Applying permissions to required executables..."
echo

for file in "${EXECUTABLE_FILES[@]}"; do
    path="$TAF_ROOT/$file"

    if [ ! -f "$path" ]; then
        echo "ERROR: Required executable does not exist:"
        echo "       $file"
        exit 1
    fi

    if ! chmod 755 "$path"; then
        echo "ERROR: Unable to set executable permission:"
        echo "       $file"
        exit 1
    fi

    echo "0755  $file"
done

#-------------------------------------------------------------------------------
# Apply Shell-Script Permissions
#-------------------------------------------------------------------------------

echo
echo "Applying permissions to shell scripts..."
echo

for dir in "${EXECUTABLE_SH_DIRS[@]}"; do
    path="$TAF_ROOT/$dir"

    if [ ! -d "$path" ]; then
        echo "ERROR: Required shell-script directory does not exist:"
        echo "       $dir"
        exit 1
    fi

    while IFS= read -r -d '' file; do
        if ! chmod 755 "$file"; then
            echo "ERROR: Unable to set executable permission:"
            echo "       ${file#"$TAF_ROOT/"}"
            exit 1
        fi

        echo "0755  ${file#"$TAF_ROOT/"}"
    done < <(
        find "$path" \
            -type f \
            -name '*.sh' \
            -print0
    )
done

echo
echo "TAF executable permissions applied successfully."
echo

exit 0