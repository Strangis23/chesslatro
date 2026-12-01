class_name TrophyManager
extends RefCounted

## Persistent Trophy Cabinet manager tracking campaign milestones across all
## 12 combinations of Game Mode (Normal, Unrestricted, Restricted) x Speed (Normal, Rapid, Blitz, Bullet).
##
## Ranked Trophy Milestones (earned by defeating Major Bosses at every 8th square):
##  - Major Boss 1 (Square 8)  -> Beginner Trophy
##  - Major Boss 2 (Square 16) -> Intermediate Trophy
##  - Major Boss 4 (Square 32) -> Advanced Trophy
##  - Major Boss 6 (Square 48) -> Master Trophy
##  - Major Boss 8 (Square 64) -> Grand Master Trophy

const DEFAULT_SAVE_PATH := "user://trophy_cabinet.json"

const TROPHY_NONE := 0
const TROPHY_BEGINNER := 1
const TROPHY_INTERMEDIATE := 2
const TROPHY_ADVANCED := 3
const TROPHY_MASTER := 4
const TROPHY_GRANDMASTER := 5

const TROPHY_TIERS := {
	TROPHY_NONE: {
		"rank": TROPHY_NONE,
		"name": "Unranked",
		"short": "Unranked",
		"req_bosses": 0,
		"req_square": 0,
		"icon": "",
		"color": Color(0.45, 0.50, 0.58),
	},
	TROPHY_BEGINNER: {
		"rank": TROPHY_BEGINNER,
		"name": "Beginner Trophy",
		"short": "Beginner",
		"req_bosses": 1,
		"req_square": 8,
		"icon": "res://assets/trophies/trophy_beginner.png",
		"color": Color(0.84, 0.54, 0.30),
	},
	TROPHY_INTERMEDIATE: {
		"rank": TROPHY_INTERMEDIATE,
		"name": "Intermediate Trophy",
		"short": "Intermediate",
		"req_bosses": 2,
		"req_square": 16,
		"icon": "res://assets/trophies/trophy_intermediate.png",
		"color": Color(0.84, 0.88, 0.95),
	},
	TROPHY_ADVANCED: {
		"rank": TROPHY_ADVANCED,
		"name": "Advanced Trophy",
		"short": "Advanced",
		"req_bosses": 4,
		"req_square": 32,
		"icon": "res://assets/trophies/trophy_advanced.png",
		"color": Color(0.34, 0.72, 1.0),
	},
	TROPHY_MASTER: {
		"rank": TROPHY_MASTER,
		"name": "Master Trophy",
		"short": "Master",
		"req_bosses": 6,
		"req_square": 48,
		"icon": "res://assets/trophies/trophy_master.png",
		"color": Color(0.98, 0.32, 0.42),
	},
	TROPHY_GRANDMASTER: {
		"rank": TROPHY_GRANDMASTER,
		"name": "Grand Master Trophy",
		"short": "Grand Master",
		"req_bosses": 8,
		"req_square": 64,
		"icon": "res://assets/trophies/trophy_grandmaster.png",
		"color": Color(1.0, 0.85, 0.30),
	},
}

const ORDERED_RANKS: Array[int] = [
	TROPHY_BEGINNER,
	TROPHY_INTERMEDIATE,
	TROPHY_ADVANCED,
	TROPHY_MASTER,
	TROPHY_GRANDMASTER,
]

var save_path: String = DEFAULT_SAVE_PATH
var records: Dictionary = {} # key "mode_speed" -> {best_game, bosses_beaten, highest_trophy}


func _init(custom_save_path: String = DEFAULT_SAVE_PATH) -> void:
	save_path = custom_save_path
	load_cabinet()


static func slot_key(mode: int, speed: int) -> String:
	return "%d_%d" % [mode, speed]


static func trophy_rank_for_bosses(bosses_beaten: int) -> int:
	if bosses_beaten >= 8:
		return TROPHY_GRANDMASTER
	if bosses_beaten >= 6:
		return TROPHY_MASTER
	if bosses_beaten >= 4:
		return TROPHY_ADVANCED
	if bosses_beaten >= 2:
		return TROPHY_INTERMEDIATE
	if bosses_beaten >= 1:
		return TROPHY_BEGINNER
	return TROPHY_NONE


static func trophy_awarded_at_boss(boss_num: int) -> int:
	match boss_num:
		1: return TROPHY_BEGINNER
		2: return TROPHY_INTERMEDIATE
		4: return TROPHY_ADVANCED
		6: return TROPHY_MASTER
		8: return TROPHY_GRANDMASTER
	return TROPHY_NONE


func get_slot_record(mode: int, speed: int) -> Dictionary:
	var k := slot_key(mode, speed)
	if not records.has(k):
		return {
			"best_game": 0,
			"bosses_beaten": 0,
			"highest_trophy": TROPHY_NONE,
			"best_elo": 0,
		}
	var rec: Dictionary = records[k].duplicate()
	if not rec.has("best_elo"):
		rec["best_elo"] = 0
	return rec


## Records a completed battle (1..64) and updates Best ELO. Returns newly unlocked Trophy rank (or TROPHY_NONE).
func record_victory(mode: int, speed: int, game_cleared: int, current_elo: int = 0) -> int:
	var k := slot_key(mode, speed)
	var cur := get_slot_record(mode, speed)
	var prev_rank: int = int(cur["highest_trophy"])

	if game_cleared > int(cur["best_game"]):
		cur["best_game"] = game_cleared

	if current_elo > int(cur.get("best_elo", 0)):
		cur["best_elo"] = current_elo

	if game_cleared % 8 == 0:
		var boss_num := int(game_cleared / 8.0)
		if boss_num > int(cur["bosses_beaten"]):
			cur["bosses_beaten"] = boss_num

	var new_rank := trophy_rank_for_bosses(int(cur["bosses_beaten"]))
	cur["highest_trophy"] = maxi(prev_rank, new_rank)
	records[k] = cur
	save_cabinet()

	if new_rank > prev_rank:
		return new_rank
	return TROPHY_NONE


func record_elo(mode: int, speed: int, current_elo: int) -> void:
	var k := slot_key(mode, speed)
	var cur := get_slot_record(mode, speed)
	if current_elo > int(cur.get("best_elo", 0)):
		cur["best_elo"] = current_elo
		records[k] = cur
		save_cabinet()


func get_total_trophies_unlocked() -> int:
	var total := 0
	for m in range(3):
		for s in range(4):
			var rec := get_slot_record(m, s)
			var bosses: int = int(rec["bosses_beaten"])
			for r in ORDERED_RANKS:
				if bosses >= int(TROPHY_TIERS[r]["req_bosses"]):
					total += 1
	return total


func get_grandmaster_count() -> int:
	var gm := 0
	for m in range(3):
		for s in range(4):
			var rec := get_slot_record(m, s)
			if int(rec["highest_trophy"]) >= TROPHY_GRANDMASTER:
				gm += 1
	return gm


func save_cabinet() -> void:
	if save_path.is_empty():
		return
	var f := FileAccess.open(save_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(records, "\t"))
		f.close()


func load_cabinet() -> void:
	records.clear()
	if save_path.is_empty() or not FileAccess.file_exists(save_path):
		return
	var f := FileAccess.open(save_path, FileAccess.READ)
	if f == null:
		return
	var txt := f.get_as_text()
	f.close()
	var parsed = JSON.parse_string(txt)
	if parsed is Dictionary:
		records = parsed
