package CpuMonitor;
# ======================================================================
#  NAME
#    CpuMonitor
#
# Copyright (c) 2025-2026 MariaDB Foundation and Jonathan "jeb" Miller
#
# Last Modified: November 2026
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
# PURPOSE
#   Dependency-free CPU usage monitor for a single process. Provides a
#   deterministic alternative to fixed sleeps during setup and iteration
#   phases. Samples /proc/<pid>/stat to compute CPU usage over a one-second
#   window and evaluates whether the process has reached a defined rest
#   state.
#
# BEHAVIOR
#   - Tracks a target PID and measures CPU usage once per cycle.
#   - Maintains a consecutive rest counter based on configured thresholds.
#   - Resets the counter when CPU usage exceeds the reset threshold.
#   - Stops when:
#       * required consecutive rest samples are reached,
#       * maximum attempts are exhausted, or
#       * the process disappears.
#   - Optionally writes CPU-monitor output to a timestamped log file in
#     the caller-provided output directory.
#
# INPUTS
#   pid                Target process ID to monitor.
#   rest_low           CPU percent threshold considered at rest.
#   rest_high          CPU percent threshold that forces a reset.
#   consecutive_needed Number of consecutive rest samples required.
#   max_attempts       Maximum sampling cycles before giving up.
#   interval           Seconds to sleep between cycles.
#   verbose            Enable diagnostic output to STDOUT.
#   output             Optional directory for a timestamped monitor log.
#
# OUTPUTS
#   Returns one of the following status codes:
#     REST          Process reached rest state.
#     NOT_REST      Maximum attempts reached without rest.
#     NO_SUCH_PROC  Target PID no longer exists.
#     ERROR_UNKNOWN Unexpected failure during sampling.
#
# NOTES
#   - Linux-only implementation; relies on /proc/<pid>/stat.
#   - No external Perl modules are required.
#   - Logging failure does not prevent CPU-rest monitoring.
# ======================================================================
our $VERSION = '4.5';
#===============================================================================
#                                Imports
#===============================================================================

use strict;
use warnings;
use Time::HiRes qw(time sleep);

use constant {
    REST          => 0,
    NOT_REST      => 1,
    NO_SUCH_PROC  => 2,
    ERROR_UNKNOWN => 3,
};

#################################################################################
# Subroutine: new
#
# Purpose:
#   Construct a CpuMonitor object with the values needed 
#   parameters required to evaluate whether a target PID has reached a stable
#   rest state. This routine performs no validation beyond storing the caller-
#   provided values; all operational checks occur during wait_for_rest().
#
# Responsibilities:
#   * Capture all configuration parameters into a deterministic object.
#   * Provide a contributor-safe, explicit contract for all tunables.
#   * Remain side-effect free; no sampling or PID validation occurs here.
#
# Non-Responsibilities:
#   * Does NOT verify that the PID exists.
#   * Does NOT perform any CPU sampling.
#   * Does NOT enforce threshold correctness.
#
# Inputs:
#   pid                Target process ID.
#   rest_low           CPU threshold considered at rest.
#   rest_high          CPU threshold that resets the rest counter.
#   consecutive_needed Consecutive rest samples required.
#   max_attempts       Maximum number of sampling cycles.
#   interval           Sleep duration between cycles.
#   verbose            Enable output to STDOUT.
#   output             Optional output directory for the monitor log.
#
# Returns:
#   A blessed CpuMonitor object.
#
# Notes:
#   - The constructor stores the supplied values only.
#   - PID and threshold checks occur during wait_for_rest().
################################################################################
sub new {
    my ($class, %args) = @_;

    my $self = {
        pid                => $args{pid},
        rest_low           => $args{rest_low}           // 30,
        rest_high          => $args{rest_high}          // 90,
        consecutive_needed => $args{consecutive_needed} // 10,
        max_attempts       => $args{max_attempts}       // 800,
        interval           => $args{interval}           // 2,
        verbose            => $args{verbose}            // 0,
        output             => $args{output},
        output_fh          => undef,
        output_file        => undef,
    };

    bless $self, $class;
    return $self;
}

################################################################################
# Subroutine: _open_output
#
# Purpose:
#   Create a timestamped CPU-monitor log in the optional output directory.
#
# Behavior:
#   - Does nothing when no output directory was supplied.
#   - Does not fail CPU monitoring when the directory is invalid or the file
#     cannot be opened.
#   - Reports logging problems to STDOUT only when verbose mode is enabled.
#
# Returns:
#   1 when the log was opened.
#   0 when logging is unavailable or was not requested.
################################################################################
sub _open_output {
    my ($self) = @_;

    my $output = $self->{output};

    return 0 unless defined $output && $output ne "";

    unless (-d $output) {
        print "CpuMonitor: output directory does not exist: $output\n"
            if $self->{verbose};
        return 0;
    }

    my @t = localtime();

    my $stamp = sprintf(
        "%04d%02d%02d_%02d%02d%02d",
        $t[5] + 1900,
        $t[4] + 1,
        $t[3],
        $t[2],
        $t[1],
        $t[0]
    );

    $output =~ s{/+$}{};

    my $file = "$output/cpu_monitor_$stamp.log";

    my $fh;

    unless (open($fh, ">", $file)) {
        print "CpuMonitor: unable to create output file $file: $!\n"
            if $self->{verbose};
        return 0;
    }

    $self->{output_fh}   = $fh;
    $self->{output_file} = $file;

    return 1;
}

################################################################################
# Subroutine: _close_output
#
# Purpose:
#   Close the optional CPU-monitor log file.
#
# Returns:
#   None.
################################################################################
sub _close_output {
    my ($self) = @_;

    if (defined $self->{output_fh}) {
        close $self->{output_fh};
        $self->{output_fh} = undef;
    }
}

################################################################################
# Subroutine: _emit
#
# Purpose:
#   Send a message to the configured output destinations.
#
# Behavior:
#   - Prints to STDOUT when verbose mode is enabled.
#   - Writes to the monitor log whenever a log file is open.
#
# Inputs:
#   text - Text to emit.
#
# Returns:
#   None.
################################################################################
sub _emit {
    my ($self, $text) = @_;

    return unless defined $text;

    print $text if $self->{verbose};

    if (defined $self->{output_fh}) {
        my $fh = $self->{output_fh};
        print $fh $text;
    }
}

################################################################################
# Subroutine: _read_proc_stat
#
# Purpose:
#   Read /proc/<pid>/stat and extract process utime and stime values.
#
# Returns:
#   (utime, stime) on success.
#   An empty list when the process cannot be read.
################################################################################
sub _read_proc_stat {
    my ($self) = @_;

    my $pid  = $self->{pid};
    my $path = "/proc/$pid/stat";

    open(my $fh, "<", $path) or return;

    my $line = <$fh>;
    close $fh;

    return unless defined $line;

    my @fields = split /\s+/, $line;

    return unless defined $fields[13] && defined $fields[14];

    # utime = field 14 and stime = field 15, using one-based positions.
    my $utime = $fields[13];
    my $stime = $fields[14];

    return ($utime, $stime);
}

################################################################################
# Subroutine: _sample_cpu
#
# Purpose:
#   Compute CPU usage for the target process over a one-second window using
#   deltas from /proc/<pid>/stat.
#
# Behavior:
#   - Capture initial process CPU time and timestamp.
#   - Wait one second to establish the sampling window.
#   - Capture final process CPU time and calculate CPU percentage.
#   - Return undef if the process disappears or sampling fails.
#
# Returns:
#   CPU percentage on success.
#   undef when the process disappears or sampling fails.
#
# Notes:
#   - Uses getconf CLK_TCK when available; defaults to 100 ticks.
#   - CPU percentage is not normalized by CPU count and may exceed 100%
#     when the process uses multiple CPUs.
################################################################################
sub _sample_cpu {
    my ($self) = @_;

    my $pid = $self->{pid};

    return undef unless -e "/proc/$pid";

    my ($u1, $s1) = $self->_read_proc_stat();
    return undef unless defined $u1 && defined $s1;

    my $t1 = time;

    sleep 1;

    my ($u2, $s2) = $self->_read_proc_stat();
    return undef unless defined $u2 && defined $s2;

    my $t2 = time;

    my $delta_proc = ($u2 + $s2) - ($u1 + $s1);
    my $delta_time = $t2 - $t1;

    return undef unless $delta_time > 0;

    my $ticks = _clock_ticks();

    my $cpu = ($delta_proc / $ticks) / $delta_time * 100;

    return $cpu;
}

################################################################################
# Subroutine: _clock_ticks
#
# Purpose:
#   Obtain the kernel clock tick rate used by /proc/<pid>/stat.
#
# Returns:
#   The system clock tick rate, or 100 when it cannot be determined.
################################################################################
sub _clock_ticks {
    my $ticks = `getconf CLK_TCK 2>/dev/null`;

    chomp $ticks if defined $ticks;

    return $ticks || 100;
}

################################################################################
# Subroutine: _debug_snapshot
#
# Purpose:
#   Emit a diagnostic snapshot for the current CPU-monitor cycle.
#
# Behavior:
#   - Writes to STDOUT when verbose mode is enabled.
#   - Writes to the monitor log when output logging is enabled.
#
# Inputs:
#   percent     CPU usage for the current sample.
#   rest_count  Current consecutive-rest count.
#   reset_count Number of reset-threshold samples encountered.
#   cycle       Current sampling cycle.
#
# Returns:
#   None.
################################################################################
sub _debug_snapshot {
    my ($self, $percent, $rest_count, $reset_count, $cycle) = @_;

    return unless $self->{verbose} || defined $self->{output_fh};

    my $ts = scalar localtime();

    my $text =
          "============================================================\n"
        . "===================== CPU Monitor ==========================\n"
        . "============================================================\n"
        . "Date Time Stamp:         $ts\n"
        . "Number of process polls: $cycle\n"
        . "DB Process ID:           $self->{pid}\n"
        . "Current CPU Usage:       " . sprintf("%.2f", $percent) . "%\n"
        . "Rest Count:              $rest_count\n"
        . "Reset Count:             $reset_count\n"
        . "\n";

    $self->_emit($text);
}

################################################################################
# Subroutine: _finish
#
# Purpose:
#   Emit the final monitor message, close the optional log, and return the
#   supplied status code.
#
# Inputs:
#   status  CpuMonitor status code.
#   message Final lifecycle message.
#
# Returns:
#   The supplied status code.
################################################################################
sub _finish {
    my ($self, $status, $message) = @_;

    $self->_emit($message) if defined $message;
    $self->_close_output();

    return $status;
}

################################################################################
# Subroutine: wait_for_rest
#
# Purpose:
#   Monitor the target PID until the process reaches a stable rest state,
#   maximum attempts are exhausted, or the process disappears.
#
# Behavior:
#   - Opens an optional timestamped output file at the start.
#   - Samples process CPU usage once per cycle.
#   - Tracks consecutive low-CPU samples.
#   - Resets the rest counter when CPU reaches the high threshold.
#   - Preserves snapshots and the final result when output logging is enabled.
#
# Returns:
#   REST          Process reached the configured rest state.
#   NOT_REST      Maximum attempts were exhausted.
#   NO_SUCH_PROC  The process did not exist or disappeared.
#   ERROR_UNKNOWN Unexpected monitoring failure.
################################################################################
sub wait_for_rest {
    my ($self) = @_;

    my $pid = $self->{pid};

    $self->_open_output();

    unless (defined $pid && $pid =~ /^\d+$/) {
        return $self->_finish(
            ERROR_UNKNOWN,
            "CpuMonitor: invalid PID supplied for monitoring.\n"
        );
    }

    unless (-e "/proc/$pid") {
        return $self->_finish(
            NO_SUCH_PROC,
            "CpuMonitor: PID $pid does not exist at start of monitoring.\n"
        );
    }

    my $rest_count  = 0;
    my $reset_count = 0;

    for (my $cycle = 1; $cycle <= $self->{max_attempts}; $cycle++) {

        my $percent = $self->_sample_cpu();

        unless (defined $percent) {
            return $self->_finish(
                NO_SUCH_PROC,
                "CpuMonitor: PID $pid disappeared during sampling "
                . "at cycle $cycle.\n"
            );
        }

        if ($percent <= $self->{rest_low}) {

            $rest_count++;

            $self->_debug_snapshot(
                $percent,
                $rest_count,
                $reset_count,
                $cycle
            );

            if ($rest_count >= $self->{consecutive_needed}) {
                return $self->_finish(
                    REST,
                    "CpuMonitor: PID $pid reached rest state "
                    . "after $cycle cycles.\n"
                );
            }

        }
        elsif ($percent >= $self->{rest_high}) {

            $rest_count = 0;
            $reset_count++;

            $self->_debug_snapshot(
                $percent,
                $rest_count,
                $reset_count,
                $cycle
            );
        }
        else {
            # CPU is between the low and high thresholds. Preserve the
            # existing rest/reset state and record the sample.
            $self->_debug_snapshot(
                $percent,
                $rest_count,
                $reset_count,
                $cycle
            );
        }

        sleep $self->{interval};
    }

    return $self->_finish(
        NOT_REST,
        "CpuMonitor: PID $pid did not reach rest state after "
        . "$self->{max_attempts} cycles.\n"
    );
}

#############################################################################
# Module terminator
#############################################################################
1;