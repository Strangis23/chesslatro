extends SceneTree

## Comprehensive headless verification suite for Chesslatro's 64-Game Campaign,
## 8 Minor Bosses, 8 Major Bosses, 8 AI Levels, 3 Army Modes, 4 Speed Clocks,
## Trophy Milestones & Cabinet Persistence, Shop Rarities, Passives, and Mobile/Desktop UI.

var failures := 0
var passed := 0


func _assert_eq(actual, expected, msg: String) -> void:
	if actual == expected:
		passed += 1
	else:
		failures += 1
		printerr("FAIL: %s | expected=%s, actual=%s" % [msg, str(expected), str(actual)])


func _assert_true(cond: bool, msg: String) -> void:
	if cond:
		passed += 1
	else:
		failures += 1
		printerr("FAIL: %s" % msg)


func _find_move_uci(engine: ChessEngine, uci: String) -> int:
	for m in engine.generate_legal_moves(false, true):
		if ChessEngine.move_to_uci(m) == uci:
			return m
	return 0


func _initialize() -> void:
	call_deferred("_run_all")


func _run_all() -> void:
	print("=== Running Chesslatro 64-Game Campaign & UI Test Suite ===")

	_test_swift_double_move()
	_test_extended_reach()
	_test_volatile_explosions()
	_test_vengeful_retaliation()
	_test_armored_shield()
	_test_gilded_midas()
	_test_phantom_ghost()
	_test_immortal_phoenix()
	_test_64_game_campaign_and_bosses()
	_test_three_army_modes_and_shop()
	_test_speeds_and_clock_timeout()
	_test_trophy_milestones_and_persistence()
	_test_passive_payouts()
	_test_elo_and_trophy_resets()
	_test_ai_levels_and_final_boss()
	await _test_full_main_scene_flow()

	print("=== Chesslatro Summary: %d passed, %d failed ===" % [passed, failures])
	quit(0 if failures == 0 else 1)


func _test_swift_double_move() -> void:
	var e := ChessEngine.new()
	e.load_fen("7k/8/8/8/8/8/8/R3K3 w - - 0 1")
	e.set_square_abilities(0, ChessEngine.AB_DOUBLE_MOVE, RoguelikeData.RARITY_RARE)

	var m1 := _find_move_uci(e, "a1a8")
	_assert_true(m1 != 0, "Swift rook first move legal")
	e.play_move(m1)
	_assert_eq(e.side_to_move, ChessEngine.WHITE, "Swift keeps White turn after move 1")
	_assert_eq(e.extra_move_sq, 56, "extra_move_sq set to a8")

	var m2 := _find_move_uci(e, "a8h8")
	_assert_true(m2 != 0, "Swift rook can capture King on 2nd move")
	e.play_move(m2)
	_assert_eq(e.status, ChessEngine.GameStatus.CHECKMATE, "Swift King capture wins match")
	_assert_eq(e.winner, ChessEngine.WHITE, "White wins")

	e.load_fen("7k/8/8/8/8/8/8/R3K3 w - - 0 1")
	e.set_square_abilities(0, ChessEngine.AB_DOUBLE_MOVE, RoguelikeData.RARITY_RARE)
	e.play_move(_find_move_uci(e, "a1a4"))
	e.skip_extra_move()
	_assert_eq(e.extra_move_sq, -1, "Skip clears bonus move")
	_assert_eq(e.side_to_move, ChessEngine.BLACK, "Skip passes turn to Black")


func _test_extended_reach() -> void:
	var e := ChessEngine.new()
	e.load_fen("4k3/8/8/8/8/8/4P3/4K3 w - - 0 1")
	e.set_square_abilities(ChessEngine.algebraic_to_sq("e2"), ChessEngine.AB_EXTRA_STEP, RoguelikeData.RARITY_COMMON)
	_assert_true(_find_move_uci(e, "e2e5") != 0, "Extended pawn pushes 3 squares from start")
	e.play_move(_find_move_uci(e, "e2e4"))
	e.play_move(_find_move_uci(e, "e8d8"))
	_assert_true(_find_move_uci(e, "e4e6") != 0, "Extended pawn pushes 2 squares from mid-board")

	e.load_fen("7k/8/8/8/3N4/8/8/4K3 w - - 0 1")
	e.set_square_abilities(ChessEngine.algebraic_to_sq("d4"), ChessEngine.AB_EXTRA_STEP, RoguelikeData.RARITY_COMMON)
	_assert_true(_find_move_uci(e, "d4g5") != 0, "Extended knight makes 3x1 leap")

	e.load_fen("7k/8/8/8/3B4/8/8/4K3 w - - 0 1")
	e.set_square_abilities(ChessEngine.algebraic_to_sq("d4"), ChessEngine.AB_EXTRA_STEP, RoguelikeData.RARITY_COMMON)
	_assert_true(_find_move_uci(e, "d4d5") != 0, "Extended bishop steps orthogonally")

	e.load_fen("7k/8/8/8/3Q4/8/8/4K3 w - - 0 1")
	e.set_square_abilities(ChessEngine.algebraic_to_sq("d4"), ChessEngine.AB_EXTRA_STEP, RoguelikeData.RARITY_RARE)
	_assert_true(_find_move_uci(e, "d4f5") != 0, "Extended queen performs knight hop")


func _test_volatile_explosions() -> void:
	var e := ChessEngine.new()
	e.load_fen("8/8/2kp4/2ppp3/8/8/8/3RK3 w - - 0 1")
	e.set_square_abilities(ChessEngine.algebraic_to_sq("d1"), ChessEngine.AB_EXPLOSIVE, RoguelikeData.RARITY_RARE)
	e.play_move(_find_move_uci(e, "d1d5"))
	_assert_eq(e.board[ChessEngine.algebraic_to_sq("c5")], ChessEngine.EMPTY, "c5 destroyed by 3x3 blast")
	_assert_eq(e.board[ChessEngine.algebraic_to_sq("e5")], ChessEngine.EMPTY, "e5 destroyed by 3x3 blast")
	_assert_eq(e.board[ChessEngine.algebraic_to_sq("d6")], ChessEngine.EMPTY, "d6 destroyed by 3x3 blast")
	_assert_eq(e.board[ChessEngine.algebraic_to_sq("c6")], ChessEngine.BLACK | ChessEngine.KING, "Black King spared by blast")
	_assert_eq(e.match_stats["explosion_kills"], 3, "3 explosion kills tracked")

	e.load_fen("7k/8/8/3pp3/3PN3/8/8/4K3 w - - 0 1")
	var d4 := ChessEngine.algebraic_to_sq("d4")
	e.set_square_abilities(d4, ChessEngine.AB_EXPLOSIVE, RoguelikeData.RARITY_UNCOMMON)
	_assert_true(e.can_detonate_at(d4), "Can manually detonate Volatile pawn")
	e.play_detonate(d4)
	_assert_eq(e.board[d4], ChessEngine.EMPTY, "Self destroyed on manual detonate")
	_assert_eq(e.board[ChessEngine.algebraic_to_sq("d5")], ChessEngine.EMPTY, "d5 enemy destroyed")


func _test_vengeful_retaliation() -> void:
	var e := ChessEngine.new()
	e.load_fen("8/3q4/8/4k3/3P4/8/8/4K3 b - - 0 1")
	e.set_square_abilities(ChessEngine.algebraic_to_sq("d4"), ChessEngine.AB_VENGEFUL, RoguelikeData.RARITY_COMMON)
	_assert_eq(_find_move_uci(e, "e5d4"), 0, "Enemy King forbidden from capturing Vengeful piece")
	e.play_move(_find_move_uci(e, "d7d4"))
	_assert_eq(e.board[ChessEngine.algebraic_to_sq("d4")], ChessEngine.EMPTY, "Capturing Queen destroyed by Vengeful")
	_assert_eq(e.match_stats["vengeful_triggers"], 1, "Vengeful trigger tracked")


func _test_armored_shield() -> void:
	var e := ChessEngine.new()
	e.load_fen("4k3/3r4/8/8/3N4/8/8/4K3 b - - 0 1")
	var d4 := ChessEngine.algebraic_to_sq("d4")
	e.set_square_abilities(d4, ChessEngine.AB_SHIELDED, RoguelikeData.RARITY_UNCOMMON)
	e.play_move(_find_move_uci(e, "d7d4"))
	_assert_eq(e.board[d4], ChessEngine.WHITE | ChessEngine.KNIGHT, "Armored knight survives 1st hit")
	_assert_eq(e.board[ChessEngine.algebraic_to_sq("d7")], ChessEngine.BLACK | ChessEngine.ROOK, "Attacker bounced back")
	e.play_move(_find_move_uci(e, "e1f1"))
	e.play_move(_find_move_uci(e, "d7d4"))
	_assert_eq(e.board[d4], ChessEngine.BLACK | ChessEngine.ROOK, "2nd capture kills unshielded knight")


func _test_gilded_midas() -> void:
	var e := ChessEngine.new()
	e.load_fen("4k3/3p4/8/8/3R4/8/8/4K3 w - - 0 1")
	e.set_square_abilities(ChessEngine.algebraic_to_sq("d4"), ChessEngine.AB_MIDAS, RoguelikeData.RARITY_COMMON)
	e.play_move(_find_move_uci(e, "d4d7"))
	_assert_eq(e.match_stats["midas_gold"], 4, "Gilded capture earned +$4")


func _test_phantom_ghost() -> void:
	var e := ChessEngine.new()
	e.load_fen("4k3/8/8/8/8/8/3P4/3RK3 w - - 0 1")
	e.set_square_abilities(ChessEngine.algebraic_to_sq("d1"), ChessEngine.AB_GHOST, RoguelikeData.RARITY_UNCOMMON)
	_assert_true(_find_move_uci(e, "d1d6") != 0, "Phantom rook slides through friendly pawn on d2")


func _test_immortal_phoenix() -> void:
	var e := ChessEngine.new()
	e.load_fen("4k3/3r4/8/8/3Q4/8/8/4K3 b - - 0 1")
	e.set_square_abilities(ChessEngine.algebraic_to_sq("d4"), ChessEngine.AB_PHOENIX, RoguelikeData.RARITY_RARE)
	e.play_move(_find_move_uci(e, "d7d4"))
	_assert_eq(e.board[3], ChessEngine.WHITE | ChessEngine.QUEEN, "Immortal Queen respawned on d1")
	_assert_eq(e.match_stats["phoenix_triggers"], 1, "Phoenix trigger tracked")


func _test_64_game_campaign_and_bosses() -> void:
	var rs := RunState.new()
	var e := ChessEngine.new()
	var minor_boss_cnt := 0
	var major_boss_cnt := 0

	for g in range(1, 65):
		_assert_eq(rs.game_number, g, "Game number is %d" % g)
		var enc := rs.setup_current_battle(e)
		_assert_eq(enc["board_sq"], g - 1, "Game %d maps to square %d" % [g, g - 1])
		_assert_eq(enc["ai_level"], int((g - 1) / 8.0) + 1, "AI level scales per row on game %d" % g)
		_assert_true(e.white_king_sq >= 0 and e.black_king_sq >= 0, "Both kings present on game %d" % g)

		if g % 8 == 0:
			_assert_true(enc["is_major_boss"] and not enc["is_minor_boss"], "Game %d is Major Boss" % g)
			major_boss_cnt += 1
		elif g % 4 == 0:
			_assert_true(enc["is_minor_boss"] and not enc["is_major_boss"], "Game %d is Minor Boss" % g)
			minor_boss_cnt += 1
		else:
			_assert_true(not enc["is_boss"], "Game %d is regular encounter" % g)

		var won := rs.advance_after_victory()
		if g == 64:
			_assert_true(won and rs.run_won, "Winning game 64 completes campaign")
		else:
			_assert_true(not won, "Campaign continues after game %d" % g)

	_assert_eq(minor_boss_cnt, 8, "8 Minor Bosses across 64 games")
	_assert_eq(major_boss_cnt, 8, "8 Major Bosses across 64 games")


func _test_three_army_modes_and_shop() -> void:
	# --- A. NORMAL MODE ---
	var rs_norm := RunState.new()
	rs_norm.start_new_run(RoguelikeData.ArmyMode.NORMAL, RoguelikeData.SpeedConfig.NORMAL)
	_assert_eq(rs_norm.starter_pieces.size(), 3, "3 free starter pieces")
	for sp in rs_norm.starter_pieces:
		_assert_eq(sp["rarity"], RoguelikeData.RARITY_COMMON, "Starter is Common")
		_assert_eq(int(sp["abilities"]) & ChessEngine.AB_DOUBLE_MOVE, 0, "No Swift in starter")

	_assert_true(not rs_norm.can_replace_square_with_type(8, ChessEngine.QUEEN), "Normal: Pawn slot rejects Queen")
	_assert_true(rs_norm.can_replace_square_with_type(8, ChessEngine.PAWN), "Normal: Pawn slot accepts Pawn")
	_assert_true(rs_norm.can_replace_square_with_type(0, ChessEngine.QUEEN), "Normal: Back row accepts Queen")
	_assert_true(not rs_norm.swap_roster_squares(8, 0), "Normal: Cross-row swap rejected")
	_assert_true(rs_norm.swap_roster_squares(0, 1), "Normal: Same-row swap allowed")

	# --- B. UNRESTRICTED MODE ---
	var rs_unr := RunState.new()
	rs_unr.start_new_run(RoguelikeData.ArmyMode.UNRESTRICTED, RoguelikeData.SpeedConfig.BLITZ)
	_assert_true(rs_unr.can_replace_square_with_type(8, ChessEngine.QUEEN), "Unrestricted: Front-row Pawn slot accepts Queen!")
	_assert_true(rs_unr.swap_roster_squares(8, 0), "Unrestricted: Can swap Pawn with Back-Row Rook!")
	_assert_true(not rs_unr.can_replace_square_with_type(4, ChessEngine.QUEEN), "Unrestricted: Still protects your 1 King")

	# --- C. RESTRICTED MODE ---
	var rs_res := RunState.new()
	rs_res.start_new_run(RoguelikeData.ArmyMode.RESTRICTED, RoguelikeData.SpeedConfig.RAPID)
	_assert_true(rs_res.can_replace_square_with_type(1, ChessEngine.KNIGHT), "Restricted: Knight slot b1 accepts Knight")
	_assert_true(not rs_res.can_replace_square_with_type(1, ChessEngine.QUEEN), "Restricted: Knight slot b1 rejects Queen")
	_assert_true(not rs_res.can_replace_square_with_type(0, ChessEngine.BISHOP), "Restricted: Rook slot a1 rejects Bishop")
	_assert_true(rs_res.can_replace_square_with_type(0, ChessEngine.ROOK), "Restricted: Rook slot a1 accepts Rook")
	_assert_true(not rs_res.swap_roster_squares(0, 1), "Restricted: Cannot swap Rook with Knight")
	_assert_true(rs_res.swap_roster_squares(1, 6), "Restricted: Can swap Knight b1 with Knight g1")

	# --- D. Swift rarity & cost across shop rolls ---
	rs_norm.money = 5000
	var low_swift := 0
	for r in range(1, 9):
		rs_norm.game_number = (r - 1) * 8 + 1
		rs_norm.open_shop()
		for _i in range(8):
			for offer in rs_norm.shop_pieces:
				if (int(offer["abilities"]) & ChessEngine.AB_DOUBLE_MOVE) != 0:
					if int(offer["rarity"]) <= RoguelikeData.RARITY_UNCOMMON:
						low_swift += 1
					_assert_true(int(offer["cost"]) >= 20, "Swift piece costs $20+")
			rs_norm.reroll_shop()
	_assert_eq(low_swift, 0, "Swift never appears on Common/Uncommon")


func _test_speeds_and_clock_timeout() -> void:
	_assert_eq(RoguelikeData.SPEED_INFO[RoguelikeData.SpeedConfig.NORMAL]["base_sec"], 0.0, "Normal is untimed")
	_assert_eq(RoguelikeData.SPEED_INFO[RoguelikeData.SpeedConfig.RAPID]["base_sec"], 600.0, "Rapid is 10:00")
	_assert_eq(RoguelikeData.SPEED_INFO[RoguelikeData.SpeedConfig.BLITZ]["base_sec"], 180.0, "Blitz is 3:00")
	_assert_eq(RoguelikeData.SPEED_INFO[RoguelikeData.SpeedConfig.BULLET]["base_sec"], 60.0, "Bullet is 1:00")

	var e := ChessEngine.new()
	e.flag_timeout(ChessEngine.WHITE)
	_assert_eq(e.status, ChessEngine.GameStatus.TIMEOUT_WHITE, "White clock flag sets TIMEOUT_WHITE")
	_assert_eq(e.winner, ChessEngine.BLACK, "Black wins on White timeout")


func _test_trophy_milestones_and_persistence() -> void:
	var tmp_path := "user://test_trophy_cabinet_tmp.json"
	if FileAccess.file_exists(tmp_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_path))

	var tm := TrophyManager.new(tmp_path)
	var m := RoguelikeData.ArmyMode.RESTRICTED
	var s := RoguelikeData.SpeedConfig.BULLET

	# Non-boss game 4 -> no trophy
	_assert_eq(tm.record_victory(m, s, 4), TrophyManager.TROPHY_NONE, "Minor boss 4 awards no ranked trophy")
	# Major Boss 1 (Game 8) -> Beginner Trophy!
	_assert_eq(tm.record_victory(m, s, 8), TrophyManager.TROPHY_BEGINNER, "Boss 1 (Sq 8) awards Beginner Trophy")
	# Re-winning Boss 1 does not duplicate unlock
	_assert_eq(tm.record_victory(m, s, 8), TrophyManager.TROPHY_NONE, "Duplicate Boss 1 does not re-trigger")
	# Major Boss 2 (Game 16) -> Intermediate Trophy!
	_assert_eq(tm.record_victory(m, s, 16), TrophyManager.TROPHY_INTERMEDIATE, "Boss 2 (Sq 16) awards Intermediate Trophy")
	# Major Boss 3 (Game 24) -> No new ranked tier yet (Advanced is Boss 4!)
	_assert_eq(tm.record_victory(m, s, 24), TrophyManager.TROPHY_NONE, "Boss 3 (Sq 24) has no new ranked tier")
	# Major Boss 4 (Game 32) -> Advanced Trophy!
	_assert_eq(tm.record_victory(m, s, 32), TrophyManager.TROPHY_ADVANCED, "Boss 4 (Sq 32) awards Advanced Trophy")
	# Major Boss 6 (Game 48) -> Master Trophy!
	_assert_eq(tm.record_victory(m, s, 48), TrophyManager.TROPHY_MASTER, "Boss 6 (Sq 48) awards Master Trophy")
	# Major Boss 8 (Game 64) -> Grand Master Trophy!
	_assert_eq(tm.record_victory(m, s, 64), TrophyManager.TROPHY_GRANDMASTER, "Boss 8 (Sq 64) awards Grand Master Trophy")

	# Reload from disk and verify persistence!
	var tm_reloaded := TrophyManager.new(tmp_path)
	var rec := tm_reloaded.get_slot_record(m, s)
	_assert_eq(int(rec["best_game"]), 64, "Persisted best_game == 64")
	_assert_eq(int(rec["bosses_beaten"]), 8, "Persisted bosses_beaten == 8")
	_assert_eq(int(rec["highest_trophy"]), TrophyManager.TROPHY_GRANDMASTER, "Persisted Grand Master rank")
	_assert_eq(tm_reloaded.get_grandmaster_count(), 1, "1/12 Grand Master title counted")
	_assert_eq(tm_reloaded.get_total_trophies_unlocked(), 5, "5/60 ranked trophies counted")

	DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_path))


func _test_passive_payouts() -> void:
	var rs := RunState.new()
	rs.money = 15 # $3 interest
	rs.passives = ["blitz_clock", "checkmate_express", "opening_gambit"]
	var e := ChessEngine.new()
	e.match_stats["white_turns"] = 6
	e.match_stats["white_captures"] = 2
	var enc := RoguelikeData.get_game_encounter_info(1) # base 5, par 15 => 9 under => ceil(4.5)=5 * 2 = 10
	var pay := rs.calculate_victory_payout(e, enc)
	# base(5) + speed(10) + interest(3) + express(8) + gambit(15) = 41
	_assert_eq(pay["total"], 41, "Speedrun passive build total payout")

	var rs2 := RunState.new()
	rs2.money = 0
	rs2.passives = ["bounty_hunter", "war_profiteer", "scorched_earth", "high_roller"]
	var e2 := ChessEngine.new()
	e2.match_stats["white_turns"] = 30
	e2.match_stats["white_captures"] = 9
	e2.match_stats["major_minor_captures"] = 4
	var boss_enc := RoguelikeData.get_game_encounter_info(24) # Row 3 Major Boss: base 8 + (8+3)=19, is_boss=true
	var pay2 := rs2.calculate_victory_payout(e2, boss_enc)
	# (base 19 + bounty 9 + profiteer 8 + scorched 12) * 2 (high_roller) = 48 * 2 = 96
	_assert_eq(pay2["total"], 96, "Capture + Boss 2x passive build total payout")


func _test_elo_and_trophy_resets() -> void:
	# 1. Verify Enemy ELO strictly increases across ALL 64 campaign squares (AI + Board Pieces)!
	var prev_elo := 0
	for g in range(1, 65):
		var info := RoguelikeData.get_enemy_elo_info(g)
		var elo := int(info["enemy_elo"])
		if g == 1:
			_assert_true(elo >= 350 and elo <= 550, "Game 1 starts at beginner Enemy ELO (%d)" % elo)
		else:
			if elo <= prev_elo:
				print("   ELO NON-INCREASING at g=%d: %d <= %d" % [g, elo, prev_elo])
			_assert_true(elo > prev_elo, "Enemy ELO strictly increases at Game %d (%d > %d)" % [g, elo, prev_elo])
		prev_elo = elo
	_assert_true(prev_elo >= 3200, "Final Boss Game 64 reaches Super-GM Enemy ELO (%d)" % prev_elo)

	# 2. Verify ONLY beating the 4th Row (Square 32) resets all purchased pieces (Squares 8, 16, 48 keep surviving pieces)!
	var rs := RunState.new()
	rs.start_new_run(RoguelikeData.ArmyMode.NORMAL, RoguelikeData.SpeedConfig.NORMAL)
	rs.money = 42
	rs.passives.append("golden_goose")
	rs.player_roster[0]["type"] = ChessEngine.QUEEN
	rs.player_roster[0]["abilities"] = ChessEngine.AB_SHIELDED | ChessEngine.AB_EXTRA_STEP
	rs.player_roster[0]["rarity"] = RoguelikeData.RARITY_LEGENDARY
	rs.player_roster[0]["value"] = 24
	_assert_eq(rs.count_upgraded_roster_pieces(), 1, "1 purchased piece installed")

	for keep_sq in [7, 8, 16, 24, 48]:
		rs.game_number = keep_sq
		rs.advance_after_victory()
		_assert_eq(rs.count_upgraded_roster_pieces(), 1, "Square #%d preserves surviving purchased pieces" % keep_sq)
		_assert_true(not rs.last_trophy_reset_triggered, "No full-board reset on Square #%d" % keep_sq)

	# Beating the 4th Row (Square 32 -> Row 5) resets all purchased pieces while keeping Gold & Relics!
	rs.game_number = 32
	rs.advance_after_victory()
	_assert_true(rs.last_trophy_reset_triggered, "Beating Row 4 (#32) triggers full-board piece reset")
	_assert_eq(rs.count_upgraded_roster_pieces(), 0, "Purchased pieces wiped back to standard roster after Row 4")
	_assert_eq(rs.money, 42, "Saved Gold preserved across Row 4 reset")
	_assert_true(rs.has_passive("golden_goose"), "Equipped Relics preserved across Row 4 reset")

	# 3. Verify High-Stakes Piece Loss on Capture, Base Piece Revert, 75% Buyback, Disappear, & Recovery Relics!
	var rs_cas := RunState.new()
	rs_cas.start_new_run(RoguelikeData.ArmyMode.NORMAL, RoguelikeData.SpeedConfig.NORMAL)
	rs_cas.money = 50
	# Install $20 Rare Queen on a1 (sq 0) and $8 Common Pawn on e2 (sq 12)
	rs_cas.player_roster[0] = {"sq": 0, "type": ChessEngine.QUEEN, "abilities": ChessEngine.AB_EXTRA_STEP, "rarity": RoguelikeData.RARITY_RARE, "value": 20}
	rs_cas.player_roster[12] = {"sq": 12, "type": ChessEngine.PAWN, "abilities": ChessEngine.AB_VENGEFUL, "rarity": RoguelikeData.RARITY_COMMON, "value": 8}

	var e_cas := ChessEngine.new()
	rs_cas.setup_current_battle(e_cas)
	# Move e2 Pawn -> e4 (survives!), and simulate enemy capturing a1 Queen (board[0] cleared)!
	e_cas.play_move(_find_move_uci(e_cas, "e2e4"))
	e_cas._clear_square_meta(0)

	var cas_info := rs_cas.resolve_battle_casualties(e_cas)
	_assert_eq(int(cas_info["raw_casualties"]), 1, "1 advanced piece recorded as casualty")
	_assert_eq(rs_cas.fallen_pieces.size(), 1, "Fallen $20 Queen offered in post-game Buyback")
	_assert_eq(int(rs_cas.fallen_pieces[0]["buyback_cost"]), 15, "Default buyback cost is 75% of original $20 = $15")
	_assert_eq(int(rs_cas.player_roster[0]["type"]), ChessEngine.ROOK, "Lost a1 Queen slot reverts to base standard Rook")
	_assert_eq(int(rs_cas.player_roster[0]["abilities"]), ChessEngine.AB_NONE, "Base standard Rook has no abilities")
	_assert_eq(int(rs_cas.player_roster[12]["abilities"]), ChessEngine.AB_VENGEFUL, "Surviving moved e2->e4 Vengeful Pawn is kept!")

	# Test Relic discounts: Royal War Insurance (75% -> 40% = $8) + Battlefield Salvage (40% -> 25% = $5) + Soul Anchor ($0 FREE)!
	rs_cas.passives.append("war_insurance")
	rs_cas.recalculate_fallen_buyback_costs()
	_assert_eq(int(rs_cas.fallen_pieces[0]["buyback_cost"]), 8, "Royal War Insurance cuts $20 buyback to 40% ($8)")

	rs_cas.passives.append("salvage_corps")
	rs_cas.recalculate_fallen_buyback_costs()
	_assert_eq(int(rs_cas.fallen_pieces[0]["buyback_cost"]), 5, "Insurance + Salvage cuts $20 buyback to 25% ($5)")

	rs_cas.passives.append("soul_anchor")
	rs_cas.recalculate_fallen_buyback_costs()
	_assert_eq(int(rs_cas.fallen_pieces[0]["buyback_cost"]), 0, "Soul Anchor makes most expensive fallen piece $0 FREE!")

	# Reclaim the piece!
	rs_cas.passives.clear()
	rs_cas.recalculate_fallen_buyback_costs() # Back to $15 (75%)
	_assert_true(rs_cas.buyback_fallen_piece(0), "Buyback succeeds for $15")
	_assert_eq(rs_cas.money, 35, "$15 deducted from $50 bank")
	_assert_eq(int(rs_cas.player_roster[0]["type"]), ChessEngine.QUEEN, "Reclaimed Queen restored to a1")

	# Test permanent disappearance if NOT bought back before next battle, plus Field Medic auto-recovery!
	rs_cas.passives = ["field_medic"]
	rs_cas.setup_current_battle(e_cas)
	e_cas._clear_square_meta(0)  # Kill Rare Queen ($20)
	e_cas._clear_square_meta(12) # Kill Common Pawn ($8)
	rs_cas.resolve_battle_casualties(e_cas)
	_assert_eq(int(rs_cas.player_roster[12]["abilities"]), ChessEngine.AB_VENGEFUL, "Field Medic auto-recovered Common Pawn for FREE!")
	_assert_eq(rs_cas.fallen_pieces.size(), 1, "Only Rare Queen remains in Buyback Ward")
	# Choose NOT to buy back Rare Queen -> start next battle -> disappears forever!
	rs_cas.setup_current_battle(e_cas)
	_assert_eq(rs_cas.fallen_pieces.size(), 0, "Unbought fallen piece disappears when next battle begins")
	_assert_eq(int(rs_cas.player_roster[0]["type"]), ChessEngine.ROOK, "Base Rook remains in a1 after Queen disappears")

	# 3. Verify Player Run ELO scales with performance quality (fast clean win > slow messy win, loss drops ELO)!
	var rs_fast := RunState.new()
	var rs_slow := RunState.new()
	var enc10 := RoguelikeData.get_game_encounter_info(10)

	var e_fast := ChessEngine.new()
	e_fast.reset()
	e_fast.match_stats["white_turns"] = 6
	var r_fast := rs_fast.record_battle_elo_result(e_fast, enc10, true)

	var e_slow := ChessEngine.new()
	e_slow.load_fen("4k3/8/8/8/8/8/4P3/4K3 w - - 0 1") # Heavy White casualties (only King + 1 Pawn left)
	e_slow.match_stats["white_turns"] = 28
	var r_slow := rs_slow.record_battle_elo_result(e_slow, enc10, true)

	_assert_true(int(r_fast["delta"]) > int(r_slow["delta"]) + 15, "Fast flawless win gains much more ELO than slow costly win")
	var pre_loss := rs_fast.player_elo
	rs_fast.record_battle_elo_result(e_slow, enc10, false)
	_assert_true(rs_fast.player_elo < pre_loss and rs_fast.peak_player_elo == pre_loss, "Defeat lowers current ELO while preserving peak ELO")


func _test_ai_levels_and_final_boss() -> void:
	var rs := RunState.new()
	rs.game_number = 64 # Final Boss: Grandmaster Overlord (AI Lv.8)
	var e := ChessEngine.new()
	rs.setup_current_battle(e)
	e.play_move(_find_move_uci(e, "e2e4"))
	var ai := ChessAI.new()
	var reply_lv1 := ai.choose_best_move_for_level(e, 1, true)
	var reply_lv8 := ai.choose_best_move_for_level(e, 8, false)
	_assert_true(reply_lv1 != 0 and e.generate_legal_moves(false, true).has(reply_lv1), "AI Lv.1 fast clock returns legal move")
	_assert_true(reply_lv8 != 0 and e.generate_legal_moves(false, true).has(reply_lv8), "AI Lv.8 Final Boss returns legal move")


func _test_full_main_scene_flow() -> void:
	var packed := load("res://scenes/Main.tscn") as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	# Isolate TrophyManager save path during UI test so user save isn't touched
	main.trophy_mgr = TrophyManager.new("")
	await process_frame

	_assert_true(main._title_layer.visible and main._title_layer.size.x > 500, "Title screen visible")

	# 1. Open Trophy Cabinet & verify all 12 Mode x Speed display cases!
	main._open_trophy_cabinet()
	await process_frame
	await process_frame
	_assert_true(main._trophy_cabinet_view.visible, "Trophy Cabinet visible")
	_assert_eq(main._trophy_cabinet_view._cases_grid.get_child_count(), 12, "Trophy Cabinet shows all 12 Mode x Speed cases")

	# 2. Start Unrestricted + Blitz (3+2) Campaign -> Starter Draft
	main._start_roguelike_run(RoguelikeData.ArmyMode.UNRESTRICTED, RoguelikeData.SpeedConfig.BLITZ)
	await process_frame
	await process_frame
	var sv: ShopView = main._shop_view
	_assert_true(sv.visible and sv.size.x > 500, "Starter Draft visible")
	sv._on_army_square_clicked(8)
	sv._on_army_square_clicked(9)
	sv._on_army_square_clicked(0) # Unrestricted lets starter piece go anywhere non-King!

	# 3. Open 64-Square Campaign Map!
	main._open_campaign_map()
	await process_frame
	await process_frame
	_assert_true(main._campaign_map_view.visible and main._campaign_map_view.size.x > 500, "64-Square Campaign Map visible")

	# 4. Launch Game #8 (Major Boss 1) in Blitz mode -> verify live Chess Clocks & Beginner Trophy unlock!
	main.run_state.game_number = 8
	main._launch_current_run_battle()
	await process_frame
	await process_frame
	_assert_true(main._battle_layer.visible, "Battle layer visible")
	_assert_true(main._clocks_enabled and main._bot_clock_panel.visible, "Blitz chess clocks active and visible")
	_assert_true(main._white_time_sec > 178.0 and main._white_time_sec <= 180.0, "Blitz clock initialized at 3:00 and ticking live")

	main.engine.status = ChessEngine.GameStatus.CHECKMATE
	main.engine.winner = ChessEngine.WHITE
	main.engine.match_stats["white_turns"] = 9
	main.engine.match_stats["white_captures"] = 5
	main._handle_roguelike_battle_over()
	await process_frame

	_assert_true(main._modal_layer.visible, "Major Boss Cashout + Trophy modal visible")
	_assert_eq(main.run_state.game_number, 9, "Advanced to Square #9 (Row 2) after Major Boss 1")
	var rec: Dictionary = main.trophy_mgr.get_slot_record(RoguelikeData.ArmyMode.UNRESTRICTED, RoguelikeData.SpeedConfig.BLITZ)
	_assert_eq(int(rec["highest_trophy"]), TrophyManager.TROPHY_BEGINNER, "Beginner Trophy recorded in Cabinet!")

	# 5. Test Mobile Portrait (430x957 — Pixel 9 Pro XL logical viewport) centering, horizontal bounds, tabs, and touch drag-over-button!
	var phone_vp := Vector2(430, 957)
	root.size = Vector2i(int(phone_vp.x), int(phone_vp.y))
	main.size = phone_vp
	main._apply_responsive_layout()
	await process_frame
	await process_frame

	# 5a. Title Screen centering & tabs
	main._modal_layer.visible = false
	main._show_screen(main.AppScreen.TITLE)
	await process_frame
	await process_frame
	var t_rect: Rect2 = main._title_card.get_global_rect()
	var t_left_gap := t_rect.position.x
	var t_right_gap := phone_vp.x - t_rect.end.x
	_assert_true(t_rect.position.x >= 0.0 and t_rect.end.x <= phone_vp.x + 1.0, "Phone Title card fits strictly inside screen width")
	_assert_true(absf(t_left_gap - t_right_gap) <= 4.0, "Phone Title card is horizontally centered")
	_assert_true(not main._title_cfg_card.visible, "Title rules panel collapsed by default for clean onboarding")
	_assert_no_horizontal_overflow(main._title_layer, phone_vp.x, "Phone Title (Campaign tab)")

	main._title_cfg_open = true
	main._refresh_title_config_preview()
	await process_frame
	_assert_true(main._title_cfg_card.visible, "Title rules panel expands cleanly on toggle")
	_assert_no_horizontal_overflow(main._title_layer, phone_vp.x, "Phone Title (Campaign tab rules open)")
	main._title_cfg_open = false
	main._refresh_title_config_preview()

	main._show_how_to_play_modal()
	await process_frame
	await process_frame
	_assert_true(main._modal_layer.visible, "How-to-Play quick guide modal opens")
	_assert_no_horizontal_overflow(main._modal_layer, phone_vp.x, "Phone How-to-Play modal")
	main._modal_layer.visible = false

	main._title_tab = main.TitleTab.CLASSIC
	main._refresh_title_tabs()
	await process_frame
	_assert_true(main._title_classic_box.visible and not main._title_camp_box.visible, "Title Classic tab switches cleanly")
	_assert_no_horizontal_overflow(main._title_layer, phone_vp.x, "Phone Title (Classic tab)")
	main._title_tab = main.TitleTab.CAMPAIGN
	main._refresh_title_tabs()

	# 5b. Armory Shop Tabs (Buyback / Pieces / Relics / Equipped) & Starter Draft bounds
	main.run_state.fallen_pieces.clear()
	main.run_state.open_shop()
	sv.open_for_run(main.run_state)
	main._show_screen(main.AppScreen.SHOP)
	await process_frame
	await process_frame
	_assert_true(sv._shop_tab_bar.visible and sv._pieces_col.visible and not sv._rel_col.visible, "Shop opens on Pieces tab when no casualties")
	_assert_no_horizontal_overflow(sv, phone_vp.x, "Phone Shop (Pieces tab)")

	# Inject a fallen piece and verify Buyback tab auto-opens and fits strictly inside 430px phone width!
	main.run_state.fallen_pieces.append({
		"origin_sq": 3,
		"type": ChessEngine.QUEEN,
		"abilities": ChessEngine.AB_SHIELDED | ChessEngine.AB_EXTRA_STEP,
		"rarity": RoguelikeData.RARITY_RARE,
		"original_cost": 20,
		"buyback_cost": 15,
		"soul_anchored": false,
		"reclaimed": false,
	})
	sv.open_for_run(main.run_state)
	await process_frame
	await process_frame
	_assert_true(sv._tab_buyback_btn.visible and sv._buyback_col.visible, "Shop auto-opens on Buyback tab when casualties exist")
	_assert_no_horizontal_overflow(sv, phone_vp.x, "Phone Shop (Buyback tab with 4 tabs visible)")

	sv.set_active_tab(ShopView.ShopTab.RELICS)
	await process_frame
	await process_frame
	_assert_true(sv._rel_col.visible and not sv._pieces_col.visible, "Shop switches to Relics tab")
	_assert_no_horizontal_overflow(sv, phone_vp.x, "Phone Shop (Relics tab)")

	sv.set_active_tab(ShopView.ShopTab.EQUIPPED)
	await process_frame
	await process_frame
	_assert_true(sv._equipped_col.visible and not sv._rel_col.visible, "Shop switches to Equipped tab")
	_assert_no_horizontal_overflow(sv, phone_vp.x, "Phone Shop (Equipped tab)")

	# 5c. Campaign Map centering & 2-tab switching
	main._open_campaign_map()
	await process_frame
	await process_frame
	_assert_true(main._campaign_map_view._split_box.vertical and main._campaign_map_view._mobile_tab_bar.visible, "Mobile Campaign Map uses tabs")
	var map_br: Rect2 = main._campaign_map_view._map_canvas._get_board_rect()
	var map_frame := Rect2(map_br.position - Vector2(22.0, 8.0), map_br.size + Vector2(30.0, 16.0))
	var mf_left: float = map_frame.position.x
	var mf_right: float = float(main._campaign_map_view._map_canvas.size.x) - map_frame.end.x
	_assert_true(absf(mf_left - mf_right) <= 2.0, "Mobile Campaign Map 8x8 frame is dead-center")
	_assert_no_horizontal_overflow(main._campaign_map_view, phone_vp.x, "Phone Campaign Map (Board tab)")

	main._campaign_map_view._mobile_tab = CampaignMapView.MapTab.DETAILS
	main._campaign_map_view._apply_responsive_metrics()
	await process_frame
	_assert_true(main._campaign_map_view._side_panel.visible and not main._campaign_map_view._board_pane.visible, "Mobile Campaign Map switches to Details tab")
	_assert_no_horizontal_overflow(main._campaign_map_view, phone_vp.x, "Phone Campaign Map (Details tab)")

	# 5d. Trophy Cabinet Mode Tabs (4 cases per mode, 2x2 grid, zero overflow)
	main._open_trophy_cabinet()
	await process_frame
	await process_frame
	var tc: TrophyCabinetView = main._trophy_cabinet_view
	_assert_eq(tc._cases_grid.columns, 2, "Mobile Trophy Cabinet uses 2 columns")
	_assert_eq(tc._cases_grid.get_child_count(), 4, "Mobile Trophy Cabinet shows 4 Speed cases per Mode tab")
	_assert_no_horizontal_overflow(tc, phone_vp.x, "Phone Trophy Cabinet (Normal tab)")

	tc.set_active_tab(TrophyCabinetView.CabinetTab.UNRESTRICTED)
	await process_frame
	await process_frame
	_assert_eq(tc._cases_grid.get_child_count(), 4, "Mobile Trophy Cabinet Unrestricted tab shows 4 cases")
	_assert_no_horizontal_overflow(tc, phone_vp.x, "Phone Trophy Cabinet (Unrestricted tab)")

	# 5e. Battle Screen + Cashout Modal bounds & centering
	main._launch_current_run_battle()
	await process_frame
	await process_frame
	_assert_true(main._battle_split.vertical and main._mobile_tab_bar.visible, "Mobile Battle uses vertical stack + tabs")
	var b_br: Rect2 = main._board_view._get_board_rect()
	var bv_left: float = b_br.position.x
	var bv_right: float = float(main._board_view.size.x) - b_br.end.x
	_assert_true(absf(bv_left - bv_right) <= 2.0, "Mobile Battle chessboard is dead-center")
	_assert_no_horizontal_overflow(main._battle_layer, phone_vp.x, "Phone Battle layer")

	main._show_cashout_modal(main._pending_payout, false, TrophyManager.TROPHY_BEGINNER, 8)
	await process_frame
	await process_frame
	var m_rect: Rect2 = main._modal_card.get_global_rect()
	_assert_true(m_rect.position.x >= 0.0 and m_rect.end.x <= phone_vp.x + 1.0, "Phone Cashout Modal fits strictly inside screen width")
	_assert_true(absf(m_rect.position.x - (phone_vp.x - m_rect.end.x)) <= 4.0, "Phone Cashout Modal is horizontally centered")

	# 5f. TouchScrollContainer drag-over-button test (slide screen while finger starts on a Button!)
	await _test_touch_drag_over_button()

	root.size = Vector2i(1360, 860)
	main.set_deferred("size", Vector2(1360, 860))
	await process_frame

	main.queue_free()
	await process_frame
	await process_frame


func _assert_no_horizontal_overflow(container: Control, max_w: float, label: String) -> void:
	var offenders: Array[String] = []
	_collect_overflowing_controls(container, max_w, offenders)
	if not offenders.is_empty():
		print("   OVERFLOW in %s: %s" % [label, ", ".join(offenders)])
	_assert_true(offenders.is_empty(), "%s has zero horizontal overflow (<= %.0fpx)" % [label, max_w])


func _collect_overflowing_controls(node: Node, max_w: float, out: Array[String]) -> void:
	if node is Control:
		var c := node as Control
		if not c.visible:
			return
		var r := c.get_global_rect()
		if r.size.x > 0.0 and (r.position.x < -1.5 or r.end.x > max_w + 1.5):
			out.append("%s[%.1f..%.1f]" % [c.get_class(), r.position.x, r.end.x])
		if c.clip_contents or c is ScrollContainer:
			# Still inspect children inside ScrollContainer to ensure content width <= max_w!
			pass
	for ch in node.get_children():
		_collect_overflowing_controls(ch, max_w, out)


func _test_touch_drag_over_button() -> void:
	var sub_vp := SubViewport.new()
	sub_vp.size = Vector2i(300, 200)
	sub_vp.gui_embed_subwindows = true
	root.add_child(sub_vp)

	var tsc := ChessTheme.TouchScrollContainer.new()
	tsc.size = Vector2(300, 200)
	sub_vp.add_child(tsc)

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tsc.add_child(vb)

	var clicked := [false]
	var target_btn: Button = null
	for i in range(12):
		var b := Button.new()
		b.text = "Row Button %d" % i
		b.custom_minimum_size = Vector2(260, 56)
		b.pressed.connect(func(): clicked[0] = true)
		vb.add_child(b)
		if i == 2:
			target_btn = b

	await process_frame
	await process_frame

	# 1) Drag starting directly on a Button -> scrolls smoothly WITHOUT clicking the button!
	var start_pt := target_btn.get_global_rect().get_center()
	var ev_down := InputEventMouseButton.new()
	ev_down.button_index = MOUSE_BUTTON_LEFT
	ev_down.pressed = true
	ev_down.position = start_pt
	ev_down.global_position = start_pt
	sub_vp.push_input(ev_down)

	var ev_drag := InputEventMouseMotion.new()
	ev_drag.position = start_pt - Vector2(0, 80)
	ev_drag.global_position = start_pt - Vector2(0, 80)
	ev_drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	sub_vp.push_input(ev_drag)

	var ev_up := InputEventMouseButton.new()
	ev_up.button_index = MOUSE_BUTTON_LEFT
	ev_up.pressed = false
	ev_up.position = start_pt - Vector2(0, 80)
	ev_up.global_position = start_pt - Vector2(0, 80)
	sub_vp.push_input(ev_up)
	await process_frame

	_assert_true(tsc.scroll_vertical >= 70, "TouchScrollContainer scrolls smoothly when dragging on top of a Button")
	_assert_true(not clicked[0], "Dragging on top of a Button does not accidentally trigger button press on release")

	# 2) Tap without dragging -> normal button click still fires!
	var tap_pt := target_btn.get_global_rect().get_center()
	var tap_down := InputEventMouseButton.new()
	tap_down.button_index = MOUSE_BUTTON_LEFT
	tap_down.pressed = true
	tap_down.position = tap_pt
	tap_down.global_position = tap_pt
	sub_vp.push_input(tap_down)

	var tap_up := InputEventMouseButton.new()
	tap_up.button_index = MOUSE_BUTTON_LEFT
	tap_up.pressed = false
	tap_up.position = tap_pt
	tap_up.global_position = tap_pt
	sub_vp.push_input(tap_up)
	await process_frame

	_assert_true(clicked[0], "Tapping a Button inside TouchScrollContainer without dragging fires normal click")

	sub_vp.queue_free()
	await process_frame
