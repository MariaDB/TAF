#!/bin/bash

#===============================================================================
# MariaDBCommitBuilderTAF.sh
# TAF-MariaDB-Build Version: 2.1
#
# Created: April 2026
# Last Modified: November 2026
#
# This file is part of the Test Automation Framework (TAF).
# Copyright (c) 2026 MariaDB Foundation and Jonathan "jeb" Miller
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
#     Build and package a MariaDB server tree at a specific source revision
#     or at the current remote HEAD of a requested branch.
#
#     The requested revision may be:
#
#         - an explicit commit identifier
#         - a Git tag
#         - a Git branch or other Git revision
#         - the special value "latest"
#
#     When the requested revision is "latest", the build branch is required.
#     The script fetches the requested branch from origin, resolves the current
#     remote branch HEAD to an immutable commit ID, and builds that commit.
#
#     When an explicit commit, tag, branch, or other Git revision is supplied,
#     the build-branch argument is ignored.
#
# SCOPE:
#     - Validate the supplied builder arguments.
#     - Validate required build tools.
#     - Resolve "latest" against the requested remote source branch.
#     - Fetch and resolve explicit commits, tags, branches, and Git revisions.
#     - Check out the resolved source commit in detached HEAD state.
#     - Create isolated build and install directories for the resolved commit.
#     - Run CMake with deterministic build options.
#     - Build the server using all available CPU cores.
#     - Install the server into a commit-specific installation directory.
#     - Package the completed installation as a tar.gz archive.
#     - Preserve combined builder stdout and stderr in one commit log.
#     - Return the immutable resolved commit and completed package path to TAF.
#
# ARGUMENT CONTRACT:
#     1. requested commit identifier, tag, branch, Git revision, or "latest"
#     2. build branch used only when the requested commit is "latest"
#     3. directory where build trees, install trees, and packages are written
#     4. database source directory
#     5. commit-specific builder log path
#
# OUTPUT CONTRACT:
#     - Normal builder stdout and stderr are combined and written to the
#       supplied commit-specific log.
#     - Normal builder output remains visible on the terminal through stderr.
#     - On success, the original stdout contains exactly two machine-readable
#       results:
#
#           TAF_BUILD_RESOLVED_COMMIT:<full-commit-id>
#           TAF_BUILD_INSTALL_PATH:<absolute-package-path>
#
#     - Exit status 0 indicates successful completion.
#     - A nonzero exit status indicates failure.
#
# ARCHITECTURAL ROLE:
#     - This script contains MariaDB-specific source-build behavior.
#     - This script does not read TAF properties or TAF runtime state.
#     - TAF::BuildCommit passes fully resolved paths and consumes the
#       TAF_BUILD_RESOLVED_COMMIT and TAF_BUILD_INSTALL_PATH results.
#     - Another database may provide a different builder script implementing
#       the same argument and output contract.
#
# REVISION RESOLUTION RULES:
#
#     requested commit = latest
#         - build branch is required
#         - fetch refs/heads/<build-branch> from origin
#         - update refs/remotes/origin/<build-branch>
#         - resolve origin/<build-branch> to an immutable commit
#         - build the resolved commit
#
#     requested commit = mariadb-<version>
#         - treat the requested value as a release tag
#         - fetch that specific tag from origin
#         - resolve the tag to an immutable commit
#         - build the resolved commit
#
#     requested commit = any other Git revision
#         - build branch is ignored
#         - fetch current source history
#         - resolve the requested Git revision to an immutable commit
#         - build the resolved commit
#
# NOTES:
#     - One log is produced per commit build.
#     - Existing commit build, install, package, and log artifacts are replaced.
#     - Build artifacts are named using a shortened form of the resolved commit.
#     - The full resolved commit is returned to TAF.
#     - "latest" is never used as the build artifact identity.
#===============================================================================

set -Eeuo pipefail

#-------------------------------------------------------------------------------
# Functions
#-------------------------------------------------------------------------------

show_help() {
    cat <<EOF
Usage:
  $0 <commit> <build-branch> <builds-dir> <source-dir> <log-file>

Arguments:
  commit        Required source commit, tag, branch, Git revision, or "latest".
  build-branch  Source branch used only when commit is "latest";
                otherwise ignored. Use "null" when not needed.
  builds-dir    Directory for build trees, install trees, and packages.
  source-dir    Existing MariaDB source repository.
  log-file      Commit-specific builder log file.

Examples:
  Build an explicit commit:

    $0 4faee972436 null /builds /source/server /logs/4faee972436.log

  Build an exact MariaDB release tag:

    $0 mariadb-12.3.4 null /builds /source/server /logs/12.3.4.log

  Build the current remote HEAD of the 12.3 branch:

    $0 latest 12.3 /builds /source/server /logs/12.3-latest.log

Output:
  On success, stdout contains exactly:

    TAF_BUILD_RESOLVED_COMMIT:<full-commit-id>
    TAF_BUILD_INSTALL_PATH:<absolute-package-path>

All normal builder output is written to the supplied log file and displayed
through stderr.
EOF
}

error_exit() {
    echo "ERROR: $*" >&2
    exit 1
}

require_command() {
    local command_name="$1"

    if ! command -v "$command_name" >/dev/null 2>&1; then
        error_exit "Required command was not found: $command_name"
    fi
}

is_null_value() {
    local value="${1:-}"

    case "${value,,}" in
        ""|null)
            return 0
            ;;
        *)
            return 1
            ;;
    esac
}

#-------------------------------------------------------------------------------
# Help
#-------------------------------------------------------------------------------

if [ "$#" -eq 1 ] && {
    [ "$1" = "--help" ] || [ "$1" = "-h" ]
}; then
    show_help
    exit 0
fi

#-------------------------------------------------------------------------------
# Validate arguments
#-------------------------------------------------------------------------------

if [ "$#" -ne 5 ]; then
    echo "ERROR: Invalid arguments." >&2
    echo >&2
    show_help >&2
    exit 1
fi

REQUESTED_COMMIT="$1"
BUILD_BRANCH="$2"
BASE_DIR="$3"
SRC_DIR="$4"
LOG_FILE="$5"

if [ -z "$REQUESTED_COMMIT" ]; then
    error_exit "Commit is not defined."
fi

if [ -z "$BASE_DIR" ]; then
    error_exit "Build installs directory is not defined."
fi

if [ -z "$SRC_DIR" ]; then
    error_exit "Database source directory is not defined."
fi

if [ -z "$LOG_FILE" ]; then
    error_exit "Commit build log path is not defined."
fi

if [ "$REQUESTED_COMMIT" = "latest" ] &&
   is_null_value "$BUILD_BRANCH"; then
    error_exit "Build branch is required when commit is latest."
fi

#-------------------------------------------------------------------------------
# Validate and normalize directories
#-------------------------------------------------------------------------------

if [ ! -d "$SRC_DIR" ]; then
    error_exit "Database source directory does not exist: $SRC_DIR"
fi

if [ ! -r "$SRC_DIR" ]; then
    error_exit "Database source directory is not readable: $SRC_DIR"
fi

if [ ! -d "$SRC_DIR/.git" ]; then
    error_exit "Database source directory is not a Git repository: $SRC_DIR"
fi

mkdir -p "$BASE_DIR" ||
    error_exit "Unable to create build installs directory: $BASE_DIR"

if [ ! -w "$BASE_DIR" ]; then
    error_exit "Build installs directory is not writable: $BASE_DIR"
fi

LOG_DIR="$(dirname "$LOG_FILE")"

mkdir -p "$LOG_DIR" ||
    error_exit "Unable to create commit build log directory: $LOG_DIR"

if [ ! -w "$LOG_DIR" ]; then
    error_exit "Commit build log directory is not writable: $LOG_DIR"
fi

BASE_DIR="$(cd "$BASE_DIR" && pwd)"
SRC_DIR="$(cd "$SRC_DIR" && pwd)"
LOG_DIR="$(cd "$LOG_DIR" && pwd)"
LOG_FILE="$LOG_DIR/$(basename "$LOG_FILE")"

#-------------------------------------------------------------------------------
# Initialize logging
#
# File descriptor 3 preserves the original stdout for the final
# machine-readable TAF results.
#
# All normal stdout and stderr after this point are:
#     1. written to the commit-specific log
#     2. displayed live through stderr
#-------------------------------------------------------------------------------

rm -f "$LOG_FILE"

touch "$LOG_FILE" ||
    error_exit "Unable to create commit build log: $LOG_FILE"

exec 3>&1
require_command tee
exec > >(tee -a "$LOG_FILE" >&2) 2>&1

#-------------------------------------------------------------------------------
# Failure reporting
#-------------------------------------------------------------------------------

trap '
    rc=$?
    echo "ERROR: Builder failed at line $LINENO with exit code $rc."
    echo "Builder log: $LOG_FILE"
    exit $rc
' ERR

#-------------------------------------------------------------------------------
# Validate required commands
#-------------------------------------------------------------------------------

require_command git
require_command cmake
require_command make
require_command nproc
require_command tar
require_command dirname
require_command basename

#-------------------------------------------------------------------------------
# Resolve requested source revision
#-------------------------------------------------------------------------------

echo "============================================================================="
echo "MariaDB Commit Builder"
echo "============================================================================="
echo "Requested commit:   $REQUESTED_COMMIT"
echo "Build branch:       $BUILD_BRANCH"
echo "Source directory:   $SRC_DIR"
echo "Build base:         $BASE_DIR"
echo "Builder log:        $LOG_FILE"
echo "============================================================================="

cd "$SRC_DIR"

echo
echo "=== Resolving source revision ==="

if [ "$REQUESTED_COMMIT" = "latest" ]; then
    # Validate that the requested value can be used as a Git branch name.
    if ! git check-ref-format --branch "$BUILD_BRANCH" >/dev/null 2>&1; then
        error_exit "Invalid build branch: $BUILD_BRANCH"
    fi

    echo "Resolution mode:    latest remote branch HEAD"
    echo "Remote:             origin"
    echo "Branch:             $BUILD_BRANCH"

    echo
    echo "=== Fetching latest origin/$BUILD_BRANCH ==="

    # Fetch only the requested branch and update its remote-tracking ref.
    git fetch \
        --quiet \
        origin \
        "+refs/heads/$BUILD_BRANCH:refs/remotes/origin/$BUILD_BRANCH"

    RESOLVED_COMMIT="$(
        git rev-parse \
            --verify \
            "refs/remotes/origin/$BUILD_BRANCH^{commit}"
    )"

elif [[ "$REQUESTED_COMMIT" == mariadb-* ]]; then
    echo "Resolution mode:    MariaDB release tag"
    echo "Release tag:        $REQUESTED_COMMIT"

    echo
    echo "=== Fetching release tag $REQUESTED_COMMIT ==="

    # Fetch only the requested release tag instead of fetching all tags and
    # every remote branch in the repository.
    git fetch \
        --quiet \
        origin \
        "+refs/tags/$REQUESTED_COMMIT:refs/tags/$REQUESTED_COMMIT"

    RESOLVED_COMMIT="$(
        git rev-parse \
            --verify \
            "refs/tags/$REQUESTED_COMMIT^{commit}"
    )"

else
    echo "Resolution mode:    explicit Git revision"
    echo "Git revision:       $REQUESTED_COMMIT"
    echo "Build branch:       ignored"

    echo
    echo "=== Fetching source history ==="

    # Preserve the existing broad-fetch behavior for explicit commits,
    # branches, and other Git revisions.
    git fetch --all --quiet

    RESOLVED_COMMIT="$(
        git rev-parse \
            --verify \
            "$REQUESTED_COMMIT^{commit}"
    )"
fi

if [ -z "$RESOLVED_COMMIT" ]; then
    error_exit "Unable to resolve requested Git revision: $REQUESTED_COMMIT"
fi

# Normalize the resolved value to the full immutable commit ID.
RESOLVED_COMMIT="$(
    git rev-parse \
        --verify \
        "$RESOLVED_COMMIT^{commit}"
)"

if [ -z "$RESOLVED_COMMIT" ]; then
    error_exit "Resolved Git revision did not produce a commit ID."
fi

SHORT_COMMIT="$(
    git rev-parse \
        --short=12 \
        "$RESOLVED_COMMIT"
)"

if [ -z "$SHORT_COMMIT" ]; then
    error_exit "Unable to generate shortened commit ID: $RESOLVED_COMMIT"
fi

echo
echo "Requested commit:   $REQUESTED_COMMIT"
echo "Build branch:       $BUILD_BRANCH"
echo "Resolved commit:    $RESOLVED_COMMIT"
echo "Short commit:       $SHORT_COMMIT"

#-------------------------------------------------------------------------------
# Resolve filesystem-safe artifact name
#-------------------------------------------------------------------------------

SAFE_COMMIT="$SHORT_COMMIT"
SAFE_COMMIT="${SAFE_COMMIT//[^A-Za-z0-9._-]/_}"

if [ -z "$SAFE_COMMIT" ]; then
    error_exit \
        "Resolved commit did not produce a usable filesystem name: $RESOLVED_COMMIT"
fi

BUILD_DIR="$BASE_DIR/build-$SAFE_COMMIT"
INSTALL_DIR="$BASE_DIR/install-$SAFE_COMMIT"
TARBALL="$BASE_DIR/mariadb-$SAFE_COMMIT.tar.gz"

#-------------------------------------------------------------------------------
# Build information
#-------------------------------------------------------------------------------

echo
echo "============================================================================="
echo "Resolved Build Information"
echo "============================================================================="
echo "Requested commit:   $REQUESTED_COMMIT"
echo "Build branch:       $BUILD_BRANCH"
echo "Resolved commit:    $RESOLVED_COMMIT"
echo "Artifact commit:    $SAFE_COMMIT"
echo "Source directory:   $SRC_DIR"
echo "Build directory:    $BUILD_DIR"
echo "Install directory:  $INSTALL_DIR"
echo "Install package:    $TARBALL"
echo "Builder log:        $LOG_FILE"
echo "============================================================================="

#-------------------------------------------------------------------------------
# Source checkout
#-------------------------------------------------------------------------------

echo
echo "=== Checking out resolved commit $RESOLVED_COMMIT ==="

git checkout --detach "$RESOLVED_COMMIT"

CHECKED_OUT_COMMIT="$(git rev-parse --verify "HEAD^{commit}")"

if [ -z "$CHECKED_OUT_COMMIT" ]; then
    error_exit "Unable to verify checked-out commit."
fi

if [ "$CHECKED_OUT_COMMIT" != "$RESOLVED_COMMIT" ]; then
    error_exit \
        "Checked-out commit does not match resolved commit: " \
        "$CHECKED_OUT_COMMIT != $RESOLVED_COMMIT"
fi

echo "Checked-out commit: $CHECKED_OUT_COMMIT"

# Remove stale in-source CMake state if present.
rm -f "$SRC_DIR/CMakeCache.txt"
rm -rf "$SRC_DIR/CMakeFiles"

#-------------------------------------------------------------------------------
# Build directory
#-------------------------------------------------------------------------------

echo
echo "=== Preparing build directory ==="

rm -rf "$BUILD_DIR"
mkdir -p "$BUILD_DIR"

if [ ! -d "$BUILD_DIR" ]; then
    error_exit "Build directory was not created: $BUILD_DIR"
fi

# Ensure stale output cannot be mistaken for the current build.
rm -rf "$INSTALL_DIR"
rm -f "$TARBALL"

cd "$BUILD_DIR"

#-------------------------------------------------------------------------------
# Configure
#
# Historical MariaDB commits may require additional compatibility options.
# See "Historical MariaDB Build Compatibility Notes" at the end of this file.
# Add only the minimum options required for the source commit being tested.
#-------------------------------------------------------------------------------

echo
echo "=== Running CMake ==="

cmake "$SRC_DIR" \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_INSTALL_PREFIX="$INSTALL_DIR" \
    -DWITH_SSL=system \
    -DWITH_ZLIB=system \
    -DWITH_PCRE=system \
    -DWITH_UNIT_TESTS=OFF

#-------------------------------------------------------------------------------
# Build
#-------------------------------------------------------------------------------

echo
echo "=== Building ==="

make -j"$(nproc)"

#-------------------------------------------------------------------------------
# Install
#-------------------------------------------------------------------------------

echo
echo "=== Installing ==="

make install

if [ ! -d "$INSTALL_DIR" ]; then
    error_exit "Install directory was not created: $INSTALL_DIR"
fi

if [ ! -r "$INSTALL_DIR" ]; then
    error_exit "Install directory is not readable: $INSTALL_DIR"
fi

#-------------------------------------------------------------------------------
# Package
#-------------------------------------------------------------------------------

echo
echo "=== Packaging ==="

cd "$BASE_DIR"

tar -czf "$TARBALL" "$(basename "$INSTALL_DIR")"

if [ ! -f "$TARBALL" ]; then
    error_exit "Install package was not created: $TARBALL"
fi

if [ ! -s "$TARBALL" ]; then
    error_exit "Install package is empty: $TARBALL"
fi

if [ ! -r "$TARBALL" ]; then
    error_exit "Install package is not readable: $TARBALL"
fi

echo "Package created:    $TARBALL"

#-------------------------------------------------------------------------------
# Complete
#-------------------------------------------------------------------------------

echo
echo "=== DONE ==="
echo "Requested commit:   $REQUESTED_COMMIT"
echo "Build branch:       $BUILD_BRANCH"
echo "Resolved commit:    $RESOLVED_COMMIT"
echo "Install package:    $TARBALL"
echo "Builder log:        $LOG_FILE"

# Disable failure reporting before returning successful machine-readable results.
trap - ERR

# IMPORTANT:
# File descriptor 3 is the original stdout captured by TAF::BuildCommit.
# Do not send normal builder output to this descriptor.
printf 'TAF_BUILD_RESOLVED_COMMIT:%s\n' "$RESOLVED_COMMIT" >&3
printf 'TAF_BUILD_INSTALL_PATH:%s\n' "$TARBALL" >&3

exec 3>&-

exit 0

#===============================================================================
# Historical MariaDB Build Compatibility Notes
#===============================================================================
#
# Building older MariaDB commits may require additional CMake options depending
# on the age of the source tree and the build environment.
#
# IMPORTANT:
#     Do not enable these options by default.
#
#     Add only the options required to build the commit being investigated.
#     Some options may alter the resulting build and therefore potentially
#     affect performance comparisons.
#
# Common historical build options encountered during regression investigations:
#
# Build / Install:
#
#     -DBUILD_CONFIG=mysql_release
#     -DINSTALL_LAYOUT=STANDALONE
#
# SSL:
#
#     -DWITH_SSL=bundled
#
# jemalloc:
#
#     -DWITH_JEMALLOC=OFF
#
# Client library:
#
#     -DDISABLE_LIBMYSQLCLIENT_SYMBOL_VERSIONING=TRUE
#     -DWITH_MARIADB_CLIENT=ON
#
# PCRE:
#
#     -DWITH_PCRE=bundled
#     -DWITH_PCRE=system
#
#     NOTE:
#         These are alternatives. Do not specify both.
#
# Plugin reduction:
#
#     -DWITH_ALL=OFF
#
# PAM:
#
#     -DWITH_AUTH_PAM=NO
#     -DWITH_AUTH_PAM_V1=NO
#     -DPLUGIN_AUTH_PAM=NO
#     -DPLUGIN_AUTH_PAM_V1=NO
#
# Optional storage engines/plugins:
#
#     -DPLUGIN_DUCKDB=NO
#     -DPLUGIN_TOKUDB=NO
#     -DPLUGIN_MROONGA=NO
#
# RocksDB / MyRocks:
#
#     Historical source versions have recognized different options:
#
#     -DPLUGIN_ROCKSDB=NO
#     -DWITH_ROCKSDB=OFF
#     -DWITHOUT_ROCKSDB=1
#     -DWITHOUT_MYROCKS=1
#     -DWITH_MYROCKS=OFF
#
# ABI:
#
#     -DIGNORE_ABI_CHECK=ON
#
# Unit tests:
#
#     -DWITH_UNIT_TESTS=OFF
#
# CMake:
#
#     Some older build hosts/source trees may use cmake3 rather than cmake.
#
# WHEN A HISTORICAL COMMIT FAILS TO CONFIGURE OR BUILD:
#
#     1. Read the commit-specific builder log.
#     2. Identify the component causing configuration/build failure.
#     3. Add only the minimum compatibility option required.
#     4. Record the workaround and affected source range when known.
#     5. Consider whether the workaround could affect benchmark comparability.
#
#===============================================================================