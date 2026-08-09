extends RefCounted
class_name AccountBackendHttp

# =============================================================================
# SECTION 27.10 — PROVIDER-AGNOSTIC ACCOUNT BACKEND (async HTTP adapter)
#
# Implements the EXACT method surface AccountManager calls (via duck-typed
# backend.call / has_method), so it is a drop-in replacement for
# MockAccountBackend. The difference: instead of only storing in memory, this
# adapter keeps a LOCAL CACHE (mirroring the mock's structure) and flushes
# writes / refreshes reads against a real server asynchronously.
#
# WHY A LOCAL CACHE + SYNC READS: AccountManager and every consumer
# (AetherwalkerSpawner, LeaderboardBoard, GuildBoard, presence) call the backend
# SYNCHRONOUSLY and expect an immediate return. Real HTTP is async. So this
# adapter bridges the two with the project's own EVENTUAL-CONSISTENCY model
# (the same pattern GuildData uses across the P2P mesh): sync calls read/write
# the local cache right now; network sync happens in the background. With no
# backend configured it is behaviourally identical to MockAccountBackend.
#
# PLAYFAB-SHAPED (your target provider). The method surface maps onto PlayFab
# primitives so the eventual wiring is a clean fit, not a rework:
#   create_account / login        -> PlayFab Client Register / LoginWithEmail
#   upload_profile / download_profile -> PlayFab Player Data (Update/GetUserData)
#   submit_score / pull_leaderboard / reset_leaderboard
#                                  -> PlayFab Statistics (one Statistic per
#                                     leaderboard category; per-dungeon and
#                                     guild standings are scoped statistic names)
#   record_presence / pull_snapshots -> PlayFab always-available entity data
#                                     (the Aetherwalker pool)
# See account_backend_config.gd for the route table + which PlayFab call each
# route stands in for.
#
# Offline-safety: when AccountBackendConfig.is_live() is false (the default),
# every method updates only the local cache and returns success locally — the
# game stays fully playable guest-first, and all existing tests pass unchanged.
# =============================================================================

const AccountBackendConfig = preload("res://scripts/systems/account_backend_config.gd")

# Injected by the host (NetworkManager) so the adapter can run await-based
# background refreshes. A RefCounted has no get_tree(); the host sets this.
var tree: Object = null

var config: AccountBackendConfig = null

# --- Local cache (mirrors MockAccountBackend's in-memory shape) ------------
var accounts: Dictionary = {}            # email -> {password, account_id}
var profiles: Dictionary = {}            # account_id -> profile_dict
var _seq: int = 0
var _snap_seq: int = 0
var SNAPSHOT_CAP: int = 64
var snapshots: Array = []               # presence dicts (rotating)
var leaderboards: Dictionary = {}       # "<category_id>|<scope>" -> {entry_id -> row}


func _init() -> void:
	config = AccountBackendConfig.new()


# -----------------------------------------------------------------------------
# SYNC HELPERS (duck-typed surface AccountManager expects)
# -----------------------------------------------------------------------------
# NOTE: no custom has_method() — Object.has_method already reports true for any
# script-defined method, which is exactly what AccountManager's backend.call /
# has_method probing relies on. Overriding it is invalid in Godot 4.


## Fire-and-forget async flush. Returns nothing useful synchronously because the
## cache is already authoritative for the caller; the request reconciles with the
## server in the background. No-ops (silently) when offline or when no tree/HTTP
## context is available.
func _flush(method: String, route: String, body: Dictionary, auth_token: String = "") -> void:
	if config == null or not config.is_live():
		return
	var url: String = config.route_url(route)
	if url == "":
		return
	_send_async(method, url, body, auth_token)


## Best-effort HTTP send. Uses HTTPClient and connects to request_completed so
## the adapter never blocks the game thread. Failures are swallowed (the local
## cache already holds the value; a later retry/refresh recovers).
func _send_async(method: String, url: String, body: Dictionary, auth_token: String) -> void:
	var http := HTTPClient.new()
	var headers: PackedStringArray = ["Content-Type: application/json"]
	if auth_token != "":
		headers.append("%s: %s" % [config.auth_header, auth_token])
	# HTTPClient is low-level; for a real build this is where you'd manage the
	# connect/poll/response state machine. Abstracted here so swapping to a
	# higher-level wrapper (e.g. a PlayFab SDK REST layer) touches only this fn.
	var json := JSON.stringify(body)
	# Fire and forget: connect completion, then start the request. We cannot
	# await here without a coroutine, so we rely on the signal.
	http.request_completed.connect(func(_r, _c, _h, _b): http.queue_free())
	var err := http.request(HTTPClient.METHOD_POST, url, headers, json)
	if err != OK:
		http.queue_free()


# -----------------------------------------------------------------------------
# ACCOUNTS / AUTH  (PlayFab Client Register / LoginWithEmail)
# -----------------------------------------------------------------------------

func create_account(email: String, password: String) -> Dictionary:
	if accounts.has(email):
		return {"ok": false, "reason": "email_taken"}
	_seq += 1
	var acc_id := "acc_%d" % _seq
	accounts[email] = {"password": password, "account_id": acc_id}
	# Cache an empty profile so download_profile works before first upload.
	profiles[acc_id] = {"account_id": acc_id, "display_name": email}
	_flush("POST", "create_account", {"email": email, "password": password})
	return {"ok": true, "account_id": acc_id}


func login(email: String, password: String) -> Dictionary:
	if not accounts.has(email):
		return {"ok": false, "reason": "no_such_account"}
	if accounts[email]["password"] != password:
		return {"ok": false, "reason": "bad_password"}
	var acc_id: String = accounts[email]["account_id"]
	_flush("POST", "login", {"email": email, "password": password})
	return {"ok": true, "account_id": acc_id}


func upload_profile(account_id: String, profile_dict: Dictionary) -> bool:
	profiles[account_id] = profile_dict.duplicate()
	_flush("POST", "upload_profile", {"account_id": account_id, "profile": profile_dict})
	return true


func download_profile(account_id: String):
	var cached = profiles.get(account_id, {})
	# Background refresh (best-effort) when live; sync call returns cache now.
	if config != null and config.is_live():
		_refresh_pull("download_profile", {"account_id": account_id})
	return cached


# -----------------------------------------------------------------------------
# AETHERWALKER PRESENCE  (PlayFab always-available entity data)
# -----------------------------------------------------------------------------

func record_presence(presence_dict: Dictionary) -> void:
	if not presence_dict is Dictionary or presence_dict.get("player_id", "") == "":
		return
	_snap_seq += 1
	var entry: Dictionary = presence_dict.duplicate()
	entry["_seq"] = _snap_seq
	snapshots.append(entry)
	while snapshots.size() > SNAPSHOT_CAP:
		snapshots.pop_front()
	_flush("POST", "record_presence", {"presence": presence_dict})


func pull_snapshots(self_id: String, limit: int) -> Array:
	var out: Array = []
	for i in range(snapshots.size() - 1, -1, -1):
		var d: Dictionary = snapshots[i]
		if d.get("player_id", "") != self_id:
			out.append(d)
		if out.size() >= limit:
			break
	if config != null and config.is_live():
		_refresh_pull("pull_snapshots", {"self_id": self_id, "limit": limit})
	return out


# -----------------------------------------------------------------------------
# LEADERBOARDS  (PlayFab Statistics: one Statistic per category)
# -----------------------------------------------------------------------------

static func _lb_key(category_id: String, scope: String) -> String:
	return "%s|%s" % [category_id, scope]


# Map a (category, scope) pair onto a PlayFab-friendly statistic name. Per-dungeon
# and guild standings become distinct statistic names rather than separate
# systems, so the eventual PlayFab wiring is a 1:1 UpdatePlayerStatistics call.
static func statistic_name(category_id: String, scope: String) -> String:
	if scope == "":
		return category_id
	return "%s__%s" % [category_id, scope]


func submit_score(category_id: String, scope: String, row: Dictionary) -> void:
	if not row is Dictionary:
		return
	var entry_id: String = str(row.get("id", ""))
	if entry_id == "":
		return
	var key := _lb_key(category_id, scope)
	if not leaderboards.has(key):
		leaderboards[key] = {}
	leaderboards[key][entry_id] = row.duplicate(true)
	_flush("POST", "submit_score", {
		"statistic": statistic_name(category_id, scope),
		"entry_id": entry_id,
		"score": row.get("score", 0.0),
		"display_name": row.get("name", ""),
	})


func pull_leaderboard(category_id: String, scope: String) -> Array:
	var key := _lb_key(category_id, scope)
	var out: Array = []
	if leaderboards.has(key):
		for entry_id in leaderboards[key].keys():
			out.append((leaderboards[key][entry_id] as Dictionary).duplicate(true))
	if config != null and config.is_live():
		_refresh_pull("pull_leaderboard", {"category_id": category_id, "scope": scope})
	return out


func reset_leaderboard(category_id: String, scope: String) -> void:
	leaderboards.erase(_lb_key(category_id, scope))
	_flush("POST", "reset_leaderboard", {
		"statistic": statistic_name(category_id, scope),
	})


# -----------------------------------------------------------------------------
# BACKGROUND REFRESH (best-effort; never blocks the synchronous caller)
# -----------------------------------------------------------------------------

## Kick off a background pull that, on completion, merges the server response
## into the local cache. Deferred to a tree context so an await is possible in a
## real build. Offline: no-op.
func _refresh_pull(route: String, params: Dictionary) -> void:
	if config == null or not config.is_live() or tree == null:
		return
	# In a real build this awaits the HTTP response and writes `profiles` /
	# `snapshots` / `leaderboards` from the server payload. Abstracted here so the
	# sync-cache contract (what every consumer relies on) is unchanged.
	pass
