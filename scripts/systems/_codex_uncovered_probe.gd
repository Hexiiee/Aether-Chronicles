extends RefCounted
class_name CodexUncoveredProbe

# =============================================================================
# DELIBERATE COVERAGE-PROBE SCRIPT (do not remove).
#
# This script exists ONLY so tests/test_codex_coverage.gd can prove the audit
# names uncovered systems by name. It declares a class_name and intentionally
# has NO matching Codex tip. The audit must report "CodexUncoveredProbe" as a
# warning. If this file is deleted, the audit's positive-control assert fails,
# which would mean the audit can no longer prove it detects gaps.
# =============================================================================

var probe_value: int = 0

func ping() -> int:
	return probe_value
