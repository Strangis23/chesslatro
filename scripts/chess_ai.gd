class_name ChessAI
extends RefCounted

## Alpha-Beta Negamax Chess AI with Iterative Deepening, Killer Move Heuristic,
## Zero-Allocation Fast Move Ordering, Quiescence Search, Positional Evaluation
## (Passed Pawns, Rook Open/7th-Rank Files, King Shield), and Piece-Weighted
## Chesslatro Special Ability Valuation across all 64 Campaign Squares!

enum Difficulty {
	EASY,
	MEDIUM,
	HARD,
}

const INF := 1000000
const MATE_SCORE := 900000
const MAX_PLY := 24

const PIECE_VALUES := {
	ChessEngine.PAWN: 100,
	ChessEngine.KNIGHT: 320,
	ChessEngine.BISHOP: 335,
	ChessEngine.ROOK: 500,
	ChessEngine.QUEEN: 920,
	ChessEngine.KING: 20000,
}

const PST_PAWN := [
	 0,  0,  0,  0,  0,  0,  0,  0,
	55, 55, 55, 55, 55, 55, 55, 55,
	14, 14, 24, 34, 34, 24, 14, 14,
	 6,  6, 12, 28, 28, 12,  6,  6,
	 0,  0,  2, 24, 24,  2,  0,  0,
	 5, -5,-10,  0,  0,-10, -5,  5,
	 5, 10, 10,-22,-22, 10, 10,  5,
	 0,  0,  0,  0,  0,  0,  0,  0,
]

const PST_KNIGHT := [
	-50,-40,-30,-30,-30,-30,-40,-50,
	-40,-20,  0,  0,  0,  0,-20,-40,
	-30,  0, 14, 18, 18, 14,  0,-30,
	-30,  6, 18, 24, 24, 18,  6,-30,
	-30,  0, 18, 24, 24, 18,  0,-30,
	-30,  5, 12, 16, 16, 12,  5,-30,
	-40,-20,  0,  5,  5,  0,-20,-40,
	-50,-40,-30,-30,-30,-30,-40,-50,
]

const PST_BISHOP := [
	-20,-10,-10,-10,-10,-10,-10,-20,
	-10,  0,  0,  0,  0,  0,  0,-10,
	-10,  0, 10, 14, 14, 10,  0,-10,
	-10,  6, 10, 14, 14, 10,  6,-10,
	-10,  0, 14, 14, 14, 14,  0,-10,
	-10, 10, 10, 12, 12, 10, 10,-10,
	-10,  8,  0,  0,  0,  0,  8,-10,
	-20,-10,-10,-10,-10,-10,-10,-20,
]

const PST_ROOK := [
	 0,  0,  4,  8,  8,  4,  0,  0,
	10, 16, 16, 16, 16, 16, 16, 10,
	-5,  0,  0,  0,  0,  0,  0, -5,
	-5,  0,  0,  0,  0,  0,  0, -5,
	-5,  0,  0,  0,  0,  0,  0, -5,
	-5,  0,  0,  0,  0,  0,  0, -5,
	-5,  0,  0,  0,  0,  0,  0, -5,
	 0,  0,  4, 10, 10,  4,  0,  0,
]

const PST_QUEEN := [
	-20,-10,-10, -5, -5,-10,-10,-20,
	-10,  0,  4,  4,  4,  4,  0,-10,
	-10,  0,  6,  8,  8,  6,  0,-10,
	 -5,  0,  8, 10, 10,  8,  0, -5,
	  0,  0,  6,  8,  8,  6,  0, -5,
	-10,  5,  6,  6,  6,  6,  0,-10,
	-10,  0,  5,  0,  0,  0,  0,-10,
	-20,-10,-10, -5, -5,-10,-10,-20,
]

const PST_KING_MG := [
	-30,-40,-40,-50,-50,-40,-40,-30,
	-30,-40,-40,-50,-50,-40,-40,-30,
	-30,-40,-40,-50,-50,-40,-40,-30,
	-30,-40,-40,-50,-50,-40,-40,-30,
	-20,-30,-30,-40,-40,-30,-30,-20,
	-10,-20,-20,-20,-20,-20,-20,-10,
	 20, 20,  0,  0,  0,  0, 20, 20,
	 20, 34, 14,  0,  0, 14, 34, 20,
]

const PST_KING_EG := [
	-50,-40,-30,-20,-20,-30,-40,-50,
	-30,-20,-10,  0,  0,-10,-20,-30,
	-30,-10, 20, 30, 30, 20,-10,-30,
	-30,-10, 30, 40, 40, 30,-10,-30,
	-30,-10, 30, 40, 40, 30,-10,-30,
	-30,-10, 20, 30, 30, 20,-10,-30,
	-30,-30,  0,  0,  0,  0,-30,-30,
	-50,-30,-30,-30,-30,-30,-30,-50,
]

var _deadline_ms: int = 0
var _timed_out: bool = false
var _nodes: int = 0
var _use_quiescence: bool = true
var _q_max_depth: int = 3
var _advanced_eval: bool = true
var _killer1: PackedInt32Array = PackedInt32Array()
var _killer2: PackedInt32Array = PackedInt32Array()
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	_rng.randomize()
	_killer1.resize(MAX_PLY)
	_killer2.resize(MAX_PLY)


func choose_best_move(engine: ChessEngine, difficulty: Difficulty) -> int:
	match difficulty:
		Difficulty.EASY:
			return choose_best_move_for_level(engine, 2, false)
		Difficulty.MEDIUM:
			return choose_best_move_for_level(engine, 5, false)
		_:
			return choose_best_move_for_level(engine, 8, false)


## Fine-grained 64-game campaign AI scaling (Game 1 Novice -> Game 64 Super-Grandmaster).
func choose_best_move_for_campaign(engine: ChessEngine, game_number: int, fast_clock: bool = false) -> int:
	var g := clampi(game_number, 1, 64)
	var row := int((g - 1) / 8.0) + 1
	var step := ((g - 1) % 8) + 1
	return _search_with_profile(engine, row, step, fast_clock)


## 8 Progressive AI Levels (Row 1 = Lv.1 Beginner -> Row 8 = Lv.8 Grandmaster).
func choose_best_move_for_level(engine: ChessEngine, ai_level: int, fast_clock: bool = false) -> int:
	var lvl := clampi(ai_level, 1, 8)
	return _search_with_profile(engine, lvl, 6, fast_clock)


func _search_with_profile(engine: ChessEngine, lvl: int, step_in_row: int, fast_clock: bool) -> int:
	var work := engine.clone()
	var legal := work.generate_legal_moves(false, work.has_custom_abilities)
	if legal.is_empty():
		return 0
	if legal.size() == 1:
		return legal[0]

	var custom := work.has_custom_abilities
	var max_depth := 2
	var time_budget_ms := 400
	var noise_cp := 0
	_use_quiescence = true
	_q_max_depth = 3
	_advanced_eval = (lvl >= 4)

	match lvl:
		1:
			max_depth = 1 if step_in_row <= 4 else 2
			time_budget_ms = 140 + step_in_row * 12
			noise_cp = maxi(135, 250 - step_in_row * 14)
			_use_quiescence = false
		2:
			max_depth = 2
			time_budget_ms = 240 + step_in_row * 14
			noise_cp = maxi(75, 135 - step_in_row * 7)
			_use_quiescence = (step_in_row >= 4)
			_q_max_depth = 1
		3:
			max_depth = 2 if (custom and step_in_row <= 4) else 3
			time_budget_ms = 340 + step_in_row * 18
			noise_cp = maxi(36, 72 - step_in_row * 4)
			_use_quiescence = true
			_q_max_depth = 2
		4:
			max_depth = 3
			time_budget_ms = 460 + step_in_row * 22
			noise_cp = maxi(16, 34 - step_in_row * 2)
			_use_quiescence = true
			_q_max_depth = 2
		5:
			max_depth = 3
			time_budget_ms = 600 + step_in_row * 25
			noise_cp = maxi(6, 15 - step_in_row)
			_use_quiescence = true
			_q_max_depth = 3
		6:
			max_depth = 3 if (custom and step_in_row <= 4) else 4
			time_budget_ms = 760 + step_in_row * 28
			noise_cp = maxi(0, 5 - step_in_row)
			_use_quiescence = true
			_q_max_depth = 3
		7:
			max_depth = 4
			time_budget_ms = 960 + step_in_row * 30
			noise_cp = 0
			_use_quiescence = true
			_q_max_depth = 4
		_:
			max_depth = 4 if custom else 5
			time_budget_ms = 1200 + step_in_row * 35
			noise_cp = 0
			_use_quiescence = true
			_q_max_depth = 4

	if fast_clock:
		time_budget_ms = mini(time_budget_ms, 380)

	_killer1.fill(0)
	_killer2.fill(0)
	_deadline_ms = Time.get_ticks_msec() + time_budget_ms
	_timed_out = false
	_nodes = 0

	var ordered := _order_moves_fast(work, legal, 0)
	var best_move: int = ordered[0]
	var root_side := work.side_to_move

	for depth in range(1, max_depth + 1):
		var best_score := -INF
		var best_real_score := -INF
		var iter_best: int = ordered[0]
		var alpha := -INF
		var beta := INF
		var root_scores := PackedInt32Array()
		root_scores.resize(ordered.size())

		for idx in range(ordered.size()):
			var m: int = ordered[idx]
			var search_alpha := alpha - noise_cp * 2 if (noise_cp > 0 and alpha > -INF + noise_cp * 2) else alpha
			var undo = work.make_move_fast(m)
			var score: int
			var enemy_king_sq := work.black_king_sq if root_side == ChessEngine.WHITE else work.white_king_sq
			if enemy_king_sq == -1:
				score = MATE_SCORE - 1
			elif not custom and (work.halfmove_clock >= 100 or work.is_insufficient_material()):
				score = 0
			elif work.side_to_move == root_side:
				score = _negamax(work, maxi(1, depth - 1), search_alpha, beta, 1)
			else:
				score = -_negamax(work, depth - 1, -beta, -search_alpha, 1)
			work.unmake_move_fast(undo)

			if _timed_out and depth > 1:
				break

			var failed_low := (score <= search_alpha and best_real_score > -INF)
			var is_mate: bool = absi(score) >= MATE_SCORE - 1000
			var jitter := _rng.randi_range(-noise_cp, noise_cp) if (noise_cp > 0 and not is_mate and not failed_low) else 0
			var adj_score := -INF if failed_low else (score + jitter)
			root_scores[idx] = score if not failed_low else -INF

			if not failed_low and adj_score > best_score:
				best_score = adj_score
				iter_best = m
			if score > best_real_score:
				best_real_score = score
			if score > alpha:
				alpha = score

		if _timed_out and depth > 1:
			break

		best_move = iter_best
		_sort_moves_by_scores(ordered, root_scores)

		if best_real_score >= MATE_SCORE - 1000:
			break

	return best_move


func _negamax(engine: ChessEngine, depth: int, alpha: int, beta: int, ply: int) -> int:
	_nodes += 1
	if (_nodes & 511) == 0 and Time.get_ticks_msec() >= _deadline_ms:
		_timed_out = true
		return 0

	var us := engine.side_to_move
	var my_ksq := engine.white_king_sq if us == ChessEngine.WHITE else engine.black_king_sq
	var enemy_ksq := engine.black_king_sq if us == ChessEngine.WHITE else engine.white_king_sq
	if my_ksq == -1:
		return -MATE_SCORE + ply
	if enemy_ksq == -1:
		return MATE_SCORE - ply

	var legal := engine.generate_legal_moves(false, engine.has_custom_abilities)
	if legal.is_empty():
		if engine.is_in_check():
			return -MATE_SCORE + ply
		return 0

	if not engine.has_custom_abilities and (engine.halfmove_clock >= 100 or engine.is_insufficient_material()):
		return 0

	if depth <= 0:
		if _use_quiescence:
			return _quiescence(engine, alpha, beta, _q_max_depth)
		return _evaluate(engine)

	var ordered := _order_moves_fast(engine, legal, ply)
	var best := -INF

	for m in ordered:
		var undo = engine.make_move_fast(m)
		var score: int
		if engine.side_to_move == us:
			score = _negamax(engine, depth - 1, alpha, beta, ply + 1)
		else:
			score = -_negamax(engine, depth - 1, -beta, -alpha, ply + 1)
		engine.unmake_move_fast(undo)

		if _timed_out:
			return 0

		if score > best:
			best = score
		if score > alpha:
			alpha = score
		if alpha >= beta:
			if ply < MAX_PLY and (ChessEngine.move_flags(m) & ChessEngine.FLAG_CAPTURE) == 0:
				if _killer1[ply] != m:
					_killer2[ply] = _killer1[ply]
					_killer1[ply] = m
			break

	return best


func _quiescence(engine: ChessEngine, alpha: int, beta: int, qdepth: int) -> int:
	_nodes += 1
	if (_nodes & 511) == 0 and Time.get_ticks_msec() >= _deadline_ms:
		_timed_out = true
		return 0

	var us := engine.side_to_move
	var my_ksq := engine.white_king_sq if us == ChessEngine.WHITE else engine.black_king_sq
	var enemy_ksq := engine.black_king_sq if us == ChessEngine.WHITE else engine.white_king_sq
	if my_ksq == -1:
		return -MATE_SCORE + 20
	if enemy_ksq == -1:
		return MATE_SCORE - 20

	var stand_pat := _evaluate(engine)
	if stand_pat >= beta:
		return beta
	if stand_pat > alpha:
		alpha = stand_pat
	if qdepth <= 0:
		return stand_pat

	var captures := engine.generate_legal_moves(true, false)
	if captures.is_empty():
		return stand_pat

	var ordered := _order_moves_fast(engine, captures, MAX_PLY - 1)
	for m in ordered:
		var undo = engine.make_move_fast(m)
		var score: int
		if engine.side_to_move == us:
			score = _quiescence(engine, alpha, beta, qdepth - 1)
		else:
			score = -_quiescence(engine, -beta, -alpha, qdepth - 1)
		engine.unmake_move_fast(undo)

		if _timed_out:
			return 0

		if score >= beta:
			return beta
		if score > alpha:
			alpha = score

	return alpha


func _order_moves_fast(engine: ChessEngine, moves: PackedInt32Array, ply: int) -> PackedInt32Array:
	var n := moves.size()
	var ordered := moves.duplicate()
	if n <= 1:
		return ordered

	var scores := PackedInt32Array()
	scores.resize(n)
	var k1 := _killer1[ply] if ply < MAX_PLY else 0
	var k2 := _killer2[ply] if ply < MAX_PLY else 0

	for idx in range(n):
		var m: int = ordered[idx]
		var sc := 0
		var flags := ChessEngine.move_flags(m)
		var promo := ChessEngine.move_promo(m)
		if (flags & ChessEngine.FLAG_PASS_BONUS) != 0:
			sc = -80
		elif (flags & ChessEngine.FLAG_DETONATE) != 0:
			sc = 1100
		else:
			if promo != 0:
				sc += 9000 + int(PIECE_VALUES.get(promo, 0))
			if (flags & ChessEngine.FLAG_CAPTURE) != 0:
				var to_sq := ChessEngine.move_to(m)
				var victim_p := engine.board[to_sq]
				var victim_v: int = PIECE_VALUES.get(ChessEngine.piece_type(victim_p), 100)
				var attacker_p := engine.board[ChessEngine.move_from(m)]
				var attacker_v: int = PIECE_VALUES.get(ChessEngine.piece_type(attacker_p), 100)
				sc += 2000 + victim_v * 10 - attacker_v
				if engine.has_custom_abilities and engine.ability_masks[to_sq] != ChessEngine.AB_NONE:
					sc += 350
			elif m == k1:
				sc += 900
			elif m == k2:
				sc += 800
			if (flags & (ChessEngine.FLAG_CASTLE_K | ChessEngine.FLAG_CASTLE_Q)) != 0:
				sc += 160
		scores[idx] = sc

	_sort_moves_by_scores(ordered, scores)
	return ordered


static func _sort_moves_by_scores(moves: PackedInt32Array, scores: PackedInt32Array) -> void:
	var n := moves.size()
	for i in range(1, n):
		var key_s: int = scores[i]
		var key_m: int = moves[i]
		var j := i - 1
		while j >= 0 and scores[j] < key_s:
			scores[j + 1] = scores[j]
			moves[j + 1] = moves[j]
			j -= 1
		scores[j + 1] = key_s
		moves[j + 1] = key_m


func _evaluate(engine: ChessEngine) -> int:
	var white_score := 0
	var black_score := 0
	var non_pawn_material := 0
	var w_bishops := 0
	var b_bishops := 0
	var w_pawn_files := 0
	var b_pawn_files := 0
	var custom := engine.has_custom_abilities

	for sq in range(64):
		var p := engine.board[sq]
		if p == ChessEngine.EMPTY:
			continue
		var pt := p & ChessEngine.TYPE_MASK
		if pt == ChessEngine.PAWN:
			var f_bit := 1 << (sq & 7)
			if (p & ChessEngine.COLOR_MASK) == ChessEngine.WHITE:
				w_pawn_files |= f_bit
			else:
				b_pawn_files |= f_bit
		elif pt != ChessEngine.KING:
			non_pawn_material += PIECE_VALUES[pt]

	var is_endgame := non_pawn_material <= 2600

	for sq in range(64):
		var p := engine.board[sq]
		if p == ChessEngine.EMPTY:
			continue
		var pt := p & ChessEngine.TYPE_MASK
		var col := p & ChessEngine.COLOR_MASK
		var r := sq >> 3
		var f := sq & 7
		var pst_idx := (7 - r) * 8 + f if col == ChessEngine.WHITE else r * 8 + f

		var base_val: int = PIECE_VALUES[pt]
		var val := base_val
		match pt:
			ChessEngine.PAWN:
				val += PST_PAWN[pst_idx]
				if _advanced_eval:
					# Passed pawn bonus on files without enemy pawns ahead/blocking
					var adj_mask := (1 << f) | ((1 << (f - 1)) if f > 0 else 0) | ((1 << (f + 1)) if f < 7 else 0)
					if col == ChessEngine.WHITE and (b_pawn_files & adj_mask) == 0:
						val += r * r * 3
					elif col == ChessEngine.BLACK and (w_pawn_files & adj_mask) == 0:
						var adv_r := 7 - r
						val += adv_r * adv_r * 3
			ChessEngine.KNIGHT:
				val += PST_KNIGHT[pst_idx]
			ChessEngine.BISHOP:
				val += PST_BISHOP[pst_idx]
				if col == ChessEngine.WHITE:
					w_bishops += 1
				else:
					b_bishops += 1
			ChessEngine.ROOK:
				val += PST_ROOK[pst_idx]
				if _advanced_eval:
					var f_mask := 1 << f
					var own_p := w_pawn_files if col == ChessEngine.WHITE else b_pawn_files
					var opp_p := b_pawn_files if col == ChessEngine.WHITE else w_pawn_files
					if (own_p & f_mask) == 0:
						val += 24 if (opp_p & f_mask) == 0 else 12
			ChessEngine.QUEEN:
				val += PST_QUEEN[pst_idx]
			ChessEngine.KING:
				val += PST_KING_EG[pst_idx] if is_endgame else PST_KING_MG[pst_idx]
				if _advanced_eval and not is_endgame:
					var shield_r := r + 1 if col == ChessEngine.WHITE else r - 1
					if shield_r >= 0 and shield_r <= 7:
						for df: int in [-1, 0, 1]:
							var sf := f + df
							if sf >= 0 and sf <= 7:
								var sp := engine.board[shield_r * 8 + sf]
								if sp == (col | ChessEngine.PAWN):
									val += 12

		# Piece-weighted valuation for Chesslatro special abilities & multi-ability combos!
		if custom:
			var ab := engine.ability_masks[sq]
			var st := engine.piece_state[sq]
			if ab != ChessEngine.AB_NONE:
				var p_scale := clampf(float(base_val) / 320.0, 0.55, 2.2)
				var ab_cnt := 0
				if (ab & ChessEngine.AB_DOUBLE_MOVE) != 0:
					val += int(210.0 * p_scale)
					ab_cnt += 1
				if (ab & ChessEngine.AB_EXTRA_STEP) != 0:
					val += int(95.0 * p_scale)
					ab_cnt += 1
				if (ab & ChessEngine.AB_EXPLOSIVE) != 0:
					val += 115
					ab_cnt += 1
				if (ab & ChessEngine.AB_VENGEFUL) != 0:
					val += 95
					ab_cnt += 1
				if (ab & ChessEngine.AB_GHOST) != 0:
					val += int(88.0 * p_scale)
					ab_cnt += 1
				if (st & ChessEngine.STATE_SHIELD) != 0:
					val += 95 + int(float(base_val) * 0.22)
					ab_cnt += 1
				if (st & ChessEngine.STATE_PHOENIX) != 0:
					val += 90 + int(float(base_val) * 0.28)
					ab_cnt += 1
				if ab_cnt >= 2:
					val += (ab_cnt - 1) * 55

		if col == ChessEngine.WHITE:
			white_score += val
		else:
			black_score += val

	if w_bishops >= 2:
		white_score += 38
	if b_bishops >= 2:
		black_score += 38

	var diff := white_score - black_score
	return diff if engine.side_to_move == ChessEngine.WHITE else -diff
