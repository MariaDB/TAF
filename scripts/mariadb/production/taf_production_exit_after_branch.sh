#!/bin/bash

###############################################################################
# taf_production_exit_after_branch.sh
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
# You should have received a copy of the GNU General Public License
# along with this program; if not, write to the Free Software
# Foundation, Inc., 51 Franklin St, Fifth Floor, Boston, MA 02110-1335
#
# Licensed under the GNU General Public License, version 2 or later (GPLv2+).
# See https://www.gnu.org/licenses/ for details.
#
# PURPOSE:
#     Request a clean exit from the TAF continuous production change detection
#     driver after the currently active branch completes.
#
# BEHAVIOR:
#     - Creates the production_exit_after_branch sentinel file in the TAF root.
#     - The production driver continues all remaining workloads for the active
#       branch.
#     - After the active branch completes, the production driver detects and
#       removes the sentinel and exits cleanly before starting another branch.
#
# USAGE:
#     ./taf_production_exit_after_branch.sh
###############################################################################

set -u

#-------------------------------------------------------------------------------
# TAF Installation
#-------------------------------------------------------------------------------

TAF_ROOT="/home/jeb/taf-perl"
EXIT_FILE="$TAF_ROOT/production_exit_after_branch"

#-------------------------------------------------------------------------------
# Request Production Exit After Current Branch
#-------------------------------------------------------------------------------

if [ ! -d "$TAF_ROOT" ]; then
    echo "ERROR: TAF root directory does not exist: $TAF_ROOT"
    exit 1
fi

if ! touch "$EXIT_FILE"; then
    echo "ERROR: Unable to create production exit file: $EXIT_FILE"
    exit 1
fi

echo
echo "TAF production exit after current branch requested."
echo "Exit file: $EXIT_FILE"
echo
echo "The current branch will complete all remaining workloads before the"
echo "production change detection driver exits."
echo

exit 0
