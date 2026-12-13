#!/bin/bash

###############################################################################
# taf_production_exit_asap.sh
#
# Created: November 2026
# Last Modified: December 2026
# Version: 1.1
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
#     Request an as-soon-as-possible clean exit from the TAF continuous
#     production change detection driver.
#
# BEHAVIOR:
#     - Creates the production_exit_asap sentinel file in the TAF root.
#     - The currently executing TAF invocation is allowed to complete.
#     - The production driver detects and removes the sentinel before starting
#       another workload, then exits cleanly.
#
# USAGE:
#     ./taf_production_exit_asap.sh
###############################################################################

set -u

#-------------------------------------------------------------------------------
# TAF Installation
#-------------------------------------------------------------------------------

TAF_ROOT="/home/jeb/taf-perl"
EXIT_FILE="$TAF_ROOT/production_exit_asap"

#-------------------------------------------------------------------------------
# Request Production Exit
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
echo "TAF production as-soon-as-possible exit requested."
echo "Exit file: $EXIT_FILE"
echo
echo "The current TAF invocation will complete before the production"
echo "change detection driver exits."
echo

exit 0
