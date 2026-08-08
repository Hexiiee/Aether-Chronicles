extends RefCounted
class_name GuildBoardManager

# =============================================================================
# FEATURE 3 — GUILD MESSAGE BOARD (async mailbox / board)
#
# A per-guild board where members leave notes and the system posts automated
# updates (e.g. "X won a Guild Battle match", "Y reached Aetherling Lv 200").
# Reuses the existing guild-roster MERGE model (see GuildData.merge_from):
# boards are keyed by guild_id, exchanged as dicts, and merged with the same
# last-write-wins / additive rules so they work async across the P2P mesh.
#
# SCOPING: a board is only visible to members of that guild. get_posts() takes
# the viewer's guild membership; non-members receive an empty list — verified
# by test. Posts never leak across guild boundaries (guild_id MUST match on
# merge, same guard as GuildData).
# =============================================================================

const POST_KIND_MEMBER := "member"
const POST_KIND_SYSTEM := "system"

var _boards: Dictionary = {}   # guild_id -> Array[Dictionary]


## Ensure a board exists for a guild (idempotent).
func _board(guild_id: String) -> Array:
	if not _boards.has(guild_id):
		_boards[guild_id] = []
	return _boards[guild_id]


## A member leaves a note. `author_id` must be a member of `guild_id` (the
## caller enforces membership; we still tag the post so it's attributable).
## Returns the created post, or null if the guild has no board context.
func add_member_post(guild_id: String, author_id: String, text: String) -> Variant:
	if guild_id == "":
		return null
	var board := _board(guild_id)
	var post := {
		"id": "gb_%s_%s_%d" % [guild_id, author_id, board.size() + 1],
		"guild_id": guild_id,
		"kind": POST_KIND_MEMBER,
		"author_id": author_id,
		"text": text,
		"created_at_ms": 0,
	}
	board.append(post)
	return post


## The system posts an automated update (match win, level milestone, etc.).
func add_system_post(guild_id: String, text: String) -> Variant:
	if guild_id == "":
		return null
	var board := _board(guild_id)
	var post := {
		"id": "gb_%s_%s_%d" % [guild_id, "system", board.size() + 1],
		"guild_id": guild_id,
		"kind": POST_KIND_SYSTEM,
		"author_id": "system",
		"text": text,
		"created_at_ms": 0,
	}
	board.append(post)
	return post


## Posts visible to a viewer. SCOPING: only returns posts for guilds the viewer
## is a member of (membership checked by the caller via GuildData). A viewer who
## is not a member of `guild_id` gets an empty array — posts never cross guilds.
func get_posts(guild_id: String, viewer_is_member: bool) -> Array:
	if not viewer_is_member:
		return []
	if not _boards.has(guild_id):
		return []
	return _boards[guild_id].duplicate()


## Merge another board's posts INTO this manager (async sync across the mesh).
## Mirrors GuildData.merge_from: guild_id must match or the merge is rejected;
## posts are unioned by id (dedup), new ids appended. Returns true if changed.
func merge_board(guild_id: String, other_posts: Array) -> bool:
	if guild_id == "":
		return false
	var board := _board(guild_id)
	var existing: Dictionary = {}
	for p in board:
		existing[p["id"]] = true
	var changed := false
	for p in other_posts:
		if p is Dictionary and p.get("guild_id", "") == guild_id and not existing.has(p["id"]):
			board.append(p.duplicate())
			existing[p["id"]] = true
			changed = true
	return changed


## Serialize a guild's board for transport/merge.
func board_to_dict(guild_id: String) -> Array:
	if not _boards.has(guild_id):
		return []
	return _boards[guild_id].duplicate()


func clear_all() -> void:
	_boards.clear()
