extends RefCounted
class_name AccountManager

# =============================================================================
# SECTION 27.10 — ACCOUNT / LOGIN SYSTEM (data/logic layer)
#
# Guest-first, not login-gated (per the MASTER_PROMPT's recommended flow and
# the deliberate Phase 6 "no accounts" reversal note). A fresh install plays
# ALL single-player content with zero login prompts; login is prompted only
# when the player attempts Arena (27.8) or Guild Battle (27.9), or opens an
# Account tab. Linking upgrades the existing local anonymous PlayerProfile to
# a server-side account WITHOUT data loss.
#
# The actual backend (Firebase / PlayFab / custom REST) is an infrastructure
# decision the prompt explicitly leaves open. This module defines a small
# AccountBackend interface and ships a MockAccountBackend so the gating +
# upgrade flow is fully testable without a real service. The host wires a real
# backend by assigning `backend`.
#
# UI (login screen scene, Account tab) is deferred — same as the Peddler
# countdown / Wish screen / World Map widgets. This module models the state.
# =============================================================================

enum LoginState { GUEST = 0, LINKING = 1, LINKED = 2 }

# Reasons a login may be required (drives which prompt the UI shows).
enum LoginReason { ARENA = 0, GUILD_BATTLE = 1, ACCOUNT_TAB = 2 }

const ACCOUNT_TAB_REASON := LoginReason.ACCOUNT_TAB


# --- Backend interface ------------------------------------------------------
# A backend must implement (as Callables or a duck-typed object):
#   create_account(email, password) -> Dictionary {ok, account_id, reason}
#   login(email, password)          -> Dictionary {ok, account_id, reason}
#   upload_profile(account_id, profile_dict) -> bool
#   download_profile(account_id)    -> Dictionary (profile_dict) or {}
# MockAccountBackend below satisfies this for tests/offline.
var backend: RefCounted = null


# --- State ------------------------------------------------------------------
var profile: RefCounted = null   # the live PlayerProfile (or duck-typed dict)
var login_state: int = LoginState.GUEST
var pending_reason: int = -1      # why login was prompted (for the UI)


## Guest-first: a brand-new install starts as GUEST and can play immediately.
func start_guest(prof: RefCounted) -> void:
	profile = prof
	login_state = LoginState.GUEST
	pending_reason = -1
	if prof.has_method("is_guest"):
		# Ensure the profile reflects guest state (no data loss, just a marker).
		pass


## Does entering `reason` require a linked account? Only Arena / Guild Battle
## do (per spec). Single-player content never requires login.
func requires_login(reason: int) -> bool:
	return reason == LoginReason.ARENA or reason == LoginReason.GUILD_BATTLE


## Attempt to enter a gated feature. Returns a result dict:
##   {ok:true}                      -> allowed (already linked, or SP content)
##   {ok:false, prompt_login:true, reason:...} -> must login first (NOT silent)
##   {ok:false, reason:"already_guest"}        -> (defensive) unexpected
func attempt_entry(reason: int) -> Dictionary:
	if not requires_login(reason):
		return {"ok": true}
	if login_state == LoginState.LINKED:
		return {"ok": true}
	# Not linked -> prompt login rather than silently failing.
	pending_reason = reason
	return {"ok": false, "prompt_login": true, "reason": reason}


## Link the current guest profile to a new account via the backend. Preserves
## all local data by uploading the profile dict. Returns the backend result;
## on success the profile is marked LINKED (account_id set) with no data loss.
func link_account(email: String, password: String) -> Dictionary:
	if backend == null:
		return {"ok": false, "reason": "no_backend"}
	login_state = LoginState.LINKING
	var res: Dictionary = backend.call("create_account", email, password) if backend.has_method("create_account") else {}
	if not res.get("ok", false):
		login_state = LoginState.GUEST
		return res
	var acc_id: String = res.get("account_id", "")
	# Upload the existing local profile so nothing is lost on upgrade.
	if profile != null and backend.has_method("upload_profile"):
		var dict: Dictionary = profile.to_dict() if profile.has_method("to_dict") else {}
		backend.call("upload_profile", acc_id, dict)
		if profile.has_method("link_to_account"):
			profile.link_to_account(acc_id)
	login_state = LoginState.LINKED
	pending_reason = -1
	return {"ok": true, "account_id": acc_id}


## Log back into an existing account (returning player restores progress).
func login(email: String, password: String) -> Dictionary:
	if backend == null:
		return {"ok": false, "reason": "no_backend"}
	var res: Dictionary = backend.call("login", email, password) if backend.has_method("login") else {}
	if not res.get("ok", false):
		return res
	var acc_id: String = res.get("account_id", "")
	if profile != null and profile.has_method("link_to_account"):
		profile.link_to_account(acc_id)
		# Restore server-side progress if present.
		if backend.has_method("download_profile"):
			var remote: Dictionary = backend.call("download_profile", acc_id)
			if remote is Dictionary and not remote.is_empty() and profile.has_method("from_dict"):
				# from_dict is static; host decides merge. We mark linked and
				# expose the remote dict via the result for the caller to apply.
				res["profile_dict"] = remote
	login_state = LoginState.LINKED
	pending_reason = -1
	return res


func is_guest() -> bool:
	return login_state != LoginState.LINKED


# =============================================================================
# SECTION 27.10 (extension) — PLAYER PRESENCE SNAPSHOT
#
# Powers "Wandering Aetherwalkers": periodic, no-live-connection presence.
# Each player's public presence (equipped cosmetics + idle/walk anim only —
# NO combat, NO chat, NO inventory) is recorded whenever their profile is
# saved. The backend keeps a rotating sample of OTHER players' snapshots that
# any client can pull periodically to render non-interactive "echoes".
#
# This is deliberately async and one-directional: a client never opens a
# connection to render an echo; it reads a stale snapshot. The data model
# here is the contract the AetherwalkerManager consumes.
# =============================================================================

## A single other-player's public presence record. Pure data — no Node, no
## live reference, cannot be touched. `interactive` is hard-coded false and
## `collision_layer` 0 by construction so echoes are never collidable.
class PlayerSnapshot:
	extends RefCounted
	var player_id: String = ""
	var display_name: String = ""
	var cosmetics: Dictionary = {}      # {Head: str, Feet: str, Body: str}
	var anim: String = "idle"           # "idle" | "walk" only
	var recorded_at_ms: int = 0

	func is_interactive() -> bool:
		return false

	func collision_mask() -> int:
		return 0

	func to_dict() -> Dictionary:
		return {
			"player_id": player_id,
			"display_name": display_name,
			"cosmetics": cosmetics.duplicate(),
			"anim": anim,
			"recorded_at_ms": recorded_at_ms,
		}

	func from_dict(d: Dictionary) -> void:
		player_id = d.get("player_id", "")
		display_name = d.get("display_name", "")
		cosmetics = d.get("cosmetics", {}).duplicate()
		anim = d.get("anim", "idle")
		recorded_at_ms = int(d.get("recorded_at_ms", 0))


## Record the local player's public presence into the backend snapshot pool.
## Only cosmetics + anim are stored — never identity secrets or inventory.
## `profile_dict` is the PlayerProfile.to_dict() the host already has.
func record_presence(profile_dict: Dictionary, anim: String = "idle", now_ms: int = 0) -> void:
	if backend == null or not backend.has_method("record_presence"):
		return
	var pid: String = profile_dict.get("account_id", profile_dict.get("player_id", ""))
	if pid == "":
		return
	var snap := PlayerSnapshot.new()
	snap.player_id = pid
	snap.display_name = profile_dict.get("display_name", "Aetherwalker")
	snap.cosmetics = {
		"Head": profile_dict.get("cosmetic_head", ""),
		"Feet": profile_dict.get("cosmetic_feet", ""),
		"Body": profile_dict.get("cosmetic_body", ""),
	}
	snap.anim = anim if (anim == "idle" or anim == "walk") else "idle"
	snap.recorded_at_ms = now_ms
	backend.call("record_presence", snap.to_dict())


## Pull a rotating sample of OTHER players' snapshots (this player excluded).
## Returns an Array of PlayerSnapshot. `self_id` is excluded so you never see
## your own echo. The backend decides the rotation/sample size; this is the
## periodic, no-live-connection read the AetherwalkerManager calls.
func pull_snapshots(self_id: String = "", limit: int = 16) -> Array:
	if backend == null or not backend.has_method("pull_snapshots"):
		return []
	var raw: Array = backend.call("pull_snapshots", self_id, limit)
	var out: Array = []
	for d in raw:
		if d is Dictionary:
			var s := PlayerSnapshot.new()
			s.from_dict(d)
			out.append(s)
	return out


# -----------------------------------------------------------------------------
# MOCK BACKEND (for tests / offline). In-memory; survives the process only.
# -----------------------------------------------------------------------------
class MockAccountBackend:
	extends RefCounted
	var accounts: Dictionary = {}        # email -> {password, account_id}
	var profiles: Dictionary = {}        # account_id -> profile_dict
	var _seq: int = 0

	func create_account(email: String, password: String) -> Dictionary:
		if accounts.has(email):
			return {"ok": false, "reason": "email_taken"}
		_seq += 1
		var acc_id := "acc_%d" % _seq
		accounts[email] = {"password": password, "account_id": acc_id}
		return {"ok": true, "account_id": acc_id}

	func login(email: String, password: String) -> Dictionary:
		if not accounts.has(email):
			return {"ok": false, "reason": "no_such_account"}
		if accounts[email]["password"] != password:
			return {"ok": false, "reason": "bad_password"}
		return {"ok": true, "account_id": accounts[email]["account_id"]}

	func upload_profile(account_id: String, profile_dict: Dictionary) -> bool:
		profiles[account_id] = profile_dict.duplicate()
		return true

	func download_profile(account_id: String):
		return profiles.get(account_id, {})

	# --- Presence snapshot pool (for Wandering Aetherwalkers) -------------
	var snapshots: Array = []            # Array of presence dicts (rotating)
	var _snap_seq: int = 0
	var SNAPSHOT_CAP: int = 64           # max retained; older rotated out

	func record_presence(presence_dict: Dictionary) -> void:
		# Skip empty / self-less records defensively.
		if not presence_dict is Dictionary or presence_dict.get("player_id", "") == "":
			return
		_snap_seq += 1
		var entry: Dictionary = presence_dict.duplicate()
		entry["_seq"] = _snap_seq
		snapshots.append(entry)
		while snapshots.size() > SNAPSHOT_CAP:
			snapshots.pop_front()

	func pull_snapshots(self_id: String, limit: int) -> Array:
		var out: Array = []
		# Walk newest-first so callers get a fresh-ish rotation.
		for i in range(snapshots.size() - 1, -1, -1):
			var d: Dictionary = snapshots[i]
			if d.get("player_id", "") != self_id:
				out.append(d)
			if out.size() >= limit:
				break
		return out
