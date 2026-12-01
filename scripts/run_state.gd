class_name RunState
extends RefCounted

## Manages persistent 64-Game Chessboard Campaign run state:
## - game_number (1..64, marching 1 square across the 8x8 Campaign Board per win!)
## - army_mode (Normal, Unrestricted, Restricted) & speed_config (Normal, Rapid, Blitz, Bullet)
## - money, 16-piece player_roster, equipped passives (max 5), shop offers, and payouts.

const TOTAL_CAMPAIGN_GAMES := 64
const MAX_PASSIVES := 5
const STARTING_PLAYER_ELO := 750
const STARTING_MONEY := 6
const BASE_REROLL_COST := 2
const ROW4_RESET_GAME := 32 # Full board reset ONLY happens after beating Row 4!

var army_mode: int = RoguelikeData.ArmyMode.NORMAL
var speed_config: int = RoguelikeData.SpeedConfig.NORMAL

var game_number: int = 1 # 1..64 (Square a1 -> h8)
var tier: int = 1        # Current Row 1..8 (derived from game_number)
var money: int = STARTING_MONEY
var total_gold_earned: int = 0
var battles_won: int = 0
var total_captures: int = 0
var run_won: bool = false

# Live Player ELO & Run Trophy Reset tracking
var player_elo: int = STARTING_PLAYER_ELO
var peak_player_elo: int = STARTING_PLAYER_ELO
var last_elo_delta: int = 0
var last_elo_notes: String = ""
var run_trophies_earned: Array[int] = []
var last_trophy_earned_in_run: int = TrophyManager.TROPHY_NONE
var last_trophy_reset_triggered: bool = false

# Casualty & Post-Battle Buyback State (cleared when next battle starts!)
var fallen_pieces: Array[Dictionary] = []
var last_casualty_notes: Array[String] = []
var last_advanced_deployed: int = 0
var last_raw_casualties: int = 0

var player_roster: Array[Dictionary] = []
var passives: Array[String] = []

var starter_pieces: Array[Dictionary] = []
var shop_pieces: Array[Dictionary] = []
var shop_passives: Array[Dictionary] = []
var reroll_cost: int = BASE_REROLL_COST
var free_reroll_available: bool = false

var _rng := RandomNumberGenerator.new()


func _init() -> void:
	_rng.randomize()
	start_new_run()


func start_new_run(mode: int = RoguelikeData.ArmyMode.NORMAL, speed: int = RoguelikeData.SpeedConfig.NORMAL) -> void:
	army_mode = mode
	speed_config = speed
	game_number = 1
	tier = 1
	money = STARTING_MONEY
	total_gold_earned = 0
	battles_won = 0
	total_captures = 0
	run_won = false
	player_elo = STARTING_PLAYER_ELO
	peak_player_elo = STARTING_PLAYER_ELO
	last_elo_delta = 0
	last_elo_notes = ""
	run_trophies_earned.clear()
	last_trophy_earned_in_run = TrophyManager.TROPHY_NONE
	last_trophy_reset_triggered = false
	fallen_pieces.clear()
	last_casualty_notes.clear()
	last_advanced_deployed = 0
	last_raw_casualties = 0
	player_roster = RoguelikeData.build_standard_white_roster()
	passives.clear()
	starter_pieces.clear()
	shop_pieces.clear()
	shop_passives.clear()
	reroll_cost = BASE_REROLL_COST
	free_reroll_available = false
	_roll_starter_pack()


func _roll_starter_pack() -> void:
	starter_pieces.clear()
	var starter_types := PackedInt32Array([
		ChessEngine.PAWN, ChessEngine.PAWN,
		ChessEngine.KNIGHT if _rng.randf() < 0.5 else ChessEngine.BISHOP,
	])
	var common_abilities: Array[int] = [
		ChessEngine.AB_EXTRA_STEP, ChessEngine.AB_VENGEFUL,
		ChessEngine.AB_SHIELDED, ChessEngine.AB_MIDAS,
		ChessEngine.AB_GHOST, ChessEngine.AB_EXPLOSIVE,
	]
	common_abilities.shuffle()
	for i in range(3):
		var ptype: int = starter_types[i]
		var ab: int = common_abilities[i % common_abilities.size()]
		var mkt_val := RoguelikeData.calculate_piece_market_value(ptype, ab, RoguelikeData.RARITY_COMMON)
		starter_pieces.append({
			"type": ptype,
			"abilities": ab,
			"rarity": RoguelikeData.RARITY_COMMON,
			"cost": 0,
			"value": mkt_val,
			"sold": false,
		})


func get_unplaced_starter_count() -> int:
	var n := 0
	for sp in starter_pieces:
		if not sp["sold"]:
			n += 1
	return n


func count_kings() -> int:
	var n := 0
	for slot in player_roster:
		if int(slot["type"]) == ChessEngine.KING:
			n += 1
	return n


## Enforces replacement rules for all 3 Army Modes (Normal, Unrestricted, Restricted) + Strictly 1 King!
func can_replace_square_with_type(roster_sq: int, new_type: int) -> bool:
	for slot in player_roster:
		if int(slot["sq"]) == roster_sq:
			var cur_type: int = int(slot["type"])

			# Global Rule across ALL modes: strictly 1 King (never 0, never 2+)
			if cur_type == ChessEngine.KING:
				return new_type == ChessEngine.KING and count_kings() == 1
			if new_type == ChessEngine.KING:
				return false

			match army_mode:
				RoguelikeData.ArmyMode.RESTRICTED:
					# Standard formation only: must match the square's standard piece type (Knight -> Knight, Rook -> Rook, etc.)
					return new_type == cur_type
				RoguelikeData.ArmyMode.UNRESTRICTED:
					# Pawns and back-row pieces can ALL be replaced with any non-King piece!
					return true
				_:
					# Normal mode: Front-row Pawns (a2..h2, sq >= 8) only accept Pawns; Back row accepts any non-King piece!
					if roster_sq >= 8:
						return new_type == ChessEngine.PAWN
					return true
	return false


func can_swap_squares(sq_a: int, sq_b: int) -> bool:
	if sq_a == sq_b:
		return false
	var slot_a: Dictionary = {}
	var slot_b: Dictionary = {}
	for slot in player_roster:
		if int(slot["sq"]) == sq_a:
			slot_a = slot
		elif int(slot["sq"]) == sq_b:
			slot_b = slot
	if slot_a.is_empty() or slot_b.is_empty():
		return false

	match army_mode:
		RoguelikeData.ArmyMode.RESTRICTED:
			# In Restricted mode, standard formation is fixed — only allow swapping identical piece types (e.g. two Knights)
			return int(slot_a["type"]) == int(slot_b["type"])
		RoguelikeData.ArmyMode.UNRESTRICTED:
			# In Unrestricted mode, you can swap pawns with back-row pieces freely!
			return true
		_:
			# Normal mode: swaps stay within the same row (Pawn row vs Back row)
			return (sq_a >= 8) == (sq_b >= 8)


func install_starter_piece(starter_idx: int, roster_sq: int) -> bool:
	if starter_idx < 0 or starter_idx >= starter_pieces.size():
		return false
	var offer: Dictionary = starter_pieces[starter_idx]
	if offer["sold"]:
		return false
	return _apply_piece_to_roster(offer, roster_sq, false)


func has_passive(id: String) -> bool:
	return passives.has(id)


func get_current_encounter() -> Dictionary:
	return RoguelikeData.get_game_encounter_info(game_number)


func setup_current_battle(engine: ChessEngine) -> Dictionary:
	# Un-bought fallen pieces from the previous battle disappear permanently once the next battle begins!
	fallen_pieces.clear()
	tier = int((clampi(game_number, 1, 64) - 1) / 8.0) + 1
	var enc := get_current_encounter()
	var enemy := RoguelikeData.build_enemy_roster_for_game(game_number)
	engine.setup_custom_battle(player_roster, enemy)
	return enc


static func is_slot_advanced(slot: Dictionary) -> bool:
	return int(slot.get("rarity", 0)) > RoguelikeData.RARITY_STANDARD or int(slot.get("abilities", 0)) != ChessEngine.AB_NONE or int(slot.get("value", 0)) > 0


func get_buyback_rate() -> float:
	var rate := 0.75
	if has_passive("war_insurance"):
		rate -= 0.35
	if has_passive("salvage_corps"):
		rate -= 0.15
	return clampf(rate, 0.0, 0.75)


func get_unreclaimed_fallen_count() -> int:
	var cnt := 0
	for fp in fallen_pieces:
		if not fp.get("reclaimed", false):
			cnt += 1
	return cnt


func recalculate_fallen_buyback_costs() -> void:
	var rate := get_buyback_rate()
	var anchor_used := false
	# Apply Soul Anchor ($0 FREE buyback) to the single highest-value unreclaimed fallen piece!
	var highest_idx := -1
	var highest_val := -1
	if has_passive("soul_anchor"):
		for i in range(fallen_pieces.size()):
			var fp: Dictionary = fallen_pieces[i]
			if fp.get("reclaimed", false):
				if fp.get("soul_anchored", false):
					anchor_used = true
				continue
			var oval := int(fp["original_cost"])
			if oval > highest_val:
				highest_val = oval
				highest_idx = i

	for i in range(fallen_pieces.size()):
		var fp: Dictionary = fallen_pieces[i]
		if fp.get("reclaimed", false):
			continue
		if has_passive("soul_anchor") and not anchor_used and i == highest_idx:
			fp["buyback_cost"] = 0
			fp["soul_anchored"] = true
		else:
			fp["soul_anchored"] = false
			fp["buyback_cost"] = maxi(1, int(roundf(float(fp["original_cost"]) * rate)))


## Resolves advanced pieces captured/lost during battle:
## - Reverts each lost slot back to its base standard chess piece in its original place
## - Applies Field Medic (auto-recovers 1 Common/Uncommon piece for FREE)
## - Populates `fallen_pieces` for 75% (or Relic-discounted) buyback in the post-game Armory!
func resolve_battle_casualties(engine: ChessEngine) -> Dictionary:
	fallen_pieces.clear()
	last_casualty_notes.clear()
	last_advanced_deployed = 0
	last_raw_casualties = 0

	var surviving := engine.get_surviving_white_origin_squares()
	var king_roster_sq := 4
	for s in player_roster:
		if int(s["type"]) == ChessEngine.KING:
			king_roster_sq = int(s["sq"])
			break

	var raw_lost: Array[Dictionary] = []
	for i in range(player_roster.size()):
		var slot: Dictionary = player_roster[i]
		if not is_slot_advanced(slot):
			continue
		last_advanced_deployed += 1
		var sq := int(slot["sq"])
		if surviving.has(sq):
			continue

		last_raw_casualties += 1
		var orig_val := int(slot.get("value", 0))
		if orig_val <= 0:
			orig_val = RoguelikeData.calculate_piece_market_value(int(slot["type"]), int(slot["abilities"]), int(slot["rarity"]))

		raw_lost.append({
			"origin_sq": sq,
			"type": int(slot["type"]),
			"abilities": int(slot["abilities"]),
			"rarity": int(slot["rarity"]),
			"original_cost": orig_val,
		})

		# Revert slot immediately to its base standard piece in its original place!
		var base_t := RoguelikeData.get_standard_type_for_sq(sq)
		if base_t == ChessEngine.KING and king_roster_sq != sq:
			base_t = RoguelikeData.get_standard_type_for_sq(king_roster_sq)
		slot["type"] = base_t
		slot["abilities"] = ChessEngine.AB_NONE
		slot["rarity"] = RoguelikeData.RARITY_STANDARD
		slot["value"] = 0

	# Relic: Field Medic — automatically recovers your highest-value lost Common/Uncommon piece for FREE!
	if has_passive("field_medic") and not raw_lost.is_empty():
		var best_medic_idx := -1
		var best_medic_val := -1
		for idx in range(raw_lost.size()):
			var entry: Dictionary = raw_lost[idx]
			if int(entry["rarity"]) <= RoguelikeData.RARITY_UNCOMMON and int(entry["original_cost"]) > best_medic_val:
				best_medic_val = int(entry["original_cost"])
				best_medic_idx = idx
		if best_medic_idx != -1:
			var saved: Dictionary = raw_lost[best_medic_idx]
			raw_lost.remove_at(best_medic_idx)
			_restore_piece_to_slot(int(saved["origin_sq"]), saved)
			var pname := RoguelikeData.get_piece_display_name(int(saved["type"]), int(saved["abilities"]))
			var sname := ChessEngine.sq_to_algebraic(int(saved["origin_sq"])).to_upper()
			last_casualty_notes.append("✚ Field Medic recovered %s [%s] for FREE!" % [pname, sname])

	# Sort remaining casualties highest value first
	raw_lost.sort_custom(func(a, b): return int(a["original_cost"]) > int(b["original_cost"]))
	for item in raw_lost:
		fallen_pieces.append({
			"origin_sq": int(item["origin_sq"]),
			"type": int(item["type"]),
			"abilities": int(item["abilities"]),
			"rarity": int(item["rarity"]),
			"original_cost": int(item["original_cost"]),
			"buyback_cost": 0,
			"soul_anchored": false,
			"reclaimed": false,
		})
	recalculate_fallen_buyback_costs()

	return {
		"advanced_deployed": last_advanced_deployed,
		"raw_casualties": last_raw_casualties,
		"buyback_count": fallen_pieces.size(),
		"notes": last_casualty_notes.duplicate(),
	}


func _restore_piece_to_slot(roster_sq: int, data: Dictionary) -> void:
	for i in range(player_roster.size()):
		if int(player_roster[i]["sq"]) == roster_sq:
			player_roster[i]["type"] = int(data["type"])
			player_roster[i]["abilities"] = int(data["abilities"])
			player_roster[i]["rarity"] = int(data["rarity"])
			player_roster[i]["value"] = int(data["original_cost"])
			return


func can_auto_reclaim_to_origin(fallen_idx: int) -> bool:
	if fallen_idx < 0 or fallen_idx >= fallen_pieces.size():
		return false
	var fp: Dictionary = fallen_pieces[fallen_idx]
	if fp.get("reclaimed", false):
		return false
	var orig_sq := int(fp["origin_sq"])
	if not can_replace_square_with_type(orig_sq, int(fp["type"])):
		return false
	for slot in player_roster:
		if int(slot["sq"]) == orig_sq:
			return not is_slot_advanced(slot)
	return false


func buyback_fallen_piece(fallen_idx: int, target_sq: int = -1) -> bool:
	if fallen_idx < 0 or fallen_idx >= fallen_pieces.size():
		return false
	var fp: Dictionary = fallen_pieces[fallen_idx]
	if fp.get("reclaimed", false):
		return false
	var cost := int(fp["buyback_cost"])
	if money < cost:
		return false

	var dest_sq := target_sq if target_sq >= 0 else int(fp["origin_sq"])
	if not can_replace_square_with_type(dest_sq, int(fp["type"])):
		return false

	var slot_idx := -1
	for i in range(player_roster.size()):
		if int(player_roster[i]["sq"]) == dest_sq:
			slot_idx = i
			break
	if slot_idx == -1:
		return false

	money -= cost
	fp["reclaimed"] = true
	player_roster[slot_idx]["type"] = int(fp["type"])
	player_roster[slot_idx]["abilities"] = int(fp["abilities"])
	player_roster[slot_idx]["rarity"] = int(fp["rarity"])
	player_roster[slot_idx]["value"] = int(fp["original_cost"])
	recalculate_fallen_buyback_costs()
	return true


func get_player_army_elo_bonus() -> int:
	return RoguelikeData.calculate_roster_elo_bonus(player_roster)


func get_player_effective_elo() -> int:
	return maxi(400, player_elo + get_player_army_elo_bonus())


func count_upgraded_roster_pieces() -> int:
	var cnt := 0
	for slot in player_roster:
		if is_slot_advanced(slot):
			cnt += 1
	return cnt


## Returns Square 32 (end of Row 4) if not yet cleared, or 0 once past Row 4!
func get_next_trophy_reset_square() -> int:
	return ROW4_RESET_GAME if game_number <= ROW4_RESET_GAME else 0


func reset_purchased_pieces_for_trophy() -> void:
	player_roster = RoguelikeData.build_standard_white_roster()
	fallen_pieces.clear()


## Updates the player's run ELO based on opponent ELO + performance quality (speed, piece survival, captures, underdog army).
func record_battle_elo_result(engine: ChessEngine, enc: Dictionary, won_battle: bool) -> Dictionary:
	var old_elo := player_elo
	var enemy_elo := int(enc.get("enemy_elo", 800))
	var expected := 1.0 / (1.0 + pow(10.0, clampf(float(enemy_elo - player_elo) / 400.0, -4.0, 4.0)))
	var notes: PackedStringArray = []
	var delta := 0

	if won_battle:
		var base_gain := maxi(8, int(roundf(38.0 * (1.0 - expected))))
		delta += base_gain
		notes.append("+%d vs %d ELO" % [base_gain, enemy_elo])

		var stats := engine.match_stats
		var turns := maxi(1, int(stats.get("white_turns", 1)))
		var par := int(enc.get("par_turns", 16))
		var turns_under := par - turns
		if turns_under > 0:
			var sp_elo := mini(18, turns_under * 2)
			delta += sp_elo
			notes.append("+%d Fast Mate" % sp_elo)
		elif turns > par + 6:
			delta -= 3

		var surviving_white := 0
		for sq in range(64):
			var p := engine.board[sq]
			if p != ChessEngine.EMPTY and (p & ChessEngine.COLOR_MASK) == ChessEngine.WHITE:
				surviving_white += 1
		if surviving_white >= 14:
			delta += 10
			notes.append("+10 Flawless Board")
		elif surviving_white >= 11:
			delta += 5
			notes.append("+5 Clean Win")

		var my_army_elo := get_player_army_elo_bonus()
		var opp_army_elo := int(enc.get("army_elo", 0))
		if my_army_elo + 100 < opp_army_elo:
			delta += 8
			notes.append("+8 Underdog Army")

		delta = maxi(6, delta)
	else:
		delta = -maxi(8, int(roundf(32.0 * expected)))
		notes.append("%d Defeat vs %d ELO" % [delta, enemy_elo])

	player_elo = maxi(400, player_elo + delta)
	if player_elo > peak_player_elo:
		peak_player_elo = player_elo
	last_elo_delta = player_elo - old_elo
	last_elo_notes = " • ".join(notes)
	return {
		"old_elo": old_elo,
		"new_elo": player_elo,
		"delta": last_elo_delta,
		"notes": last_elo_notes,
	}


## Advances 1 square across the 64-square Campaign Chessboard after winning!
## Full-board piece reset ONLY happens after beating the 4th Row (Square 32)!
func advance_after_victory() -> bool:
	battles_won += 1
	last_trophy_earned_in_run = TrophyManager.TROPHY_NONE
	last_trophy_reset_triggered = false

	var cleared_game := game_number
	if cleared_game % 8 == 0:
		var boss_num := int(cleared_game / 8.0)
		var trank := TrophyManager.trophy_awarded_at_boss(boss_num)
		if trank != TrophyManager.TROPHY_NONE:
			last_trophy_earned_in_run = trank
			if not run_trophies_earned.has(trank):
				run_trophies_earned.append(trank)

	# Full board reset ONLY after beating the 4th Row (Square 32 -> entering Row 5)!
	if cleared_game == ROW4_RESET_GAME:
		reset_purchased_pieces_for_trophy()
		last_trophy_reset_triggered = true

	if game_number >= TOTAL_CAMPAIGN_GAMES:
		run_won = true
		return true
	game_number += 1
	tier = int((game_number - 1) / 8.0) + 1
	return false


func calculate_victory_payout(engine: ChessEngine, enc: Dictionary) -> Dictionary:
	var lines: Array[Dictionary] = []
	var subtotal := 0
	var stats := engine.match_stats
	var turns: int = maxi(1, int(stats.get("white_turns", 1)))
	var par: int = int(enc["par_turns"])
	var caps: int = int(stats.get("white_captures", 0))
	var major_caps: int = int(stats.get("major_minor_captures", 0))
	var checks: int = int(stats.get("checks_by_white", 0))
	var boom_kills: int = int(stats.get("explosion_kills", 0))
	var veng_trig: int = int(stats.get("vengeful_triggers", 0))
	var phx_trig: int = int(stats.get("phoenix_triggers", 0))
	var midas_g: int = int(stats.get("midas_gold", 0))
	var over_trig: int = int(stats.get("overclock_triggers", 0))

	total_captures += caps

	var base: int = int(enc["base_reward"])
	lines.append({"label": "%s Clear" % enc["blind_label"], "amount": base, "color": Color(0.95, 0.90, 0.78)})
	subtotal += base

	# Speed Bonus: $1 per 2 turns under Par (doubled by Blitz Clock) — balanced across 64 games!
	var turns_under := maxi(0, par - turns)
	var half_steps := int(ceil(float(turns_under) * 0.5))
	var per_step := 2 if has_passive("blitz_clock") else 1
	var speed_bonus := half_steps * per_step
	if speed_bonus > 0:
		var lbl := "Speed Bonus (%d turns under Par %d)" % [turns_under, par]
		if has_passive("blitz_clock"):
			lbl += " [Blitz Clock x2]"
		lines.append({"label": lbl, "amount": speed_bonus, "color": Color(0.32, 0.88, 0.98)})
		subtotal += speed_bonus
	else:
		lines.append({"label": "Speed Bonus (%d / Par %d turns)" % [turns, par], "amount": 0, "color": Color(0.6, 0.64, 0.7)})

	var interest_cap := 12 if has_passive("compound_interest") else 5
	var interest := mini(int(money / 5.0), interest_cap)
	if interest > 0:
		lines.append({"label": "Bank Interest ($1 per $5, cap $%d)" % interest_cap, "amount": interest, "color": Color(0.98, 0.80, 0.25)})
		subtotal += interest

	# Clean Command Bonus: protects your economy when you keep all deployed advanced pieces alive!
	if last_advanced_deployed > 0 and last_raw_casualties == 0:
		var clean_bonus := 3 if int(enc.get("row", 1)) >= 5 else 2
		lines.append({"label": "Clean Command (0 Advanced Pieces Lost!)", "amount": clean_bonus, "color": Color(0.36, 0.94, 0.68)})
		subtotal += clean_bonus

	# Relic: Battlefield Salvage (+$3 insurance per non-recovered lost advanced piece)
	if has_passive("salvage_corps") and not fallen_pieces.is_empty():
		var salv_gold := fallen_pieces.size() * 3
		lines.append({"label": "Relic: Battlefield Salvage (%d fallen)" % fallen_pieces.size(), "amount": salv_gold, "color": Color(0.96, 0.62, 0.34)})
		subtotal += salv_gold

	if midas_g > 0:
		lines.append({"label": "Gilded Piece Captures", "amount": midas_g, "color": Color(1.0, 0.82, 0.22)})
		subtotal += midas_g

	if has_passive("checkmate_express") and turns <= 12:
		lines.append({"label": "Relic: Checkmate Express (<=12 turns)", "amount": 8, "color": Color(0.30, 0.90, 0.60)})
		subtotal += 8

	if has_passive("opening_gambit") and turns <= 8:
		lines.append({"label": "Relic: Opening Gambit (<=8 turns!)", "amount": 15, "color": Color(0.30, 0.95, 0.75)})
		subtotal += 15

	if has_passive("tempo_engine") and checks > 0:
		var t_gold := mini(checks, 8)
		lines.append({"label": "Relic: Tempo Engine (%d checks)" % checks, "amount": t_gold, "color": Color(0.45, 0.85, 1.0)})
		subtotal += t_gold

	if has_passive("bounty_hunter") and caps > 0:
		lines.append({"label": "Relic: Bounty Hunter (%d captures)" % caps, "amount": caps, "color": Color(0.98, 0.52, 0.36)})
		subtotal += caps

	if has_passive("war_profiteer") and major_caps > 0:
		var w_gold := major_caps * 2
		lines.append({"label": "Relic: War Profiteer (%d major/minor)" % major_caps, "amount": w_gold, "color": Color(0.98, 0.45, 0.32)})
		subtotal += w_gold

	if has_passive("scorched_earth") and caps >= 8:
		lines.append({"label": "Relic: Scorched Earth (%d captures!)" % caps, "amount": 12, "color": Color(1.0, 0.36, 0.26)})
		subtotal += 12

	if has_passive("pawn_broker"):
		lines.append({"label": "Relic: Pawn Broker Stipend", "amount": 2, "color": Color(0.85, 0.88, 0.94)})
		subtotal += 2

	if has_passive("golden_goose"):
		lines.append({"label": "Relic: Golden Goose", "amount": 4, "color": Color(0.98, 0.84, 0.30)})
		subtotal += 4

	if has_passive("demolition_expert") and boom_kills > 0:
		var d_gold := boom_kills * 3
		lines.append({"label": "Relic: Demolition Expert (%d blast kills)" % boom_kills, "amount": d_gold, "color": Color(1.0, 0.50, 0.18)})
		subtotal += d_gold

	if has_passive("martyrs_dividend") and (veng_trig + phx_trig) > 0:
		var m_gold := (veng_trig + phx_trig) * 4
		lines.append({"label": "Relic: Martyr's Dividend (%d triggers)" % (veng_trig + phx_trig), "amount": m_gold, "color": Color(0.96, 0.36, 0.45)})
		subtotal += m_gold

	if has_passive("overclocked") and over_trig > 0:
		var o_gold := over_trig * 2
		lines.append({"label": "Relic: Overclocked (%d pieces)" % over_trig, "amount": o_gold, "color": Color(0.36, 0.84, 1.0)})
		subtotal += o_gold

	if has_passive("crown_jewels"):
		var elite_count := 0
		for slot in player_roster:
			if int(slot.get("rarity", 0)) >= RoguelikeData.RARITY_RARE:
				elite_count += 1
		if elite_count > 0:
			var c_gold := elite_count * 2
			lines.append({"label": "Relic: Crown Jewels (%d Rare/Legendary)" % elite_count, "amount": c_gold, "color": Color(1.0, 0.82, 0.25)})
			subtotal += c_gold

	var total := subtotal
	if has_passive("executioners_cut") and caps > 0:
		var bonus := int(round(float(total) * float(caps) * 0.10))
		if bonus > 0:
			lines.append({"label": "Relic: Executioner's Cut (+%d%%)" % (caps * 10), "amount": bonus, "color": Color(1.0, 0.72, 0.22)})
			total += bonus

	if has_passive("high_roller") and enc["is_boss"]:
		lines.append({"label": "Relic: High Roller (2x BOSS PAYOUT!)", "amount": total, "color": Color(1.0, 0.85, 0.20)})
		total *= 2

	return {
		"lines": lines,
		"total": total,
		"turns": turns,
		"captures": caps,
	}


func apply_payout(total: int) -> void:
	money += total
	total_gold_earned += total


# --- Shop Generation & Transactions ---

func open_shop() -> void:
	tier = int((clampi(game_number, 1, 64) - 1) / 8.0) + 1
	reroll_cost = BASE_REROLL_COST
	free_reroll_available = has_passive("pawn_broker")
	recalculate_fallen_buyback_costs()
	_roll_shop_inventory()


func reroll_shop() -> bool:
	var cost := 0 if free_reroll_available else reroll_cost
	if money < cost:
		return false
	money -= cost
	if free_reroll_available:
		free_reroll_available = false
	else:
		reroll_cost += 1
	_roll_shop_inventory()
	return true


func get_current_reroll_cost() -> int:
	return 0 if free_reroll_available else reroll_cost


func _roll_shop_inventory() -> void:
	shop_pieces.clear()
	shop_passives.clear()

	for i in range(4):
		shop_pieces.append(_generate_piece_offer(i))

	var pool: Array[String] = []
	for pid in RoguelikeData.PASSIVES.keys():
		if not passives.has(pid):
			pool.append(pid)
	pool.shuffle()
	for i in range(mini(2, pool.size())):
		var pdata: Dictionary = RoguelikeData.PASSIVES[pool[i]].duplicate()
		pdata["sold"] = false
		shop_passives.append(pdata)


func _generate_piece_offer(slot_idx: int) -> Dictionary:
	var r_roll := _rng.randf()
	var leg_chance := clampf(0.02 + float(tier - 1) * 0.045, 0.02, 0.34)
	var rare_chance := clampf(0.14 + float(tier - 1) * 0.045, 0.14, 0.42)
	var uncom_chance := 0.38

	if slot_idx == 3 and r_roll > (leg_chance + rare_chance + uncom_chance):
		r_roll = leg_chance + rare_chance + 0.05

	var rarity := RoguelikeData.RARITY_COMMON
	if r_roll < leg_chance:
		rarity = RoguelikeData.RARITY_LEGENDARY
	elif r_roll < leg_chance + rare_chance:
		rarity = RoguelikeData.RARITY_RARE
	elif r_roll < leg_chance + rare_chance + uncom_chance:
		rarity = RoguelikeData.RARITY_UNCOMMON

	var piece_pool := PackedInt32Array()
	match rarity:
		RoguelikeData.RARITY_COMMON:
			piece_pool = PackedInt32Array([ChessEngine.PAWN, ChessEngine.PAWN, ChessEngine.KNIGHT, ChessEngine.BISHOP])
		RoguelikeData.RARITY_UNCOMMON:
			piece_pool = PackedInt32Array([ChessEngine.PAWN, ChessEngine.PAWN, ChessEngine.KNIGHT, ChessEngine.BISHOP, ChessEngine.ROOK])
		RoguelikeData.RARITY_RARE:
			piece_pool = PackedInt32Array([ChessEngine.PAWN, ChessEngine.KNIGHT, ChessEngine.BISHOP, ChessEngine.ROOK, ChessEngine.ROOK, ChessEngine.QUEEN])
		_:
			piece_pool = PackedInt32Array([ChessEngine.PAWN, ChessEngine.KNIGHT, ChessEngine.BISHOP, ChessEngine.ROOK, ChessEngine.QUEEN, ChessEngine.QUEEN])

	var ptype: int = piece_pool[_rng.randi_range(0, piece_pool.size() - 1)]

	var num_abilities := 1
	match rarity:
		RoguelikeData.RARITY_COMMON:
			num_abilities = 1
		RoguelikeData.RARITY_UNCOMMON:
			num_abilities = 2 if (ptype == ChessEngine.PAWN and _rng.randf() < 0.45) else 1
		RoguelikeData.RARITY_RARE:
			num_abilities = 2
		RoguelikeData.RARITY_LEGENDARY:
			num_abilities = 3 if _rng.randf() < 0.65 else 2

	var ab_candidates: Array[int] = []
	if rarity == RoguelikeData.RARITY_COMMON:
		ab_candidates.assign([
			ChessEngine.AB_EXTRA_STEP, ChessEngine.AB_VENGEFUL,
			ChessEngine.AB_SHIELDED, ChessEngine.AB_MIDAS,
			ChessEngine.AB_GHOST, ChessEngine.AB_EXPLOSIVE,
		])
	elif rarity == RoguelikeData.RARITY_UNCOMMON:
		ab_candidates.assign([
			ChessEngine.AB_EXTRA_STEP, ChessEngine.AB_VENGEFUL,
			ChessEngine.AB_SHIELDED, ChessEngine.AB_MIDAS,
			ChessEngine.AB_GHOST, ChessEngine.AB_EXPLOSIVE,
			ChessEngine.AB_PHOENIX,
		])
	elif rarity == RoguelikeData.RARITY_RARE:
		ab_candidates.assign([
			ChessEngine.AB_EXTRA_STEP, ChessEngine.AB_VENGEFUL,
			ChessEngine.AB_SHIELDED, ChessEngine.AB_MIDAS,
			ChessEngine.AB_GHOST, ChessEngine.AB_EXPLOSIVE,
			ChessEngine.AB_PHOENIX,
		])
		if _rng.randf() < 0.08:
			ab_candidates.append(ChessEngine.AB_DOUBLE_MOVE)
	else:
		ab_candidates.assign([
			ChessEngine.AB_EXTRA_STEP, ChessEngine.AB_VENGEFUL,
			ChessEngine.AB_SHIELDED, ChessEngine.AB_MIDAS,
			ChessEngine.AB_GHOST, ChessEngine.AB_EXPLOSIVE,
			ChessEngine.AB_PHOENIX,
		])
		if _rng.randf() < 0.30:
			ab_candidates.append(ChessEngine.AB_DOUBLE_MOVE)
	ab_candidates.shuffle()

	var ab_mask := ChessEngine.AB_NONE
	var ab_power_sum := 0
	for i in range(mini(num_abilities, ab_candidates.size())):
		var bit: int = ab_candidates[i]
		ab_mask |= bit
		ab_power_sum += int(RoguelikeData.ABILITIES[bit]["power"])

	var type_base := {
		ChessEngine.PAWN: 2,
		ChessEngine.KNIGHT: 4,
		ChessEngine.BISHOP: 4,
		ChessEngine.ROOK: 6,
		ChessEngine.QUEEN: 9,
		ChessEngine.KING: 7,
	}
	var rar_add := {
		RoguelikeData.RARITY_COMMON: 1,
		RoguelikeData.RARITY_UNCOMMON: 2,
		RoguelikeData.RARITY_RARE: 4,
		RoguelikeData.RARITY_LEGENDARY: 6,
	}
	var cost: int = int(type_base[ptype]) + ab_power_sum + int(rar_add[rarity])

	return {
		"type": ptype,
		"abilities": ab_mask,
		"rarity": rarity,
		"cost": cost,
		"value": cost,
		"sold": false,
	}


func buy_and_install_piece(offer_idx: int, roster_sq: int) -> bool:
	if offer_idx < 0 or offer_idx >= shop_pieces.size():
		return false
	var offer: Dictionary = shop_pieces[offer_idx]
	if offer["sold"] or money < int(offer["cost"]):
		return false
	return _apply_piece_to_roster(offer, roster_sq, true)


func _apply_piece_to_roster(offer: Dictionary, roster_sq: int, charge_money: bool) -> bool:
	var new_type: int = int(offer["type"])
	if not can_replace_square_with_type(roster_sq, new_type):
		return false

	var slot_idx := -1
	for i in range(player_roster.size()):
		if int(player_roster[i]["sq"]) == roster_sq:
			slot_idx = i
			break
	if slot_idx == -1:
		return false

	if charge_money:
		money -= int(offer["cost"])
	offer["sold"] = true

	var mkt_val := int(offer.get("value", offer.get("cost", 0)))
	if mkt_val <= 0:
		mkt_val = RoguelikeData.calculate_piece_market_value(new_type, int(offer["abilities"]), int(offer["rarity"]))

	player_roster[slot_idx]["type"] = new_type
	player_roster[slot_idx]["abilities"] = int(offer["abilities"])
	player_roster[slot_idx]["rarity"] = int(offer["rarity"])
	player_roster[slot_idx]["value"] = mkt_val
	return true


func swap_roster_squares(sq_a: int, sq_b: int) -> bool:
	if not can_swap_squares(sq_a, sq_b):
		return false
	var idx_a := -1
	var idx_b := -1
	for i in range(player_roster.size()):
		if int(player_roster[i]["sq"]) == sq_a:
			idx_a = i
		elif int(player_roster[i]["sq"]) == sq_b:
			idx_b = i
	if idx_a == -1 or idx_b == -1:
		return false
	player_roster[idx_a]["sq"] = sq_b
	player_roster[idx_b]["sq"] = sq_a
	return true


func buy_passive(offer_idx: int) -> bool:
	if offer_idx < 0 or offer_idx >= shop_passives.size():
		return false
	if passives.size() >= MAX_PASSIVES:
		return false
	var offer: Dictionary = shop_passives[offer_idx]
	if offer["sold"] or money < int(offer["cost"]):
		return false
	money -= int(offer["cost"])
	offer["sold"] = true
	passives.append(offer["id"])
	recalculate_fallen_buyback_costs()
	return true


func sell_passive(passive_id: String) -> int:
	var idx := passives.find(passive_id)
	if idx == -1:
		return 0
	var pdata: Dictionary = RoguelikeData.PASSIVES[passive_id]
	var refund := maxi(1, int(floor(float(pdata["cost"]) * 0.5)))
	passives.remove_at(idx)
	money += refund
	recalculate_fallen_buyback_costs()
	return refund
