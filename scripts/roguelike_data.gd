class_name RoguelikeData
extends RefCounted

## Static definitions for Chesslatro's 64-Game Chessboard Campaign:
## - 3 Game Modes (Normal, Unrestricted, Restricted)
## - 4 Speed Configurations (Normal, Rapid, Blitz, Bullet)
## - 4 Rarities & 8 Piece Abilities
## - 16 Passive Economy Skills
## - 64 Progressive Squares (8 Rows x 8 Squares):
##     * Minor Boss every 4th square (4, 12, 20, 28, 36, 44, 52, 60)
##     * Major Boss every 8th square (8, 16, 24, 32, 40, 48, 56, 64)
##     * AI Difficulty & Enemy Advanced Pieces scale up with every Row!

enum ArmyMode {
	NORMAL = 0,       # Pawns swap/replace with Pawns; Back row accepts any non-King piece
	UNRESTRICTED = 1, # Any non-King slot (front or back row) can swap/replace with any non-King piece
	RESTRICTED = 2,   # Standard chess slots only (Knight -> Knight, Rook -> Rook, Pawn -> Pawn, etc.)
}

enum SpeedConfig {
	NORMAL = 0, # Untimed
	RAPID = 1,  # 10:00 + 5s
	BLITZ = 2,  # 3:00 + 2s
	BULLET = 3, # 1:00 + 1s
}

const MODE_INFO := {
	ArmyMode.NORMAL: {
		"id": ArmyMode.NORMAL,
		"name": "Normal",
		"short": "Normal",
		"desc": "Pawns stay Pawns • Back row fits any piece",
	},
	ArmyMode.UNRESTRICTED: {
		"id": ArmyMode.UNRESTRICTED,
		"name": "Unrestricted",
		"short": "Free-for-All",
		"desc": "Any non-King square can hold any piece",
	},
	ArmyMode.RESTRICTED: {
		"id": ArmyMode.RESTRICTED,
		"name": "Restricted",
		"short": "Classic Slots",
		"desc": "Pieces only replace matching piece types",
	},
}

const SPEED_INFO := {
	SpeedConfig.NORMAL: {
		"id": SpeedConfig.NORMAL,
		"name": "Normal",
		"short": "Untimed",
		"base_sec": 0.0,
		"inc_sec": 0.0,
		"desc": "No chess clock — take your time",
	},
	SpeedConfig.RAPID: {
		"id": SpeedConfig.RAPID,
		"name": "Rapid",
		"short": "Rapid 10+5",
		"base_sec": 600.0,
		"inc_sec": 5.0,
		"desc": "10 min clock (+5s per move)",
	},
	SpeedConfig.BLITZ: {
		"id": SpeedConfig.BLITZ,
		"name": "Blitz",
		"short": "Blitz 3+2",
		"base_sec": 180.0,
		"inc_sec": 2.0,
		"desc": "3 min clock (+2s per move)",
	},
	SpeedConfig.BULLET: {
		"id": SpeedConfig.BULLET,
		"name": "Bullet",
		"short": "Bullet 1+1",
		"base_sec": 60.0,
		"inc_sec": 1.0,
		"desc": "1 min clock (+1s per move)",
	},
}

const RARITY_STANDARD := 0
const RARITY_COMMON := 1
const RARITY_UNCOMMON := 2
const RARITY_RARE := 3
const RARITY_LEGENDARY := 4

const RARITY_INFO := {
	RARITY_STANDARD: {
		"name": "Standard",
		"color": Color(0.68, 0.72, 0.78, 1.0),
		"bg": Color(0.15, 0.17, 0.21, 1.0),
	},
	RARITY_COMMON: {
		"name": "Common",
		"color": Color(0.84, 0.88, 0.94, 1.0),
		"bg": Color(0.17, 0.20, 0.25, 1.0),
	},
	RARITY_UNCOMMON: {
		"name": "Uncommon",
		"color": Color(0.24, 0.85, 0.50, 1.0),
		"bg": Color(0.11, 0.24, 0.18, 1.0),
	},
	RARITY_RARE: {
		"name": "Rare",
		"color": Color(0.32, 0.66, 0.98, 1.0),
		"bg": Color(0.11, 0.19, 0.32, 1.0),
	},
	RARITY_LEGENDARY: {
		"name": "Legendary",
		"color": Color(0.98, 0.76, 0.20, 1.0),
		"bg": Color(0.27, 0.20, 0.09, 1.0),
	},
}

const ABILITIES := {
	ChessEngine.AB_DOUBLE_MOVE: {
		"name": "Swift",
		"short": "Moves twice",
		"icon": "res://assets/icons/icon_swift.png",
		"color": Color(0.98, 0.82, 0.22),
		"power": 12,
		"desc": "Can move twice on your turn.",
	},
	ChessEngine.AB_EXTRA_STEP: {
		"name": "Extended",
		"short": "+1 reach",
		"icon": "res://assets/icons/icon_extended.png",
		"color": Color(0.22, 0.86, 0.98),
		"power": 2,
		"desc": "Extended range (Pawn +1, Knight 3×1, Queen +Knight).",
	},
	ChessEngine.AB_EXPLOSIVE: {
		"name": "Volatile",
		"short": "3×3 blast",
		"icon": "res://assets/icons/icon_explosive.png",
		"color": Color(1.0, 0.44, 0.16),
		"power": 3,
		"desc": "3×3 explosion on capture or Detonate (Kings safe).",
	},
	ChessEngine.AB_VENGEFUL: {
		"name": "Vengeful",
		"short": "KO attacker",
		"icon": "res://assets/icons/icon_vengeful.png",
		"color": Color(0.95, 0.24, 0.32),
		"power": 2,
		"desc": "Destroys any piece that captures it (Kings can't take it).",
	},
	ChessEngine.AB_SHIELDED: {
		"name": "Armored",
		"short": "1-hit shield",
		"icon": "res://assets/icons/icon_shield.png",
		"color": Color(0.38, 0.72, 1.0),
		"power": 2,
		"desc": "Blocks the first capture against it each match.",
	},
	ChessEngine.AB_MIDAS: {
		"name": "Gilded",
		"short": "+$4 on capture",
		"icon": "res://assets/icons/icon_midas.png",
		"color": Color(1.0, 0.80, 0.20),
		"power": 1,
		"desc": "Earns +$4 Gold each time it captures an enemy.",
	},
	ChessEngine.AB_GHOST: {
		"name": "Phantom",
		"short": "Phase through",
		"icon": "res://assets/icons/icon_ghost.png",
		"color": Color(0.74, 0.44, 1.0),
		"power": 2,
		"desc": "Passes through 1 ally (Knights also leap 2 squares).",
	},
	ChessEngine.AB_PHOENIX: {
		"name": "Immortal",
		"short": "Respawns once",
		"icon": "res://assets/icons/icon_phoenix.png",
		"color": Color(1.0, 0.56, 0.20),
		"power": 3,
		"desc": "Respawns on your back row the first time it dies.",
	},
}

const ALL_ABILITY_BITS: Array[int] = [
	ChessEngine.AB_DOUBLE_MOVE,
	ChessEngine.AB_EXTRA_STEP,
	ChessEngine.AB_EXPLOSIVE,
	ChessEngine.AB_VENGEFUL,
	ChessEngine.AB_SHIELDED,
	ChessEngine.AB_MIDAS,
	ChessEngine.AB_GHOST,
	ChessEngine.AB_PHOENIX,
]

const PASSIVES := {
	"blitz_clock": {
		"id": "blitz_clock",
		"name": "Blitz Clock",
		"tag": "SPEED",
		"rarity": RARITY_COMMON,
		"cost": 6,
		"short_desc": "2× fast-win Gold bonus",
		"desc": "Doubles fast-win Gold (+$2 per 2 turns under Par).",
	},
	"checkmate_express": {
		"id": "checkmate_express",
		"name": "Checkmate Express",
		"tag": "SPEED",
		"rarity": RARITY_UNCOMMON,
		"cost": 8,
		"short_desc": "Win in ≤12 turns: +$8",
		"desc": "Win in 12 turns or fewer for +$8 Gold.",
	},
	"opening_gambit": {
		"id": "opening_gambit",
		"name": "Opening Gambit",
		"tag": "SPEED",
		"rarity": RARITY_RARE,
		"cost": 10,
		"short_desc": "Win in ≤8 turns: +$15",
		"desc": "Win in 8 turns or fewer for +$15 Gold.",
	},
	"tempo_engine": {
		"id": "tempo_engine",
		"name": "Tempo Engine",
		"tag": "SPEED",
		"rarity": RARITY_UNCOMMON,
		"cost": 7,
		"short_desc": "+$1 per Check (max $8)",
		"desc": "Earn +$1 for every Check given (up to +$8).",
	},
	"bounty_hunter": {
		"id": "bounty_hunter",
		"name": "Bounty Hunter",
		"tag": "BOUNTY",
		"rarity": RARITY_COMMON,
		"cost": 6,
		"short_desc": "+$1 per enemy captured",
		"desc": "Earn +$1 for every enemy piece you capture.",
	},
	"war_profiteer": {
		"id": "war_profiteer",
		"name": "War Profiteer",
		"tag": "BOUNTY",
		"rarity": RARITY_UNCOMMON,
		"cost": 8,
		"short_desc": "+$2 per non-Pawn captured",
		"desc": "+$2 extra when capturing Knights, Bishops, Rooks, or Queens.",
	},
	"scorched_earth": {
		"id": "scorched_earth",
		"name": "Scorched Earth",
		"tag": "BOUNTY",
		"rarity": RARITY_RARE,
		"cost": 11,
		"short_desc": "8+ captures in match: +$12",
		"desc": "Capture 8+ enemy pieces in one match for +$12.",
	},
	"executioners_cut": {
		"id": "executioners_cut",
		"name": "Executioner's Cut",
		"tag": "BOUNTY",
		"rarity": RARITY_LEGENDARY,
		"cost": 15,
		"short_desc": "+10% payout per capture",
		"desc": "+10% total match Gold for each enemy piece captured.",
	},
	"compound_interest": {
		"id": "compound_interest",
		"name": "Compound Interest",
		"tag": "BANK",
		"rarity": RARITY_COMMON,
		"cost": 6,
		"short_desc": "Max interest $5 → $12",
		"desc": "Raises Bank Interest cap from $5 to $12 ($1 per $5 saved).",
	},
	"pawn_broker": {
		"id": "pawn_broker",
		"name": "Pawn Broker",
		"tag": "BANK",
		"rarity": RARITY_COMMON,
		"cost": 5,
		"short_desc": "1st Reroll FREE • +$2/win",
		"desc": "First shop Reroll is FREE, plus +$2 after every win.",
	},
	"golden_goose": {
		"id": "golden_goose",
		"name": "Golden Goose",
		"tag": "BANK",
		"rarity": RARITY_UNCOMMON,
		"cost": 8,
		"short_desc": "+$4 Gold every win",
		"desc": "Earn +$4 bonus Gold after every victory.",
	},
	"high_roller": {
		"id": "high_roller",
		"name": "High Roller",
		"tag": "BANK",
		"rarity": RARITY_RARE,
		"cost": 11,
		"short_desc": "2× Gold from Bosses",
		"desc": "Minor & Major Boss victories pay DOUBLE Gold.",
	},
	"demolition_expert": {
		"id": "demolition_expert",
		"name": "Demolition Expert",
		"tag": "COMBO",
		"rarity": RARITY_UNCOMMON,
		"cost": 8,
		"short_desc": "+$3 per enemy blasted",
		"desc": "Volatile blasts pay +$3 per enemy piece destroyed.",
	},
	"martyrs_dividend": {
		"id": "martyrs_dividend",
		"name": "Martyr's Dividend",
		"tag": "COMBO",
		"rarity": RARITY_UNCOMMON,
		"cost": 7,
		"short_desc": "+$4 on Vengeful/Immortal",
		"desc": "Earn +$4 whenever Vengeful or Immortal triggers.",
	},
	"overclocked": {
		"id": "overclocked",
		"name": "Overclocked",
		"tag": "COMBO",
		"rarity": RARITY_RARE,
		"cost": 10,
		"short_desc": "+$2 first Swift/Extended move",
		"desc": "Each Swift or Extended piece earns +$2 on its first move.",
	},
	"crown_jewels": {
		"id": "crown_jewels",
		"name": "Crown Jewels",
		"tag": "COMBO",
		"rarity": RARITY_LEGENDARY,
		"cost": 14,
		"short_desc": "+$2 per Rare/Legendary owned",
		"desc": "+$2 per win for each Rare or Legendary piece on your board.",
	},
	"field_medic": {
		"id": "field_medic",
		"name": "Field Medic",
		"tag": "RESCUE",
		"rarity": RARITY_COMMON,
		"cost": 6,
		"short_desc": "Auto-saves 1 lost piece",
		"desc": "Automatically saves your 1st lost Common/Uncommon piece for FREE.",
	},
	"salvage_corps": {
		"id": "salvage_corps",
		"name": "Battlefield Salvage",
		"tag": "RESCUE",
		"rarity": RARITY_UNCOMMON,
		"cost": 7,
		"short_desc": "+$3 per loss • -15% Buyback",
		"desc": "+$3 per lost upgraded piece and -15% Buyback cost.",
	},
	"war_insurance": {
		"id": "war_insurance",
		"name": "Royal War Insurance",
		"tag": "RESCUE",
		"rarity": RARITY_UNCOMMON,
		"cost": 8,
		"short_desc": "-35% Buyback cost",
		"desc": "Cuts post-battle Buyback cost by 35% (75% → 40%).",
	},
	"soul_anchor": {
		"id": "soul_anchor",
		"name": "Soul Anchor",
		"tag": "RESCUE",
		"rarity": RARITY_RARE,
		"cost": 11,
		"short_desc": "Best lost piece: FREE Buyback",
		"desc": "Your most expensive lost piece each match is FREE to reclaim.",
	},
}

# 8 Rows of the Campaign Chessboard (Ranks 1..8 = Games 1..64)
const ROWS := [
	{
		"row": 1,
		"rank_title": "Novice Courtyard",
		"ai_title": "Novice",
		"par_turns": 15,
		"base_reward": 5,
		"minor_boss_name": "Vanguard Captain",
		"minor_boss_desc": "Armored center pawns & Extended Knight",
		"major_boss_name": "The Pawn Wall",
		"major_boss_desc": "Armored front line • Unlocks Beginner Trophy",
	},
	{
		"row": 2,
		"rank_title": "Iron Garrison",
		"ai_title": "Club Novice",
		"par_turns": 16,
		"base_reward": 6,
		"minor_boss_name": "The Shieldbearer",
		"minor_boss_desc": "Extra Knights & Armored center",
		"major_boss_name": "The Iron Guard",
		"major_boss_desc": "Armored Rooks & Knights • Unlocks Intermediate Trophy",
	},
	{
		"row": 3,
		"rank_title": "Alchemist's Foundry",
		"ai_title": "Club Regular",
		"par_turns": 17,
		"base_reward": 8,
		"minor_boss_name": "Thorn Warden",
		"minor_boss_desc": "Vengeful & Volatile defenders",
		"major_boss_name": "The Powder Keg",
		"major_boss_desc": "3×3 Volatile Knights & Vengeful Bishops",
	},
	{
		"row": 4,
		"rank_title": "Crimson Cloister",
		"ai_title": "Class A",
		"par_turns": 18,
		"base_reward": 10,
		"minor_boss_name": "Royal Outrider",
		"minor_boss_desc": "4 Rooks & Extended Knights",
		"major_boss_name": "The Twin Blades",
		"major_boss_desc": "Armored Queen • Advanced Trophy + Board Reset!",
	},
	{
		"row": 5,
		"rank_title": "Spectral Spire",
		"ai_title": "Candidate Master",
		"par_turns": 19,
		"base_reward": 12,
		"minor_boss_name": "Sapper Chief",
		"minor_boss_desc": "Volatile & Phantom shock troops",
		"major_boss_name": "The Phantom Court",
		"major_boss_desc": "2 Queens + Phantom Rooks & Bishops",
	},
	{
		"row": 6,
		"rank_title": "Clockwork Citadel",
		"ai_title": "FIDE Master",
		"par_turns": 20,
		"base_reward": 14,
		"minor_boss_name": "Wraith Commander",
		"minor_boss_desc": "2 Queens + Swift & Phantom Knights",
		"major_boss_name": "The Relentless",
		"major_boss_desc": "Swift Queen + Armored Rooks • Master Trophy",
	},
	{
		"row": 7,
		"rank_title": "Ashen Sanctum",
		"ai_title": "Intl. Master",
		"par_turns": 22,
		"base_reward": 16,
		"minor_boss_name": "Royal Bastion",
		"minor_boss_desc": "3 Queens + Immortal Rooks",
		"major_boss_name": "The Immortal Legion",
		"major_boss_desc": "3 Queens + Respawning Rooks & Knights",
	},
	{
		"row": 8,
		"rank_title": "Grandmaster's Throne",
		"ai_title": "Grandmaster",
		"par_turns": 24,
		"base_reward": 19,
		"minor_boss_name": "Sovereign Vanguard",
		"minor_boss_desc": "3 Queens + Swift & Immortal Guard",
		"major_boss_name": "Grandmaster Overlord",
		"major_boss_desc": "Final Boss • Grand Master Trophy!",
	},
]


static func get_ability_list(mask: int) -> Array[int]:
	var out: Array[int] = []
	for bit in ALL_ABILITY_BITS:
		if (mask & bit) != 0:
			out.append(bit)
	return out


static func format_ability_names(mask: int) -> String:
	if mask == ChessEngine.AB_NONE:
		return "Standard"
	var parts: PackedStringArray = []
	for bit in get_ability_list(mask):
		parts.append(ABILITIES[bit]["name"])
	return " + ".join(parts)


static func get_piece_display_name(ptype: int, mask: int) -> String:
	var base := ChessEngine.piece_name(ptype)
	if mask == ChessEngine.AB_NONE:
		return base
	return "%s %s" % [format_ability_names(mask), base]


## Campaign game_number is 1..64 (Square 1 = a1, Square 64 = h8).
static func game_to_board_sq(game_number: int) -> int:
	return clampi(game_number - 1, 0, 63)


static func get_elo_rank_title(elo: int) -> String:
	if elo < 850:
		return "Novice"
	if elo < 1150:
		return "Club Novice"
	if elo < 1450:
		return "Club Regular"
	if elo < 1750:
		return "Class A"
	if elo < 2050:
		return "Candidate Master"
	if elo < 2350:
		return "FIDE Master"
	if elo < 2650:
		return "Intl. Master"
	if elo < 3000:
		return "Grandmaster"
	return "Super-GM"


## AI brain skill ELO scaling across all 64 campaign games (600 -> 2400).
static func get_ai_base_elo(game_number: int) -> int:
	var g := clampi(game_number, 1, 64)
	var row := int((g - 1) / 8.0) + 1
	return 590 + (g - 1) * 25 + (row - 1) * 26


## Calculates board army ELO delta vs a standard 16-piece FIDE chess board (39 non-King material pts, 0 abilities).
static func calculate_roster_elo_bonus(roster: Array[Dictionary]) -> int:
	const STD_MATERIAL := 39
	var mat_pts := 0
	var ability_elo := 0

	for slot in roster:
		var pt: int = int(slot.get("type", ChessEngine.EMPTY))
		if pt == ChessEngine.EMPTY:
			continue
		var pval := 0
		var p_mult := 1.0
		match pt:
			ChessEngine.PAWN:
				pval = 1
				p_mult = 0.85
			ChessEngine.KNIGHT, ChessEngine.BISHOP:
				pval = 3
				p_mult = 1.15
			ChessEngine.ROOK:
				pval = 5
				p_mult = 1.35
			ChessEngine.QUEEN:
				pval = 9
				p_mult = 1.65
			ChessEngine.KING:
				pval = 0
				p_mult = 1.25
		mat_pts += pval

		var mask: int = int(slot.get("abilities", ChessEngine.AB_NONE))
		if mask != ChessEngine.AB_NONE:
			var cnt := 0
			if (mask & ChessEngine.AB_DOUBLE_MOVE) != 0:
				ability_elo += int(roundf(72.0 * p_mult))
				cnt += 1
			if (mask & ChessEngine.AB_PHOENIX) != 0:
				ability_elo += int(roundf(44.0 * p_mult))
				cnt += 1
			if (mask & ChessEngine.AB_SHIELDED) != 0:
				ability_elo += int(roundf(34.0 * p_mult))
				cnt += 1
			if (mask & ChessEngine.AB_EXPLOSIVE) != 0:
				ability_elo += int(roundf(34.0 * p_mult))
				cnt += 1
			if (mask & ChessEngine.AB_EXTRA_STEP) != 0:
				ability_elo += int(roundf(30.0 * p_mult))
				cnt += 1
			if (mask & ChessEngine.AB_GHOST) != 0:
				ability_elo += int(roundf(28.0 * p_mult))
				cnt += 1
			if (mask & ChessEngine.AB_VENGEFUL) != 0:
				ability_elo += int(roundf(26.0 * p_mult))
				cnt += 1
			if (mask & ChessEngine.AB_MIDAS) != 0:
				ability_elo += 14
				cnt += 1
			if cnt >= 2:
				ability_elo += (cnt - 1) * 24

	var mat_diff := mat_pts - STD_MATERIAL
	var mat_elo := mat_diff * 11 if mat_diff < 0 else mat_diff * 18
	return mat_elo + ability_elo


static func get_enemy_elo_info(game_number: int) -> Dictionary:
	var g := clampi(game_number, 1, 64)
	var ai_elo := get_ai_base_elo(g)
	var roster := build_enemy_roster_for_game(g)
	var army_elo := calculate_roster_elo_bonus(roster)
	var upg_cnt := 0
	var major_cnt := 0
	for slot in roster:
		if int(slot.get("abilities", 0)) != 0:
			upg_cnt += 1
		var pt := int(slot.get("type", 0))
		if pt == ChessEngine.QUEEN or pt == ChessEngine.ROOK:
			major_cnt += 1
	return {
		"enemy_elo": maxi(350, ai_elo + army_elo),
		"ai_elo": ai_elo,
		"army_elo": army_elo,
		"upgraded_count": upg_cnt,
		"major_count": major_cnt,
	}


static func calculate_piece_market_value(ptype: int, ab_mask: int, rarity: int) -> int:
	if ab_mask == ChessEngine.AB_NONE and rarity <= RARITY_STANDARD:
		return 0
	var type_base := {
		ChessEngine.PAWN: 2,
		ChessEngine.KNIGHT: 4,
		ChessEngine.BISHOP: 4,
		ChessEngine.ROOK: 6,
		ChessEngine.QUEEN: 9,
		ChessEngine.KING: 7,
	}
	var rar_add := {
		RARITY_STANDARD: 0,
		RARITY_COMMON: 1,
		RARITY_UNCOMMON: 2,
		RARITY_RARE: 4,
		RARITY_LEGENDARY: 6,
	}
	var ab_power := 0
	for bit in get_ability_list(ab_mask):
		ab_power += int(ABILITIES[bit]["power"])
	return int(type_base.get(ptype, 2)) + ab_power + int(rar_add.get(rarity, 1))


static func get_game_encounter_info(game_number: int) -> Dictionary:
	var g := clampi(game_number, 1, 64)
	var sq := g - 1
	var row := int(sq / 8.0) + 1 # 1..8
	var step := (sq % 8) + 1     # 1..8 (4 = Minor Boss, 8 = Major Boss)
	var rdata: Dictionary = ROWS[row - 1]
	var elo_info := get_enemy_elo_info(g)

	var is_major_boss := (step == 8)
	var is_minor_boss := (step == 4)
	var is_boss := is_major_boss or is_minor_boss
	var sq_alg := ChessEngine.sq_to_algebraic(sq).to_upper()

	var blind_label := "Match %d/64 (%s)" % [g, sq_alg]
	var title: String = rdata["rank_title"]
	var subtitle := _get_progressive_subtitle(g, row, elo_info)
	var reward_bonus := 0
	var par_adjust := 0

	var trophy_at_stake := TrophyManager.trophy_awarded_at_boss(row) if is_major_boss else TrophyManager.TROPHY_NONE
	# Full board reset ONLY happens after beating the 4th Row (Game 32)!
	var resets_board := (g == 32)

	if is_minor_boss:
		blind_label = "Minor Boss (%s)" % sq_alg
		title = rdata["minor_boss_name"]
		subtitle = rdata["minor_boss_desc"]
		reward_bonus = 4 + int(row / 2.0)
		par_adjust = 1
	elif is_major_boss:
		blind_label = "Major Boss %d (%s)" % [row, sq_alg]
		title = rdata["major_boss_name"]
		subtitle = rdata["major_boss_desc"]
		reward_bonus = 18 if g == 32 else (8 + row)
		par_adjust = 3

	return {
		"game_number": g,
		"board_sq": sq,
		"sq_alg": sq_alg,
		"row": row,
		"step": step,
		"tier": row,
		"is_minor_boss": is_minor_boss,
		"is_major_boss": is_major_boss,
		"is_boss": is_boss,
		"blind_label": blind_label,
		"title": title,
		"subtitle": subtitle,
		"ai_level": row,
		"ai_title": rdata["ai_title"],
		"enemy_elo": elo_info["enemy_elo"],
		"ai_elo": elo_info["ai_elo"],
		"army_elo": elo_info["army_elo"],
		"upgraded_count": elo_info["upgraded_count"],
		"base_reward": int(rdata["base_reward"]) + reward_bonus,
		"par_turns": int(rdata["par_turns"]) + par_adjust,
		"trophy_rank": trophy_at_stake,
		"resets_board_on_win": resets_board,
	}


static func _get_progressive_subtitle(g: int, _row: int, elo_info: Dictionary) -> String:
	var upg: int = int(elo_info["upgraded_count"])
	if g == 1:
		return "Warm-up • No enemy Queen or Rooks"
	if g == 2:
		return "Patrol • No Queen, 1 Rook"
	if g <= 5:
		return "No enemy Queen • %d power piece%s" % [upg, "" if upg == 1 else "s"]
	if g <= 8:
		return "Full board • %d power piece%s" % [upg, "" if upg == 1 else "s"]
	return "%d power pieces • %d Rooks/Queens" % [upg, int(elo_info["major_count"])]


static func build_standard_white_roster() -> Array[Dictionary]:
	var back := [
		ChessEngine.ROOK, ChessEngine.KNIGHT, ChessEngine.BISHOP, ChessEngine.QUEEN,
		ChessEngine.KING, ChessEngine.BISHOP, ChessEngine.KNIGHT, ChessEngine.ROOK,
	]
	var roster: Array[Dictionary] = []
	for f in range(8):
		roster.append({"sq": f, "type": back[f], "abilities": ChessEngine.AB_NONE, "rarity": RARITY_STANDARD, "value": 0})
	for f in range(8):
		roster.append({"sq": 8 + f, "type": ChessEngine.PAWN, "abilities": ChessEngine.AB_NONE, "rarity": RARITY_STANDARD, "value": 0})
	return roster


static func get_standard_type_for_sq(sq: int) -> int:
	if sq >= 8 and sq < 16:
		return ChessEngine.PAWN
	var back := [
		ChessEngine.ROOK, ChessEngine.KNIGHT, ChessEngine.BISHOP, ChessEngine.QUEEN,
		ChessEngine.KING, ChessEngine.BISHOP, ChessEngine.KNIGHT, ChessEngine.ROOK,
	]
	if sq >= 0 and sq < 8:
		return back[sq]
	return ChessEngine.EMPTY


## Builds a monotonically escalating enemy army across all 64 squares:
## Higher games unlock promoted piece types (Pawns -> Knights/Bishops -> Rooks -> extra Queens)
## AND progressively stronger Common -> Uncommon -> Rare -> Legendary multi-ability pieces!
static func build_enemy_roster_for_game(game_number: int) -> Array[Dictionary]:
	var g := clampi(game_number, 1, 64)

	var back := [
		ChessEngine.ROOK, ChessEngine.KNIGHT, ChessEngine.BISHOP, ChessEngine.QUEEN,
		ChessEngine.KING, ChessEngine.BISHOP, ChessEngine.KNIGHT, ChessEngine.ROOK,
	]
	var by_sq: Dictionary = {}
	for f in range(8):
		by_sq[56 + f] = {"sq": 56 + f, "type": back[f], "abilities": ChessEngine.AB_NONE, "rarity": RARITY_STANDARD}
	for f in range(8):
		by_sq[48 + f] = {"sq": 48 + f, "type": ChessEngine.PAWN, "abilities": ChessEngine.AB_NONE, "rarity": RARITY_STANDARD}

	# --- A. Early Row 1 Handicap Ramp (Games 1..5) ---
	if g == 1:
		by_sq.erase(59)
		by_sq.erase(56)
		by_sq.erase(63)
	elif g == 2:
		by_sq.erase(59)
		by_sq.erase(56)
	elif g <= 5:
		by_sq.erase(59)
		if g >= 4:
			# Minor Boss 1 unlocks promoted cavalry pawn on d7
			_promote_sq(by_sq, 51, ChessEngine.KNIGHT)

	# --- B. Cumulative Piece-Type Promotions (More Advanced Pieces at Higher Difficulty!) ---
	# Never touches Black King on e8 (sq 60)
	if g >= 10:
		_promote_sq(by_sq, 51, ChessEngine.KNIGHT) # d7 Pawn -> Knight
	if g >= 14:
		_promote_sq(by_sq, 52, ChessEngine.BISHOP) # e7 Pawn -> Bishop
	if g >= 20:
		_promote_sq(by_sq, 50, ChessEngine.KNIGHT) # c7 Pawn -> Knight
	if g >= 24:
		_promote_sq(by_sq, 53, ChessEngine.BISHOP) # f7 Pawn -> Bishop
	if g >= 28:
		_promote_sq(by_sq, 51, ChessEngine.ROOK)   # d7 -> extra Rook!
	if g >= 32:
		_promote_sq(by_sq, 57, ChessEngine.ROOK)   # b8 Knight -> Rook (4 Rooks!)
	if g >= 36:
		_promote_sq(by_sq, 52, ChessEngine.ROOK)   # e7 -> Rook
	if g >= 40:
		_promote_sq(by_sq, 58, ChessEngine.QUEEN)  # c8 Bishop -> 2nd Queen!
	if g >= 44:
		_promote_sq(by_sq, 62, ChessEngine.ROOK)   # g8 Knight -> Rook
	if g >= 48:
		_promote_sq(by_sq, 49, ChessEngine.KNIGHT) # b7 Pawn -> Knight
		_promote_sq(by_sq, 54, ChessEngine.BISHOP) # g7 Pawn -> Bishop
	if g >= 52:
		_promote_sq(by_sq, 61, ChessEngine.QUEEN)  # f8 Bishop -> 3rd Queen!
	if g >= 56:
		_promote_sq(by_sq, 50, ChessEngine.ROOK)   # c7 -> Rook
	if g >= 60:
		_promote_sq(by_sq, 53, ChessEngine.QUEEN)  # f7 -> Queen!
	if g == 64:
		_promote_sq(by_sq, 51, ChessEngine.QUEEN)  # Final Boss Overlord: Royal Guard!

	# --- C. Cumulative Special Ability Upgrades (Count & Multi-Ability Rarity Scale Smoothly!) ---
	var upgrade_slots := PackedInt32Array([57, 62, 51, 52, 58, 61, 56, 63, 50, 53, 59, 49, 54, 48, 55])
	var std_abilities := PackedInt32Array([
		ChessEngine.AB_SHIELDED,
		ChessEngine.AB_EXTRA_STEP,
		ChessEngine.AB_VENGEFUL,
		ChessEngine.AB_GHOST,
		ChessEngine.AB_EXPLOSIVE,
		ChessEngine.AB_PHOENIX,
	])

	var num_upgraded := 0
	if g >= 3:
		num_upgraded = clampi(int((g - 1) / 4.0) + 1, 1, upgrade_slots.size())
	var dual_count := 0
	if g >= 24:
		dual_count = clampi(int((g - 20) / 4.0), 1, 10)
	var swift_count := 0
	if g >= 44:
		swift_count = 1 if g < 56 else (2 if g < 64 else 3)

	for i in range(num_upgraded):
		var tsq: int = upgrade_slots[i]
		if not by_sq.has(tsq):
			continue
		var ab_pool_len := 3 if i < 3 else (5 if i < 7 else 6)
		var ab1: int = std_abilities[(i * 2) % ab_pool_len]
		var mask := ab1
		var rar := RARITY_COMMON if g < 12 else RARITY_UNCOMMON

		if i < dual_count:
			var ab2: int = std_abilities[(i * 3 + 1) % ab_pool_len]
			if ab2 == ab1:
				ab2 = std_abilities[(i + 2) % ab_pool_len]
			mask |= ab2
			rar = RARITY_RARE

		if i < swift_count:
			# Put Swift on Major/Elite slots first!
			var swift_sq := 59 if (i == 0 and by_sq.has(59)) else tsq
			_add_buff(by_sq, swift_sq, ChessEngine.AB_DOUBLE_MOVE, RARITY_LEGENDARY)
			if swift_sq == tsq:
				rar = RARITY_LEGENDARY

		_add_buff(by_sq, tsq, mask, rar)

	# Armored King guard from Major Boss 7 (Square 56) through Final Boss (Square 64)
	if g >= 56:
		_add_buff(by_sq, 60, ChessEngine.AB_SHIELDED, RARITY_RARE)

	var roster: Array[Dictionary] = []
	for item in by_sq.values():
		roster.append(item)
	return roster


static func _promote_sq(by_sq: Dictionary, sq: int, new_type: int) -> void:
	if by_sq.has(sq) and int(by_sq[sq]["type"]) != ChessEngine.KING:
		by_sq[sq]["type"] = new_type


static func _add_buff(by_sq: Dictionary, sq: int, ab_mask: int, rarity: int) -> void:
	if by_sq.has(sq):
		by_sq[sq]["abilities"] = int(by_sq[sq]["abilities"]) | ab_mask
		by_sq[sq]["rarity"] = maxi(int(by_sq[sq]["rarity"]), rarity)
