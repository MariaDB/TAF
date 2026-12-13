#!/bin/bash
###############################################################################
# taf_production_small_host_change_detection_driver.sh
# TAF Production Small Host Change Detection Driver
#
# Created: November 2026
# Last Modified: December 2026
# Version: 2.0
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
#     Continuously walk configured database source branches and run the TAF
#     production performance change-detection workload set against each
#     branch's current remote HEAD.
#
# WORKFLOW:
#     For each configured branch:
#
#         1. Run the bootstrap workload with:
#
#                --build-branch=<branch>
#                --commits=latest
#
#            TAF fetches the current branch HEAD, resolves the exact commit,
#            builds it, installs it, makes the installation active, initializes
#            the database, and runs the sysbench read workload.
#
#         2. Read the exact effective test-case tag written by
#            TAF::BuildCommit.
#
#         3. Pass that exact test-case tag to every remaining workload for the
#            branch.
#
#         4. Run all remaining workloads against the active database software
#            installation.
#
#         5. Select the binary-log workload appropriate for the branch:
#
#                MariaDB earlier than 12.3:
#                    traditional binary log
#
#                MariaDB 12.3 and newer:
#                    InnoDB-based binary log
#
#         6. Backup database if enabled 
#
#         7. Advance to the next configured branch.
#
#         8. After completing all branches:
#
#                - run production artifact retention
#                - optionally sleep
#                - begin the next production rotation
#
# DATABASE BACKUP:
#     When enabled, the production database backup script is run after each
#     branch attempt. The backup script owns dump creation, compression,
#     backup locations, validation, secondary-copy handling, and retention.
#
#     A backup failure is logged but does not prevent production from
#     continuing with the next configured branch.
#
# EXIT CONTROL:
#     The driver supports two clean exit modes.
#
#     Exit as soon as possible:
#
#         touch /home/jeb/taf-perl/production_exit_asap
#
#         The currently executing TAF invocation is allowed to finish. The
#         driver then removes the sentinel and exits before starting another
#         workload.
#
#     Exit after the current branch:
#
#         touch /home/jeb/taf-perl/production_exit_after_branch
#
#         The driver completes every remaining workload for the active branch,
#         removes the sentinel, and exits before starting the next branch.
#
#         This allows the configured branch list to be changed safely without
#         waiting for the final workload of the current branch to begin.
#
#     INT, TERM, and HUP signals request an as-soon-as-possible exit.
#
# LOGGING:
#     Each complete production rotation receives its own timestamped log:
#
#         taf-perl/logs/
#         production_run_rotation_N_YYYY_MM_DD_HH_MM_SS.log
#
#     Output is displayed on the terminal and written to the current rotation
#     log at the same time.
#
# RETENTION:
#     Production artifact directories are scanned after every complete
#     rotation. Top-level files and directories older than RETENTION_DAYS are
#     removed.
#
#     Logs are intentionally excluded from production retention.
#
# CPU CONTROL:
#     The driver configures the host for deterministic benchmark execution by
#     setting the CPU governor to performance and fixing the configured minimum
#     and maximum CPU frequency before production testing begins.
#
# NOTES:
#     - TAF is executed through Perl. taf.pl does not require executable
#       permissions.
#     - Production property files contain workload-specific configuration.
#     - Command-line arguments control branch-specific execution.
#     - The bootstrap workload establishes the active database installation.
#     - Subsequent workloads use that active installation.
#     - TAF::BuildCommit owns source-build identity.
#     - This driver does not independently resolve Git commits or construct
#       source-build test-case tags.
#     - The driver is intended to remain generic. A different production
#       workload set can be selected by changing PROP_DIR.
#     - A single-instance lock prevents multiple copies of this driver from
#       running concurrently.
#     - A failed bootstrap skips the remaining workloads for that branch.
#     - A missing, unreadable, empty, or invalid last-built-tag file skips the
#       remaining workloads for that branch.
#     - A later workload failure is logged but does not prevent the remaining
#       workloads or branches from being attempted.
###############################################################################

set -uo pipefail

#-------------------------------------------------------------------------------
# TAF Installation
#-------------------------------------------------------------------------------

TAF_ROOT="/home/jeb/taf-perl"
TAF_BIN="$TAF_ROOT/taf.pl"

# Production workload properties.
# Change this path to select a different production workload set.
PROP_DIR="$TAF_ROOT/properties/mariadb/production/small_hosts"

#-------------------------------------------------------------------------------
# Production Host Preflight
#-------------------------------------------------------------------------------

# Existing paths on filesystems that must have sufficient free space before
# another production branch is started.
PREFLIGHT_DISK_PATHS=(
    "/home/jeb"
    "/data"
)

# Do not begin another production branch when available space on any configured
# filesystem is below this threshold.
MIN_FREE_SPACE_GB=100

#-------------------------------------------------------------------------------
# Production Control
#-------------------------------------------------------------------------------

# Branches are processed continuously in this order.
BRANCHES=(
    "11.8"
    "12.3"
    "13.0"
    "13.1"
    "13.2"
)

# Exit after the active TAF invocation finishes and before another workload.
EXIT_ASAP_FILE="$TAF_ROOT/production_exit_asap"

# Finish the active branch, then exit before starting another branch.
EXIT_AFTER_BRANCH_FILE="$TAF_ROOT/production_exit_after_branch"

# Prevent multiple production drivers from running simultaneously.
LOCK_FILE="$TAF_ROOT/production_change_detection.lock"

# TAF::BuildCommit writes the exact effective build tag here.
LAST_BUILT_TAG_FILE="$TAF_ROOT/.taf_last_built_tag"

# Optional delay after completing one full branch rotation.
# Zero begins the next rotation immediately.
ROTATION_SLEEP_SECONDS=0

#-------------------------------------------------------------------------------
# Production Logging
#-------------------------------------------------------------------------------

# Directory containing production rotation logs.
LOG_DIR="$TAF_ROOT/logs"

# Current production rotation log.
# Set when each production rotation begins.
PRODUCTION_LOG=""

# Remove production rotation logs older than this many days.
LOG_RETENTION_DAYS=30

#-------------------------------------------------------------------------------
# Production Retention
#-------------------------------------------------------------------------------

# Remove top-level production artifacts older than this many days.
RETENTION_DAYS=7

# Directories maintained by production retention.
# Missing directories are logged and skipped.
#
# Logs are intentionally not included.
RETENTION_DIRS=(
    "/home/jeb/mariadb_builds"
    "$TAF_ROOT/database_software_installs"
    "$TAF_ROOT/archive"
)

#-------------------------------------------------------------------------------
# Production Database Backup
#-------------------------------------------------------------------------------

# Run the production database backup script after each completed branch.
# Valid values: 0 = disabled, 1 = enabled.
PRODUCTION_BACKUP_ENABLED=1

# The backup script owns database connection details, dump options, compression,
# backup locations, secondary-copy handling, validation, and retention.
PRODUCTION_BACKUP_SCRIPT="$TAF_ROOT/scripts/mariadb/production/taf_production_database_backup.sh"

#-------------------------------------------------------------------------------
# CPU Frequency Control
#-------------------------------------------------------------------------------

CPU_GOVERNOR="performance"
CPU_FREQUENCY="2700MHz"

#-------------------------------------------------------------------------------
# Production Property Files
#-------------------------------------------------------------------------------

# Bootstrap case:
# Builds and installs the latest requested branch before running read tests.
BOOTSTRAP_PROPERTIES="$PROP_DIR/sysbench_reads.properties"

# General write workload without binary logging.
WRITES_PROPERTIES="$PROP_DIR/sysbench_writes.properties"

# Write workload using the traditional binary log.
TRADITIONAL_BINLOG_PROPERTIES="$PROP_DIR/sysbench_writes_binlog.properties"

# Write workload using the MariaDB 12.3+ InnoDB-based binary log.
INNODB_BINLOG_PROPERTIES="$PROP_DIR/sysbench_writes_wals_binlog.properties"

# HammerDB workloads.
TPROC_C_PROPERTIES="$PROP_DIR/tproc_c.properties"
TPROC_H_PROPERTIES="$PROP_DIR/tproc_h.properties"

#-------------------------------------------------------------------------------
# Runtime State
#-------------------------------------------------------------------------------

CURRENT_ROTATION=0
CURRENT_BRANCH=""
CURRENT_TEST=""
EXIT_ASAP_REQUESTED=0
EXIT_REASON=""

#-------------------------------------------------------------------------------
# Logging
#-------------------------------------------------------------------------------

timestamp() {
    date '+%Y-%m-%d %H:%M:%S'
}

log() {
    echo "$(timestamp) : $*"
}

separator() {
    echo
    echo "============================================================================="
    echo "$*"
    echo "============================================================================="
}

#-------------------------------------------------------------------------------
# Exit Handling
#-------------------------------------------------------------------------------

request_asap_exit() {
    EXIT_ASAP_REQUESTED=1
    EXIT_REASON="Operating-system signal received"

    log "Signal received."
    log "Exit requested after the current TAF invocation."
}

trap request_asap_exit INT TERM HUP

remove_exit_file() {
    local exit_file="$1"

    if [ ! -e "$exit_file" ]; then
        return 0
    fi

    if ! rm -f -- "$exit_file"; then
        log "WARNING: Unable to remove production exit file: $exit_file"
        return 1
    fi

    return 0
}

asap_exit_requested() {
    if [ "$EXIT_ASAP_REQUESTED" -eq 1 ]; then
        return 0
    fi

    if [ -e "$EXIT_ASAP_FILE" ]; then
        log "As-soon-as-possible exit file detected: $EXIT_ASAP_FILE"

        EXIT_ASAP_REQUESTED=1
        EXIT_REASON="As-soon-as-possible exit sentinel detected"

        return 0
    fi

    return 1
}

after_branch_exit_requested() {
    [ -e "$EXIT_AFTER_BRANCH_FILE" ]
}

exit_cleanly() {
    local exit_mode="$1"

    separator "TAF PRODUCTION CHANGE DETECTION EXITING CLEANLY"

    log "Exit mode:   $exit_mode"
    log "Exit reason: ${EXIT_REASON:-not specified}"
    log "Last branch: ${CURRENT_BRANCH:-none}"
    log "Last test:   ${CURRENT_TEST:-none}"
    log "Rotations:   $CURRENT_ROTATION"

    exit 0
}

exit_asap_if_requested() {
    if ! asap_exit_requested; then
        return 0
    fi

    remove_exit_file "$EXIT_ASAP_FILE"
    exit_cleanly "as soon as possible"
}

exit_after_branch_if_requested() {
    # The as-soon-as-possible request takes precedence when both exist.
    exit_asap_if_requested

    if ! after_branch_exit_requested; then
        return 0
    fi

    log "After-current-branch exit file detected: $EXIT_AFTER_BRANCH_FILE"

    EXIT_REASON="After-current-branch exit sentinel detected"

    remove_exit_file "$EXIT_AFTER_BRANCH_FILE"
    exit_cleanly "after current branch"
}

#-------------------------------------------------------------------------------
# Branch Validation and Version Comparison
#-------------------------------------------------------------------------------

validate_branch() {
    local branch="$1"

    if [[ ! "$branch" =~ ^[0-9]+\.[0-9]+$ ]]; then
        log "ERROR: Branch is not in numeric major.minor form: $branch"
        return 1
    fi

    return 0
}

# Return success when the branch is MariaDB 12.3 or newer.
uses_innodb_binlog() {
    local branch="$1"
    local major
    local minor

    major="${branch%%.*}"
    minor="${branch#*.}"

    if (( major > 12 )); then
        return 0
    fi

    if (( major == 12 && minor >= 3 )); then
        return 0
    fi

    return 1
}

#-------------------------------------------------------------------------------
# Validation
#-------------------------------------------------------------------------------

require_command() {
    local command_name="$1"

    if ! command -v "$command_name" >/dev/null 2>&1; then
        log "ERROR: Required command was not found: $command_name"
        exit 1
    fi
}

require_file() {
    local file="$1"

    if [ ! -f "$file" ]; then
        log "ERROR: Required file does not exist: $file"
        exit 1
    fi

    if [ ! -r "$file" ]; then
        log "ERROR: Required file is not readable: $file"
        exit 1
    fi
}

validate_environment() {
    local branch

    require_command df
    require_command awk
    require_command grep
    require_command perl
    require_command find
    require_command flock
    require_command cpupower
    require_command sudo
    require_command tee
    require_command date
    require_command rm
    require_command sleep
    require_command wc

    if [ ! -d "$TAF_ROOT" ]; then
        log "ERROR: TAF root directory does not exist: $TAF_ROOT"
        exit 1
    fi

    if [ ! -d "$PROP_DIR" ]; then
        log "ERROR: Production properties directory does not exist: $PROP_DIR"
        exit 1
    fi

    if [ ! -d "$(dirname "$LAST_BUILT_TAG_FILE")" ]; then
        log "ERROR: Last built tag directory does not exist: " \
            "$(dirname "$LAST_BUILT_TAG_FILE")"
        exit 1
    fi

    require_file "$TAF_BIN"
    require_file "$BOOTSTRAP_PROPERTIES"
    require_file "$WRITES_PROPERTIES"
    require_file "$TRADITIONAL_BINLOG_PROPERTIES"
    require_file "$INNODB_BINLOG_PROPERTIES"
    require_file "$TPROC_C_PROPERTIES"
    require_file "$TPROC_H_PROPERTIES"
    
    if ! [[ "$MIN_FREE_SPACE_GB" =~ ^[0-9]+$ ]]; then
        log "ERROR: MIN_FREE_SPACE_GB must be a non-negative integer."
        log "ERROR: Current value: $MIN_FREE_SPACE_GB"
        exit 1
    fi

    if [ "${#PREFLIGHT_DISK_PATHS[@]}" -eq 0 ]; then
        log "ERROR: At least one preflight disk path must be configured."
        exit 1
    fi

    if ! [[ "$RETENTION_DAYS" =~ ^[0-9]+$ ]]; then
        log "ERROR: RETENTION_DAYS must be a non-negative integer."
        log "ERROR: Current value: $RETENTION_DAYS"
        exit 1
    fi

    if ! [[ "$ROTATION_SLEEP_SECONDS" =~ ^[0-9]+$ ]]; then
        log "ERROR: ROTATION_SLEEP_SECONDS must be a non-negative integer."
        log "ERROR: Current value: $ROTATION_SLEEP_SECONDS"
        exit 1
    fi

    if [ "${#BRANCHES[@]}" -eq 0 ]; then
        log "ERROR: At least one production branch must be configured."
        exit 1
    fi

    for branch in "${BRANCHES[@]}"; do
        if ! validate_branch "$branch"; then
            exit 1
        fi
    done
    
    if ! [[ "$PRODUCTION_BACKUP_ENABLED" =~ ^[01]$ ]]; then
        log "ERROR: PRODUCTION_BACKUP_ENABLED must be 0 or 1."
        log "ERROR: Current value: $PRODUCTION_BACKUP_ENABLED"
        exit 1
    fi

    if [ "$PRODUCTION_BACKUP_ENABLED" -eq 1 ]; then
        require_file "$PRODUCTION_BACKUP_SCRIPT"

        if [ ! -x "$PRODUCTION_BACKUP_SCRIPT" ]; then
            log "ERROR: Production backup script is not executable:"
            log "ERROR: $PRODUCTION_BACKUP_SCRIPT"
            exit 1
        fi
    fi
    
    if ! [[ "$LOG_RETENTION_DAYS" =~ ^[0-9]+$ ]]; then
        log "ERROR: LOG_RETENTION_DAYS must be a non-negative integer."
        log "ERROR: Current value: $LOG_RETENTION_DAYS"
        exit 1
    fi
}

#-------------------------------------------------------------------------------
# Production Host Preflight
#-------------------------------------------------------------------------------

check_cpu_configuration() {
    local available_governors
    local hardware_limits

    log "Configured CPU governor:  $CPU_GOVERNOR"
    log "Configured CPU frequency: $CPU_FREQUENCY"

    if ! available_governors="$(cpupower frequency-info --governors 2>&1)"; then
        log "ERROR: Unable to determine available CPU governors."
        log "ERROR: cpupower output: $available_governors"
        return 1
    fi

    if ! grep -qw -- "$CPU_GOVERNOR" <<< "$available_governors"; then
        log "ERROR: Configured CPU governor is unavailable: $CPU_GOVERNOR"
        log "ERROR: cpupower output: $available_governors"
        return 1
    fi

    if ! hardware_limits="$(cpupower frequency-info --hwlimits 2>&1)"; then
        log "ERROR: Unable to determine CPU hardware frequency limits."
        log "ERROR: cpupower output: $hardware_limits"
        return 1
    fi

    log "CPU governor is available: $CPU_GOVERNOR"
    log "CPU hardware limits: $hardware_limits"

    return 0
}

check_free_space() {
    local disk_path
    local available_bytes
    local available_gb
    local required_bytes
    local failed=0

    required_bytes=$((MIN_FREE_SPACE_GB * 1024 * 1024 * 1024))

    for disk_path in "${PREFLIGHT_DISK_PATHS[@]}"; do
        if [ ! -e "$disk_path" ]; then
            log "ERROR: Preflight disk path does not exist: $disk_path"
            failed=1
            continue
        fi

        available_bytes="$(
            df -B1 --output=avail "$disk_path" 2>/dev/null |
                awk 'NR == 2 { gsub(/[[:space:]]/, "", $0); print $0 }'
        )"

        if ! [[ "$available_bytes" =~ ^[0-9]+$ ]]; then
            log "ERROR: Unable to determine available disk space."
            log "ERROR: Preflight disk path: $disk_path"
            failed=1
            continue
        fi

        available_gb=$((available_bytes / 1024 / 1024 / 1024))

        log "Preflight disk path:  $disk_path"
        log "Available disk space: ${available_gb} GiB"
        log "Required free space:  ${MIN_FREE_SPACE_GB} GiB"

        if [ "$available_bytes" -lt "$required_bytes" ]; then
            log "ERROR: Insufficient disk space for path: $disk_path"
            failed=1
        fi
    done

    if [ "$failed" -ne 0 ]; then
        return 1
    fi

    return 0
}

run_host_preflight() {
    separator "RUNNING PRODUCTION HOST PREFLIGHT"

    if ! check_cpu_configuration; then
        log "ERROR: Production CPU preflight failed."
        return 1
    fi

    if ! check_free_space; then
        log "ERROR: Production disk-space preflight failed."
        return 1
    fi

    log "Production host preflight completed successfully."

    return 0
}

run_branch_preflight() {
    local branch="$1"

    separator "RUNNING DISK-SPACE PREFLIGHT BEFORE BRANCH $branch"

    if ! check_free_space; then
        log "ERROR: Disk-space preflight failed before branch $branch."
        return 1
    fi

    log "Disk-space preflight completed successfully for branch $branch."

    return 0
}

#-------------------------------------------------------------------------------
# Production Database Backup
#-------------------------------------------------------------------------------

run_production_database_backup() {
    local branch="$1"
    local rc

    if [ "$PRODUCTION_BACKUP_ENABLED" -ne 1 ]; then
        return 0
    fi

    separator "BACKING UP PRODUCTION DATABASE AFTER BRANCH $branch"

    log "$branch completed now starting production database backup."
    log "Backup script being used: $PRODUCTION_BACKUP_SCRIPT"

    "$PRODUCTION_BACKUP_SCRIPT"
    rc=$?

    if [ "$rc" -ne 0 ]; then
        log "WARNING: Production database backup returned $rc."
        log "WARNING: Completed branch: $branch"
        return "$rc"
    fi

    log "Production database backup completed successfully."
    log "Completed branch: $branch"

    return 0
}


#-------------------------------------------------------------------------------
# Single-Instance Lock
#-------------------------------------------------------------------------------

acquire_lock() {
    if ! exec 9>"$LOCK_FILE"; then
        log "ERROR: Unable to open production lock file: $LOCK_FILE"
        exit 1
    fi

    if ! flock -n 9; then
        log "ERROR: Another production change-detection driver is running."
        log "Lock file: $LOCK_FILE"
        exit 1
    fi
}

#-------------------------------------------------------------------------------
# Deterministic CPU Configuration
#-------------------------------------------------------------------------------

configure_cpu() {
    separator "CONFIGURING DETERMINISTIC CPU BEHAVIOR"

    if ! sudo -n true >/dev/null 2>&1; then
        log "ERROR: Passwordless sudo is required for CPU frequency control."
        exit 1
    fi

    log "Setting CPU governor to: $CPU_GOVERNOR"

    if ! sudo cpupower frequency-set \
        -g "$CPU_GOVERNOR" >/dev/null 2>&1; then

        log "ERROR: Unable to set CPU governor to $CPU_GOVERNOR"
        exit 1
    fi

    log "Setting CPU maximum frequency to: $CPU_FREQUENCY"

    if ! sudo cpupower frequency-set \
        -u "$CPU_FREQUENCY" >/dev/null 2>&1; then

        log "ERROR: Unable to set CPU maximum frequency to $CPU_FREQUENCY"
        exit 1
    fi

    log "Setting CPU minimum frequency to: $CPU_FREQUENCY"

    if ! sudo cpupower frequency-set \
        -d "$CPU_FREQUENCY" >/dev/null 2>&1; then

        log "ERROR: Unable to set CPU minimum frequency to $CPU_FREQUENCY"
        exit 1
    fi

    log "CPU frequency configuration completed."
}

#-------------------------------------------------------------------------------
# TAF Execution
#-------------------------------------------------------------------------------

run_taf() {
    local properties_file="$1"
    local test_name="$2"
    local test_case_tag="${3:-}"
    local rc
    local taf_args

    shift 3

    CURRENT_TEST="$test_name"

    separator "BRANCH $CURRENT_BRANCH : $test_name"

    log "Properties: $properties_file"

    if [ -n "$test_case_tag" ]; then
        log "Test tag:   $test_case_tag"
    fi

    taf_args=(
        perl
        "$TAF_BIN"
        "--properties-file=$properties_file"
    )

    if [ -n "$test_case_tag" ]; then
        taf_args+=("--test-case-tag=$test_case_tag")
    fi

    taf_args+=("$@")

    log "Starting TAF."

    "${taf_args[@]}"
    rc=$?

    if [ "$rc" -ne 0 ]; then
        log "ERROR: TAF returned $rc for branch $CURRENT_BRANCH"
        log "ERROR: Test: $test_name"
        log "ERROR: Properties: $properties_file"
        return "$rc"
    fi

    log "Completed: $test_name"

    return 0
}

#-------------------------------------------------------------------------------
# Read Last Built Tag
#-------------------------------------------------------------------------------

read_last_built_tag() {
    local test_case_tag
    local line_count

    if [ ! -f "$LAST_BUILT_TAG_FILE" ]; then
        log "ERROR: Last built tag file does not exist: $LAST_BUILT_TAG_FILE" >&2
        return 1
    fi

    if [ ! -r "$LAST_BUILT_TAG_FILE" ]; then
        log "ERROR: Last built tag file is not readable: $LAST_BUILT_TAG_FILE" >&2
        return 1
    fi

    line_count="$(wc -l < "$LAST_BUILT_TAG_FILE")"

    if [ "$line_count" -ne 1 ]; then
        log "ERROR: Last built tag file must contain exactly one line: $LAST_BUILT_TAG_FILE" >&2
        return 1
    fi

    IFS= read -r test_case_tag < "$LAST_BUILT_TAG_FILE"

    if [ -z "$test_case_tag" ]; then
        log "ERROR: Last built tag file is empty: $LAST_BUILT_TAG_FILE" >&2
        return 1
    fi

    printf '%s\n' "$test_case_tag"

    return 0
}

#-------------------------------------------------------------------------------
# Production Log Retention
#-------------------------------------------------------------------------------

run_log_retention_cleanup() {
    local removed_count=0
    local log_file

    separator "RUNNING PRODUCTION LOG RETENTION"

    log "Log directory:  $LOG_DIR"
    log "Retention days: $LOG_RETENTION_DAYS"

    while IFS= read -r -d '' log_file; do
        log "Removing expired production log: $log_file"

        if rm -f -- "$log_file"; then
            removed_count=$((removed_count + 1))
        else
            log "WARNING: Unable to remove production log: $log_file"
        fi
    done < <(
        find "$LOG_DIR" \
            -maxdepth 1 \
            -type f \
            -name 'production_run_rotation_*.log' \
            -mtime +"$LOG_RETENTION_DAYS" \
            -print0
    )

    log "Production log retention removed $removed_count log(s)."
}

#-------------------------------------------------------------------------------
# Production Retention
#-------------------------------------------------------------------------------

run_retention_cleanup() {
    local retention_dir
    local removed_count=0
    local artifact

    separator "RUNNING PRODUCTION RETENTION"

    log "Retention days: $RETENTION_DAYS"

    for retention_dir in "${RETENTION_DIRS[@]}"; do
        if [ ! -d "$retention_dir" ]; then
            log "Retention directory does not exist; skipping: $retention_dir"
            continue
        fi

        log "Scanning retention directory: $retention_dir"

        while IFS= read -r -d '' artifact; do
            log "Removing expired production artifact: $artifact"

            if rm -rf -- "$artifact"; then
                removed_count=$((removed_count + 1))
            else
                log "WARNING: Unable to remove production artifact: $artifact"
            fi
        done < <(
            find "$retention_dir" \
                -mindepth 1 \
                -maxdepth 1 \
                -mtime +"$RETENTION_DAYS" \
                -print0
        )
    done

    log "Production retention removed $removed_count artifact(s)."
}

#-------------------------------------------------------------------------------
# Run One Branch
#-------------------------------------------------------------------------------

run_branch() {
    local branch="$1"
    local test_case_tag
    local binlog_properties
    local binlog_name
    local branch_failed=0

    CURRENT_BRANCH="$branch"
    CURRENT_TEST=""

    exit_asap_if_requested

    separator "STARTING BRANCH $branch"

    #---------------------------------------------------------------------------
    # Bootstrap
    #---------------------------------------------------------------------------

    if ! run_taf \
        "$BOOTSTRAP_PROPERTIES" \
        "Sysbench Read Bootstrap" \
        "" \
        --build-branch="$branch" \
        --commits=latest; then

        log "ERROR: Bootstrap failed for branch $branch."
        log "Remaining tests for branch $branch will be skipped."

        return 1
    fi

    exit_asap_if_requested

    #---------------------------------------------------------------------------
    # Read Build Tag
    #---------------------------------------------------------------------------

    if ! test_case_tag="$(read_last_built_tag)"; then
        log "ERROR: Unable to read the completed build tag for branch $branch."
        log "ERROR: Remaining tests for branch $branch will be skipped."
        return 1
    fi

    log "Branch:         $branch"
    log "Build tag:      $test_case_tag"
    log "Build tag file: $LAST_BUILT_TAG_FILE"

    exit_asap_if_requested

    #---------------------------------------------------------------------------
    # Sysbench Writes Without Binlog
    #---------------------------------------------------------------------------

    if ! run_taf \
        "$WRITES_PROPERTIES" \
        "Sysbench Writes Without Binlog" \
        "$test_case_tag"; then

        branch_failed=1
    fi

    exit_asap_if_requested

    #---------------------------------------------------------------------------
    # Sysbench Writes With Binary Logging
    #---------------------------------------------------------------------------

    if uses_innodb_binlog "$branch"; then
        binlog_properties="$INNODB_BINLOG_PROPERTIES"
        binlog_name="Sysbench Writes With InnoDB Binlog"
    else
        binlog_properties="$TRADITIONAL_BINLOG_PROPERTIES"
        binlog_name="Sysbench Writes With Traditional Binlog"
    fi

    if ! run_taf \
        "$binlog_properties" \
        "$binlog_name" \
        "$test_case_tag"; then

        branch_failed=1
    fi

    exit_asap_if_requested

    #---------------------------------------------------------------------------
    # HammerDB TPROC-C
    #---------------------------------------------------------------------------

    if ! run_taf \
        "$TPROC_C_PROPERTIES" \
        "HammerDB TPROC-C" \
        "$test_case_tag"; then

        branch_failed=1
    fi

    exit_asap_if_requested

    #---------------------------------------------------------------------------
    # HammerDB TPROC-H
    #---------------------------------------------------------------------------

    if ! run_taf \
        "$TPROC_H_PROPERTIES" \
        "HammerDB TPROC-H" \
        "$test_case_tag"; then

        branch_failed=1
    fi

    exit_asap_if_requested

    #---------------------------------------------------------------------------
    # Branch Completion
    #---------------------------------------------------------------------------

    if [ "$branch_failed" -ne 0 ]; then
        log "WARNING: Branch $branch completed with one or more failed tests."
        return 1
    fi

    log "Branch $branch completed successfully."

    return 0
}

#-------------------------------------------------------------------------------
# Run One Production Rotation
#-------------------------------------------------------------------------------

run_production_rotation() {
    local branch

    separator "STARTING PRODUCTION ROTATION $CURRENT_ROTATION"

    log "TAF root:               $TAF_ROOT"
    log "Properties:             $PROP_DIR"
    log "Production log:         $PRODUCTION_LOG"
    log "Last built tag:         $LAST_BUILT_TAG_FILE"
    log "Exit ASAP file:         $EXIT_ASAP_FILE"
    log "Exit after branch file: $EXIT_AFTER_BRANCH_FILE"
    log "Retention days:         $RETENTION_DAYS"
    log "Retention targets:      ${RETENTION_DIRS[*]}"

    # Production database backup configuration.
    log "Backup enabled:         $PRODUCTION_BACKUP_ENABLED"

    if [ "$PRODUCTION_BACKUP_ENABLED" -eq 1 ]; then
        log "Backup script:          $PRODUCTION_BACKUP_SCRIPT"
    fi

    log "Branches:               ${BRANCHES[*]}"

    for branch in "${BRANCHES[@]}"; do
        exit_asap_if_requested

        if ! run_branch_preflight "$branch"; then
            log "ERROR: Insufficient host resources before branch $branch !!!!"
            exit 2
        fi

        if ! run_branch "$branch"; then
            log "WARNING: Branch $branch did not complete cleanly."
            log "Production will continue with the next configured branch."
        fi

        if ! run_production_database_backup "$branch"; then
            log "WARNING: Production database backup did not complete cleanly."
            log "WARNING: Production will continue with the next branch."
        fi

        # Honor the after-current-branch request only at the branch boundary.
        exit_after_branch_if_requested

    done

    separator "COMPLETED PRODUCTION ROTATION $CURRENT_ROTATION"

    exit_asap_if_requested

    run_retention_cleanup
    
    run_log_retention_cleanup

    exit_asap_if_requested

    if [ "$ROTATION_SLEEP_SECONDS" -gt 0 ]; then
        log "Sleeping $ROTATION_SLEEP_SECONDS seconds before next rotation."
        sleep "$ROTATION_SLEEP_SECONDS"
    fi

    return 0
}

#-------------------------------------------------------------------------------
# Main
#-------------------------------------------------------------------------------

if ! mkdir -p "$LOG_DIR"; then
    log "ERROR: Unable to create production log directory: $LOG_DIR"
    exit 1
fi

if [ ! -w "$LOG_DIR" ]; then
    log "ERROR: Production log directory is not writable: $LOG_DIR"
    exit 1
fi

separator "TAF CONTINUOUS PRODUCTION CHANGE DETECTION STARTING"

log "TAF root:               $TAF_ROOT"
log "Properties:             $PROP_DIR"
log "Log directory:          $LOG_DIR"
log "Exit ASAP file:         $EXIT_ASAP_FILE"
log "Exit after branch file: $EXIT_AFTER_BRANCH_FILE"
log "Branches:               ${BRANCHES[*]}"

validate_environment
acquire_lock

# Stale sentinels must not silently prevent an intentional production start.
stale_exit_file_found=0

if [ -e "$EXIT_ASAP_FILE" ]; then
    log "ERROR: Exit sentinel already exists: $EXIT_ASAP_FILE"
    stale_exit_file_found=1
fi

if [ -e "$EXIT_AFTER_BRANCH_FILE" ]; then
    log "ERROR: Exit sentinel already exists: $EXIT_AFTER_BRANCH_FILE"
    stale_exit_file_found=1
fi

if [ "$stale_exit_file_found" -ne 0 ]; then
    log "Remove the existing exit sentinel file or files before starting production."
    exit 1
fi

# TAF properties contain relative paths. Run TAF from its installation root.
cd "$TAF_ROOT" || {
    log "ERROR: Unable to enter TAF root directory: $TAF_ROOT"
    exit 1
}

if ! run_host_preflight; then
    log "ERROR: Production host preflight failed."
    exit 1
fi

configure_cpu

while true; do
    CURRENT_ROTATION=$((CURRENT_ROTATION + 1))

    PRODUCTION_START_TIMESTAMP="$(date '+%Y_%m_%d_%H_%M_%S')"

    PRODUCTION_LOG="$LOG_DIR/production_run_rotation_${CURRENT_ROTATION}_${PRODUCTION_START_TIMESTAMP}.log"

    run_production_rotation \
        > >(tee -a "$PRODUCTION_LOG") \
        2>&1
done