extends Resource
class_name AccountBackendConfig

# =============================================================================
# SECTION 27.10 — ACCOUNT BACKEND CONFIG (provider-agnostic, PlayFab-shaped)
#
# The single place where the real backend is described. The code does NOT pick
# a vendor (the MASTER_PROMPT explicitly left §27.10's provider open). This file
# is the config block you fill in once you commit to a host — everything else
# (account_backend_http.gd) reads from here, so swapping providers later is a
# config + adapter change, never a consumer change.
#
# WHY PLAYFAB-SHAPED: your target provider is PlayFab, whose primitives map
# closely onto what is already built:
#   - PlayFab Title Player / Player Profile  <-> our PlayerProfile (upload/download)
#   - PlayFab Statistics                   <-> our 5 leaderboard categories
#     (a Statistic per category; per-dungeon = a scoped Statistic or a
#      per-dungeon statistic name; guild standings = a guild-scoped statistic)
#   - PlayFab Groups (Entity Groups)       <-> our GuildData rosters
#   - PlayFab presence / always-available   <-> our Aetherwalker snapshot pool
# The endpoint paths below use a neutral REST shape but are commented with the
# PlayFab call they correspond to, so the eventual wiring is a clean fit.
#
# DEFAULTS ARE EMPTY / DISABLED. Until base_url is set, the adapter falls back
# to offline (local cache only) — identical behaviour to the old MockAccountBackend
# for testing and for players who have not linked an account. This keeps the
# game fully playable (guest-first) with no backend configured.
# =============================================================================

# Set to true only once base_url + credentials are filled in. When false, the
# adapter runs in offline mode (local cache, no network calls).
var enabled: bool = false

# Base URL of the backend. For a custom REST host this is your server root; for
# PlayFab it is the regional data-plane URL (e.g. https://<titleId>.playfabapi.com).
var base_url: String = ""

# PlayFab Title ID (used to build the endpoint host and as the title scoping).
# Ignored for a generic custom REST backend.
var playfab_title_id: String = ""

# Credentials. For PlayFab these are TITLE/SERVER keys (server-side only — never
# ship a title secret in a client build; the real integration should proxy
# through your own server or use PlayFab's client login + entity tokens). Left
# empty on purpose; the host fills them via set_from_dict() at deploy time.
var api_key: String = ""
var client_secret: String = ""

# Optional header name for the API key (e.g. "X-SecretKey" for PlayFab server
# calls, or "X-Authorization" for entity-token calls).
var auth_header: String = "X-SecretKey"

# Per-route path templates (relative to base_url). Shaped to read like PlayFab's
# REST surface so the mapping is obvious; a custom REST host implements the same
# paths. {title} is replaced with playfab_title_id at request time.
const ROUTES: Dictionary = {
	# Player accounts / auth
	"create_account": "/Title/{title}/Account/Register",          # PlayFab Client/RegisterPlayFabUser
	"login":          "/Title/{title}/Account/Login",             # PlayFab Client/LoginWithEmailAddress
	"upload_profile": "/Title/{title}/Player/UpdateUserData",     # PlayFab Server/UpdateUserData (Player Data)
	"download_profile": "/Title/{title}/Player/GetUserData",     # PlayFab Server/GetUserData
	# Aetherwalker presence snapshots
	"record_presence": "/Title/{title}/Presence/Record",          # PlayFab lightweight always-available entity data
	"pull_snapshots":   "/Title/{title}/Presence/Query",          # PlayFab GetTitleData / entity query
	# Leaderboards (PlayFab Statistics: one statistic per category)
	"submit_score":      "/Title/{title}/Leaderboard/Submit",    # PlayFab Server/UpdatePlayerStatistics
	"pull_leaderboard":  "/Title/{title}/Leaderboard/Get",        # PlayFab Server/GetLeaderboard / GetFriendLeaderboard
	"reset_leaderboard": "/Title/{title}/Leaderboard/Reset",      # PlayFab ResetPlayerStatistics
}

# How often (seconds) the adapter auto-refreshes pull-style caches (snapshots,
# leaderboards, profile) while the player is online. Mirrors the snapshot
# cadence already used by the leaderboard (15 min) and Aetherwalker pool.
const DEFAULT_REFRESH_INTERVAL_SEC: float = 900.0

var refresh_interval_sec: float = DEFAULT_REFRESH_INTERVAL_SEC


## Build a full URL for a named route, substituting the title id.
func route_url(route: String) -> String:
	if base_url == "":
		return ""
	var path: String = ROUTES.get(route, "")
	path = path.replace("{title}", playfab_title_id)
	return base_url.rstrip("/") + path


## True only when a real backend is both enabled AND configured.
func is_live() -> bool:
	return enabled and base_url != ""


## Replace config from a dictionary (deploy-time injection; never hard-coded).
func set_from_dict(d: Dictionary) -> void:
	enabled = bool(d.get("enabled", enabled))
	base_url = str(d.get("base_url", base_url))
	playfab_title_id = str(d.get("playfab_title_id", playfab_title_id))
	api_key = str(d.get("api_key", api_key))
	client_secret = str(d.get("client_secret", client_secret))
	auth_header = str(d.get("auth_header", auth_header))
	refresh_interval_sec = float(d.get("refresh_interval_sec", refresh_interval_sec))


func to_dict() -> Dictionary:
	return {
		"enabled": enabled,
		"base_url": base_url,
		"playfab_title_id": playfab_title_id,
		"api_key": api_key,
		"client_secret": client_secret,
		"auth_header": auth_header,
		"refresh_interval_sec": refresh_interval_sec,
	}
