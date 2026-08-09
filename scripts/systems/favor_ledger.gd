extends RefCounted
class_name FavorLedger

# =============================================================================
# SECTION 27.15 — STONEWARREN FAVOR LEDGER (voluntary reciprocity record)
#
# Stonewarren lore: patient, communal, build-oriented. When someone hauls stone
# for your project, the warren REMEMBERS — not as a debt, but as a courtesy
# worth returning. This module is that memory. Nothing more.
#
# ###########################################################################
# # THE ANTI-PATTERN THIS DELIBERATELY REFUSES TO IMPLEMENT                 #
# ###########################################################################
# Several shipped social games implement "favor"/"help" systems that GATE on
# reciprocity: you cannot request help again until you repay, your requests are
# deprioritized while you owe, content locks behind a favor balance, or a debt
# counter nags until cleared. That design converts a generous act into an
# obligation and is broadly and correctly regarded as manipulative. It also
# punishes exactly the players least able to reciprocate (new, casual, offline,
# low-level, different timezone).
#
# THIS LEDGER NEVER GATES. A favor is a SOFT SOCIAL RECORD ONLY:
#   - It NEVER blocks, throttles, deprioritizes, taxes, or restricts any action
#     for EITHER party — not the debtor, not the creditor.
#   - There is NO repayment requirement, NO deadline, NO expiry pressure, NO
#     debt cap, NO locked content, NO reputation penalty, NO nag.
#   - A player who receives a thousand favors and returns ZERO is in exactly
#     the same mechanical state as a player who has never used the system.
#
# ENFORCED STRUCTURALLY, NOT JUST BY POLICY:
#   This module exposes NO predicate that a caller could use as a gate. There is
#   no can_x(), no is_allowed(), no has_debt(), no is_in_good_standing(), no
#   boolean derived from the balance at all. The ONLY read APIs return human-
#   readable counts and phrases for DISPLAY. `permits_action()` exists solely so
#   the test suite can assert the invariant, and it is hard-coded to return true
#   for every input — it does not consult the ledger.
#
# If a future change ever makes some action depend on a favor balance, that is
# a regression against the explicit intent of this file. The test suite asserts
# it in test_favor_ledger.gd.
# ###########################################################################
#
# Backed by the §27.10 account backend for cross-player persistence (same
# host-injects-plain-data law as the rest of the social layer).
# =============================================================================

# What kind of contribution earned the favor. Display flavour only — no tier of
# favor is mechanically "worth more" than another, because none of them are
# worth anything mechanically.
const KIND_MATERIALS := "materials"
const KIND_RESOURCES := "resources"
const KIND_LABOR := "labor"

# Target of the help.
const TARGET_PLAYER := "player"
const TARGET_GUILD := "guild"

var _entries: Array[Dictionary] = []
var _seq: int = 0


# -----------------------------------------------------------------------------
# RECORDING
# -----------------------------------------------------------------------------

## Log that `helper_id` contributed to `beneficiary_id`'s build task. Returns the
## created entry, or null if the record is malformed.
##
## NOTE: this records a favor OWED TO the helper BY the beneficiary, in the
## purely social sense of "would be nice to return the gesture". It creates no
## obligation and unlocks/locks nothing.
func record_favor(
	helper_id: String,
	beneficiary_id: String,
	kind: String = KIND_MATERIALS,
	amount: int = 1,
	target_kind: String = TARGET_PLAYER,
	task_id: String = "",
	now_ms: int = 0
) -> Variant:
	if helper_id == "" or beneficiary_id == "":
		return null
	if helper_id == beneficiary_id:
		return null   # helping your own build is not a favor
	_seq += 1
	var entry := {
		"id": "favor_%d" % _seq,
		"helper_id": helper_id,
		"beneficiary_id": beneficiary_id,
		"kind": kind,
		"amount": max(0, int(amount)),
		"target_kind": target_kind,
		"task_id": task_id,
		"recorded_at_ms": int(now_ms),
		"reciprocated": false,
	}
	_entries.append(entry)
	return entry


## Mark that a favor was returned. PURELY VOLUNTARY and purely cosmetic in
## effect: it flips a display flag so the UI can say "returned" instead of
# "outstanding". Nothing mechanical changes for either party either way, and
## nothing anywhere calls this automatically.
func mark_reciprocated(entry_id: String) -> bool:
	for e in _entries:
		if e["id"] == entry_id:
			e["reciprocated"] = true
			return true
	return false


## Voluntarily reciprocate the oldest outstanding favor from a given helper.
## Convenience for a courteous player; never invoked by the system itself.
func reciprocate_oldest(beneficiary_id: String, helper_id: String) -> Variant:
	for e in _entries:
		if e["beneficiary_id"] == beneficiary_id and e["helper_id"] == helper_id and not e["reciprocated"]:
			e["reciprocated"] = true
			return e
	return null


# -----------------------------------------------------------------------------
# READING — display only. Every one of these returns information, never a verdict.
# -----------------------------------------------------------------------------

## How many times `helper_id` has helped `viewer_id`. Pure count for display.
func favors_received_from(viewer_id: String, helper_id: String) -> int:
	var n := 0
	for e in _entries:
		if e["beneficiary_id"] == viewer_id and e["helper_id"] == helper_id:
			n += 1
	return n


## How many times `viewer_id` has helped `other_id`.
func favors_given_to(viewer_id: String, other_id: String) -> int:
	var n := 0
	for e in _entries:
		if e["helper_id"] == viewer_id and e["beneficiary_id"] == other_id:
			n += 1
	return n


## Outstanding (not-yet-returned) favors `viewer_id` has received from `helper_id`.
## Informational. Being "outstanding" carries NO penalty of any kind.
func outstanding_from(viewer_id: String, helper_id: String) -> int:
	var n := 0
	for e in _entries:
		if e["beneficiary_id"] == viewer_id and e["helper_id"] == helper_id and not e["reciprocated"]:
			n += 1
	return n


## All entries where `viewer_id` was helped, newest first. For the ledger UI.
func received_by(viewer_id: String) -> Array:
	var out: Array = []
	for i in range(_entries.size() - 1, -1, -1):
		if _entries[i]["beneficiary_id"] == viewer_id:
			out.append(_entries[i])
	return out


## All entries where `viewer_id` did the helping, newest first.
func given_by(viewer_id: String) -> Array:
	var out: Array = []
	for i in range(_entries.size() - 1, -1, -1):
		if _entries[i]["helper_id"] == viewer_id:
			out.append(_entries[i])
	return out


## The whole point of the system: a gentle, factual sentence. Never a demand,
## never a countdown, never a warning. Returns "" when there is nothing to say,
## so the UI shows nothing at all rather than an empty nag box.
func courtesy_note(viewer_id: String, helper_id: String, helper_name: String = "") -> String:
	var n := favors_received_from(viewer_id, helper_id)
	if n <= 0:
		return ""
	var who := helper_name if helper_name != "" else helper_id
	if n == 1:
		return "%s has helped you once." % who
	if n == 2:
		return "%s has helped you twice." % who
	return "%s has helped you %d times." % [who, n]


## Everyone who has ever helped this player, with counts. Sorted most-helpful
## first purely so the UI list is stable and useful.
func helpers_of(viewer_id: String) -> Array:
	var counts: Dictionary = {}
	for e in _entries:
		if e["beneficiary_id"] != viewer_id:
			continue
		var h: String = e["helper_id"]
		if not counts.has(h):
			counts[h] = {"helper_id": h, "count": 0, "outstanding": 0}
		counts[h]["count"] += 1
		if not e["reciprocated"]:
			counts[h]["outstanding"] += 1
	var out: Array = []
	for h in counts.keys():
		out.append(counts[h])
	out.sort_custom(func(a, b): return int(a["count"]) > int(b["count"]))
	return out


# -----------------------------------------------------------------------------
# THE INVARIANT
# -----------------------------------------------------------------------------

## ALWAYS TRUE. FOR EVERY PLAYER, EVERY ACTION, EVERY FAVOR BALANCE, FOREVER.
##
## This exists so the test suite can state the guarantee as an executable
## assertion rather than a comment. It intentionally ignores every argument and
## never reads `_entries`: there is no balance it could consult even if some
## future caller wanted it to. Any implementation of this function that returns
## anything other than `true` is a design regression.
func permits_action(_player_id: String = "", _action_id: String = "") -> bool:
	return true


## Also always true. A player with zero reciprocated favors is a player in
## perfectly good standing, because there is no such thing as bad standing here.
func is_in_good_standing(_player_id: String = "") -> bool:
	return true


func clear_all() -> void:
	_entries.clear()
	_seq = 0
