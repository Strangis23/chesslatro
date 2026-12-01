class_name ChessEngine
extends RefCounted

## Complete FIDE-compliant Standard Chess rules engine + Chesslatro roguelike ability system.
## When has_custom_abilities == false, behaves as a pure, perft-verified FIDE chess engine.
## Board indexing: sq = rank * 8 + file (rank 0 = Rank 1 / White home, file 0 = a-file).

const EMPTY := 0
const PAWN := 1
const KNIGHT := 2
const BISHOP := 3
const ROOK := 4
const QUEEN := 5
const KING := 6

const TYPE_MASK := 7
const WHITE := 8
const BLACK := 16
const COLOR_MASK := 24

const CASTLE_WK := 1
const CASTLE_WQ := 2
const CASTLE_BK := 4
const CASTLE_BQ := 8

# Move flags packed at bits 15..20
const FLAG_NONE := 0
const FLAG_CAPTURE := 1
const FLAG_DOUBLE_PAWN := 2
const FLAG_EN_PASSANT := 4
const FLAG_CASTLE_K := 8
const FLAG_CASTLE_Q := 16
const FLAG_DETONATE := 32
const FLAG_PASS_BONUS := 64

# Chesslatro Piece Ability Bitmask
const AB_NONE := 0
const AB_DOUBLE_MOVE := 1  # Swift: gets an extra move each turn
const AB_EXTRA_STEP := 2   # Extended: moves an additional space / extended reach
const AB_EXPLOSIVE := 4    # Volatile: 3x3 blast on capture or manual Detonate
const AB_VENGEFUL := 8     # Vengeful: when captured, destroys the capturing piece too
const AB_SHIELDED := 16    # Armored: absorbs first capture each match
const AB_MIDAS := 32       # Gilded: +$4 gold on each capture
const AB_GHOST := 64       # Phantom: moves through 1 friendly blocker / extra knight leap
const AB_PHOENIX := 128    # Immortal: respawns once on home rank when destroyed

# Per-square runtime ability state flags
const STATE_NONE := 0
const STATE_SHIELD := 1
const STATE_PHOENIX := 2
const STATE_MOVED_ONCE := 4

enum GameStatus {
	ONGOING,
	CHECKMATE,
	STALEMATE,
	DRAW_INSUFFICIENT,
	DRAW_THREEFOLD,
	DRAW_FIFTY_MOVE,
	RESIGNED_WHITE,
	RESIGNED_BLACK,
	TIMEOUT_WHITE,
	TIMEOUT_BLACK,
	DRAW_AGREED,
}

const START_FEN := "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"

const FILES := "abcdefgh"
const KNIGHT_OFFSETS: Array[Vector2i] = [
	Vector2i(-2, -1), Vector2i(-2, 1), Vector2i(-1, -2), Vector2i(-1, 2),
	Vector2i(1, -2), Vector2i(1, 2), Vector2i(2, -1), Vector2i(2, 1),
]
const EXT_KNIGHT_OFFSETS: Array[Vector2i] = [
	Vector2i(-3, -1), Vector2i(-3, 1), Vector2i(-1, -3), Vector2i(-1, 3),
	Vector2i(1, -3), Vector2i(1, 3), Vector2i(3, -1), Vector2i(3, 1),
]
const GHOST_KNIGHT_OFFSETS: Array[Vector2i] = [
	Vector2i(-2, 0), Vector2i(2, 0), Vector2i(0, -2), Vector2i(0, 2),
	Vector2i(-2, -2), Vector2i(-2, 2), Vector2i(2, -2), Vector2i(2, 2),
]
const KING_OFFSETS: Array[Vector2i] = [
	Vector2i(-1, -1), Vector2i(-1, 0), Vector2i(-1, 1),
	Vector2i(0, -1), Vector2i(0, 1),
	Vector2i(1, -1), Vector2i(1, 0), Vector2i(1, 1),
]
const BISHOP_DIRS: Array[Vector2i] = [
	Vector2i(-1, -1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(1, 1),
]
const ROOK_DIRS: Array[Vector2i] = [
	Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1),
]
const QUEEN_DIRS: Array[Vector2i] = [
	Vector2i(-1, -1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(1, 1),
	Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1),
]

var board: PackedInt32Array = PackedInt32Array()
var ability_masks: PackedInt32Array = PackedInt32Array()
var piece_state: PackedInt32Array = PackedInt32Array()
var piece_rarity: PackedInt32Array = PackedInt32Array()
var piece_origin_sq: PackedInt32Array = PackedInt32Array() # Tracks starting White roster sq (0..15) or -1

var has_custom_abilities: bool = false
var extra_move_sq: int = -1 # Non-negative when a Swift piece is taking its bonus move

var side_to_move: int = WHITE
var castling_rights: int = 15
var ep_square: int = -1
var halfmove_clock: int = 0
var fullmove_number: int = 1
var white_king_sq: int = 4
var black_king_sq: int = 60

var status: GameStatus = GameStatus.ONGOING
var winner: int = 0

var history: Array[Dictionary] = []
var position_counts: Dictionary = {}
var captured_by_white: Array[int] = []
var captured_by_black: Array[int] = []

# Roguelike match telemetry (used for Balatro-style cashouts & passive triggers)
var match_stats: Dictionary = {}
var last_events: Array[String] = []
var last_explosion_squares: Array[int] = []


func _init() -> void:
	board.resize(64)
	ability_masks.resize(64)
	piece_state.resize(64)
	piece_rarity.resize(64)
	piece_origin_sq.resize(64)
	reset()


func reset() -> void:
	load_fen(START_FEN)


func _reset_abilities_and_stats() -> void:
	for i in range(64):
		ability_masks[i] = AB_NONE
		piece_state[i] = STATE_NONE
		piece_rarity[i] = 0
		piece_origin_sq[i] = -1
	has_custom_abilities = false
	extra_move_sq = -1
	last_events.clear()
	last_explosion_squares.clear()
	match_stats = {
		"white_turns": 0,
		"white_captures": 0,
		"major_minor_captures": 0,
		"checks_by_white": 0,
		"explosion_kills": 0,
		"vengeful_triggers": 0,
		"phoenix_triggers": 0,
		"midas_gold": 0,
		"overclock_triggers": 0,
	}


func set_square_abilities(sq: int, mask: int, rarity: int = 0) -> void:
	if sq < 0 or sq >= 64:
		return
	ability_masks[sq] = mask
	piece_rarity[sq] = rarity
	var st := STATE_NONE
	if (mask & AB_SHIELDED) != 0:
		st |= STATE_SHIELD
	if (mask & AB_PHOENIX) != 0:
		st |= STATE_PHOENIX
	piece_state[sq] = st
	if mask != AB_NONE:
		has_custom_abilities = true


func setup_custom_battle(white_roster: Array[Dictionary], black_roster: Array[Dictionary]) -> void:
	for i in range(64):
		board[i] = EMPTY
	_reset_abilities_and_stats()
	has_custom_abilities = true
	white_king_sq = -1
	black_king_sq = -1

	for item in white_roster:
		var sq: int = item["sq"]
		var pt: int = item["type"]
		if pt == EMPTY:
			continue
		board[sq] = WHITE | pt
		piece_origin_sq[sq] = sq
		if pt == KING:
			white_king_sq = sq
		var ab: int = item.get("abilities", AB_NONE)
		var rar: int = item.get("rarity", 0)
		set_square_abilities(sq, ab, rar)

	for item in black_roster:
		var sq: int = item["sq"]
		var pt: int = item["type"]
		if pt == EMPTY:
			continue
		board[sq] = BLACK | pt
		if pt == KING:
			black_king_sq = sq
		var ab: int = item.get("abilities", AB_NONE)
		var rar: int = item.get("rarity", 0)
		set_square_abilities(sq, ab, rar)

	# Determine valid castling rights from actual starting king/rook placement
	castling_rights = 0
	if white_king_sq == 4:
		if board[7] == (WHITE | ROOK): castling_rights |= CASTLE_WK
		if board[0] == (WHITE | ROOK): castling_rights |= CASTLE_WQ
	if black_king_sq == 60:
		if board[63] == (BLACK | ROOK): castling_rights |= CASTLE_BK
		if board[56] == (BLACK | ROOK): castling_rights |= CASTLE_BQ

	side_to_move = WHITE
	ep_square = -1
	halfmove_clock = 0
	fullmove_number = 1
	history.clear()
	captured_by_white.clear()
	captured_by_black.clear()
	position_counts.clear()
	status = GameStatus.ONGOING
	winner = 0
	position_counts[get_position_key()] = 1
	_update_game_status()


func get_surviving_white_origin_squares() -> PackedInt32Array:
	var surviving := PackedInt32Array()
	for sq in range(64):
		var p := board[sq]
		if p != EMPTY and (p & COLOR_MASK) == WHITE:
			var orig := piece_origin_sq[sq]
			if orig >= 0:
				surviving.append(orig)
	return surviving


func clone() -> ChessEngine:
	var c := ChessEngine.new()
	c.board = board.duplicate()
	c.ability_masks = ability_masks.duplicate()
	c.piece_state = piece_state.duplicate()
	c.piece_rarity = piece_rarity.duplicate()
	c.piece_origin_sq = piece_origin_sq.duplicate()
	c.has_custom_abilities = has_custom_abilities
	c.extra_move_sq = extra_move_sq
	c.side_to_move = side_to_move
	c.castling_rights = castling_rights
	c.ep_square = ep_square
	c.halfmove_clock = halfmove_clock
	c.fullmove_number = fullmove_number
	c.white_king_sq = white_king_sq
	c.black_king_sq = black_king_sq
	c.status = status
	c.winner = winner
	c.position_counts = position_counts.duplicate()
	c.captured_by_white = captured_by_white.duplicate()
	c.captured_by_black = captured_by_black.duplicate()
	c.match_stats = match_stats.duplicate()
	return c


# --- Static Helpers ---

static func piece_type(p: int) -> int:
	return p & TYPE_MASK


static func piece_color(p: int) -> int:
	return p & COLOR_MASK


static func opponent(color: int) -> int:
	return BLACK if color == WHITE else WHITE


static func sq_of(rank: int, file: int) -> int:
	return rank * 8 + file


static func sq_rank(sq: int) -> int:
	return sq >> 3


static func sq_file(sq: int) -> int:
	return sq & 7


static func sq_to_algebraic(sq: int) -> String:
	if sq < 0 or sq >= 64:
		return "-"
	return FILES[sq & 7] + str((sq >> 3) + 1)


static func algebraic_to_sq(s: String) -> int:
	if s.length() != 2:
		return -1
	var f := FILES.find(s[0])
	var r := int(s[1]) - 1
	if f < 0 or f > 7 or r < 0 or r > 7:
		return -1
	return r * 8 + f


static func encode_move(from_sq: int, to_sq: int, promo: int = 0, flags: int = 0) -> int:
	return from_sq | (to_sq << 6) | (promo << 12) | (flags << 15)


static func move_from(m: int) -> int:
	return m & 63


static func move_to(m: int) -> int:
	return (m >> 6) & 63


static func move_promo(m: int) -> int:
	return (m >> 12) & 7


static func move_flags(m: int) -> int:
	return (m >> 15) & 127


static func move_to_uci(m: int) -> String:
	var flags := move_flags(m)
	if (flags & FLAG_PASS_BONUS) != 0:
		return "pass"
	if (flags & FLAG_DETONATE) != 0:
		return "boom:" + sq_to_algebraic(move_from(m))
	var s := sq_to_algebraic(move_from(m)) + sq_to_algebraic(move_to(m))
	var promo := move_promo(m)
	match promo:
		QUEEN: s += "q"
		ROOK: s += "r"
		BISHOP: s += "b"
		KNIGHT: s += "n"
	return s


static func piece_letter(ptype: int) -> String:
	match ptype:
		PAWN: return "P"
		KNIGHT: return "N"
		BISHOP: return "B"
		ROOK: return "R"
		QUEEN: return "Q"
		KING: return "K"
	return ""


static func piece_name(ptype: int) -> String:
	match ptype:
		PAWN: return "Pawn"
		KNIGHT: return "Knight"
		BISHOP: return "Bishop"
		ROOK: return "Rook"
		QUEEN: return "Queen"
		KING: return "King"
	return "Empty"


static func piece_value(ptype: int) -> int:
	match ptype:
		PAWN: return 1
		KNIGHT: return 3
		BISHOP: return 3
		ROOK: return 5
		QUEEN: return 9
	return 0


# --- FEN Parsing & Export ---

func load_fen(fen: String) -> bool:
	var parts := fen.strip_edges().split(" ", false)
	if parts.size() < 4:
		return false

	for i in range(64):
		board[i] = EMPTY
	_reset_abilities_and_stats()
	white_king_sq = -1
	black_king_sq = -1

	var rows := parts[0].split("/")
	if rows.size() != 8:
		return false

	for row_idx in range(8):
		var rank := 7 - row_idx
		var file := 0
		var row_str := rows[row_idx]
		for ch_idx in range(row_str.length()):
			var ch := row_str[ch_idx]
			if ch >= "1" and ch <= "8":
				file += int(ch)
			else:
				var color := WHITE if ch == ch.to_upper() else BLACK
				var lower := ch.to_lower()
				var ptype := EMPTY
				match lower:
					"p": ptype = PAWN
					"n": ptype = KNIGHT
					"b": ptype = BISHOP
					"r": ptype = ROOK
					"q": ptype = QUEEN
					"k": ptype = KING
					_: return false
				if file > 7:
					return false
				var sq := rank * 8 + file
				board[sq] = color | ptype
				if ptype == KING:
					if color == WHITE:
						white_king_sq = sq
					else:
						black_king_sq = sq
				file += 1
		if file != 8:
			return false

	side_to_move = WHITE if parts[1] == "w" else BLACK

	castling_rights = 0
	if parts[2] != "-":
		if parts[2].contains("K"): castling_rights |= CASTLE_WK
		if parts[2].contains("Q"): castling_rights |= CASTLE_WQ
		if parts[2].contains("k"): castling_rights |= CASTLE_BK
		if parts[2].contains("q"): castling_rights |= CASTLE_BQ

	ep_square = -1 if parts[3] == "-" else algebraic_to_sq(parts[3])
	halfmove_clock = int(parts[4]) if parts.size() >= 5 else 0
	fullmove_number = int(parts[5]) if parts.size() >= 6 else 1

	history.clear()
	captured_by_white.clear()
	captured_by_black.clear()
	position_counts.clear()
	status = GameStatus.ONGOING
	winner = 0

	var key := get_position_key()
	position_counts[key] = 1
	_update_game_status()
	return true


func to_fen() -> String:
	var rows: PackedStringArray = []
	for rank in range(7, -1, -1):
		var row_s := ""
		var empty_run := 0
		for file in range(8):
			var p := board[rank * 8 + file]
			if p == EMPTY:
				empty_run += 1
			else:
				if empty_run > 0:
					row_s += str(empty_run)
					empty_run = 0
				var l := piece_letter(piece_type(p))
				row_s += l if piece_color(p) == WHITE else l.to_lower()
		if empty_run > 0:
			row_s += str(empty_run)
		rows.append(row_s)

	var side_s := "w" if side_to_move == WHITE else "b"
	var castle_s := ""
	if castling_rights & CASTLE_WK: castle_s += "K"
	if castling_rights & CASTLE_WQ: castle_s += "Q"
	if castling_rights & CASTLE_BK: castle_s += "k"
	if castling_rights & CASTLE_BQ: castle_s += "q"
	if castle_s.is_empty():
		castle_s = "-"

	var ep_s := sq_to_algebraic(ep_square)
	return "%s %s %s %s %d %d" % ["/".join(rows), side_s, castle_s, ep_s, halfmove_clock, fullmove_number]


func get_position_key() -> String:
	var rows: PackedStringArray = []
	for rank in range(7, -1, -1):
		var row_s := ""
		var empty_run := 0
		for file in range(8):
			var p := board[rank * 8 + file]
			if p == EMPTY:
				empty_run += 1
			else:
				if empty_run > 0:
					row_s += str(empty_run)
					empty_run = 0
				var l := piece_letter(piece_type(p))
				row_s += l if piece_color(p) == WHITE else l.to_lower()
		if empty_run > 0:
			row_s += str(empty_run)
		rows.append(row_s)

	var effective_ep := -1
	if ep_square != -1 and _has_legal_en_passant():
		effective_ep = ep_square

	return "%s|%d|%d|%d|%d" % ["/".join(rows), side_to_move, castling_rights, effective_ep, extra_move_sq]


func _has_legal_en_passant() -> bool:
	if ep_square == -1:
		return false
	var ep_r := ep_square >> 3
	var ep_f := ep_square & 7
	var pawn_r := ep_r - 1 if side_to_move == WHITE else ep_r + 1
	if pawn_r < 0 or pawn_r > 7:
		return false
	var my_pawn := side_to_move | PAWN
	for df: int in [-1, 1]:
		var pf: int = ep_f + df
		if pf < 0 or pf > 7:
			continue
		var from_sq: int = pawn_r * 8 + pf
		if board[from_sq] == my_pawn:
			var m := encode_move(from_sq, ep_square, 0, FLAG_CAPTURE | FLAG_EN_PASSANT)
			var mover := side_to_move
			var undo: Variant = make_move_fast(m)
			var ksq := white_king_sq if mover == WHITE else black_king_sq
			var legal := ksq >= 0 and not is_square_attacked(ksq, opponent(mover))
			unmake_move_fast(undo)
			if legal:
				return true
	return false


# --- Attack & Check Detection ---

func is_square_attacked(sq: int, by_color: int) -> bool:
	var r := sq >> 3
	var f := sq & 7

	# 1. Pawn attacks
	var pawn_r := r - 1 if by_color == WHITE else r + 1
	if pawn_r >= 0 and pawn_r <= 7:
		var attacker_pawn := by_color | PAWN
		if f > 0 and board[pawn_r * 8 + (f - 1)] == attacker_pawn:
			return true
		if f < 7 and board[pawn_r * 8 + (f + 1)] == attacker_pawn:
			return true

	# 2. Knight attacks (and Extended Queen knight-hop)
	var attacker_knight := by_color | KNIGHT
	var attacker_queen := by_color | QUEEN
	for off in KNIGHT_OFFSETS:
		var nr := r + off.x
		var nf := f + off.y
		if nr >= 0 and nr <= 7 and nf >= 0 and nf <= 7:
			var nsq := nr * 8 + nf
			var p := board[nsq]
			if p == attacker_knight:
				return true
			if has_custom_abilities and p == attacker_queen and (ability_masks[nsq] & AB_EXTRA_STEP) != 0:
				return true

	# 3. King attacks (and Extended Bishop orthogonal / Extended Rook diagonal 1-step)
	var attacker_king := by_color | KING
	var attacker_bishop := by_color | BISHOP
	var attacker_rook := by_color | ROOK
	for off in KING_OFFSETS:
		var kr := r + off.x
		var kf := f + off.y
		if kr >= 0 and kr <= 7 and kf >= 0 and kf <= 7:
			var ksq := kr * 8 + kf
			var p := board[ksq]
			if p == attacker_king:
				return true
			if has_custom_abilities and (ability_masks[ksq] & AB_EXTRA_STEP) != 0:
				if p == attacker_bishop and (off.x == 0 or off.y == 0):
					return true
				if p == attacker_rook and off.x != 0 and off.y != 0:
					return true

	# 4. Orthogonal sliders (Rook / Queen, plus Phantom through 1 friendly blocker)
	for d in ROOK_DIRS:
		var cr := r + d.x
		var cf := f + d.y
		var blockers := 0
		while cr >= 0 and cr <= 7 and cf >= 0 and cf <= 7:
			var csq := cr * 8 + cf
			var p := board[csq]
			if p != EMPTY:
				if blockers == 0:
					if p == attacker_rook or p == attacker_queen:
						return true
					if has_custom_abilities and (p & COLOR_MASK) == by_color:
						blockers = 1
					else:
						break
				else:
					if (p == attacker_rook or p == attacker_queen) and (ability_masks[csq] & AB_GHOST) != 0:
						return true
					break
			cr += d.x
			cf += d.y

	# 5. Diagonal sliders (Bishop / Queen, plus Phantom through 1 friendly blocker)
	for d in BISHOP_DIRS:
		var cr := r + d.x
		var cf := f + d.y
		var blockers := 0
		while cr >= 0 and cr <= 7 and cf >= 0 and cf <= 7:
			var csq := cr * 8 + cf
			var p := board[csq]
			if p != EMPTY:
				if blockers == 0:
					if p == attacker_bishop or p == attacker_queen:
						return true
					if has_custom_abilities and (p & COLOR_MASK) == by_color:
						blockers = 1
					else:
						break
				else:
					if (p == attacker_bishop or p == attacker_queen) and (ability_masks[csq] & AB_GHOST) != 0:
						return true
					break
			cr += d.x
			cf += d.y

	# 6. Extra custom ability attack patterns (only checked when custom abilities exist)
	if has_custom_abilities:
		# Extended Knight (3,1) / (1,3) leaps
		for off in EXT_KNIGHT_OFFSETS:
			var nr := r + off.x
			var nf := f + off.y
			if nr >= 0 and nr <= 7 and nf >= 0 and nf <= 7:
				var nsq := nr * 8 + nf
				if board[nsq] == attacker_knight and (ability_masks[nsq] & AB_EXTRA_STEP) != 0:
					return true
		# Ghost Knight (2,0) / (0,2) / (2,2) leaps
		for off in GHOST_KNIGHT_OFFSETS:
			var nr := r + off.x
			var nf := f + off.y
			if nr >= 0 and nr <= 7 and nf >= 0 and nf <= 7:
				var nsq := nr * 8 + nf
				if board[nsq] == attacker_knight and (ability_masks[nsq] & AB_GHOST) != 0:
					return true
		# Extended King 2-step attack (intermediate square must be empty)
		for d in QUEEN_DIRS:
			var mr := r + d.x
			var mf := f + d.y
			var kr := r + d.x * 2
			var kf := f + d.y * 2
			if kr >= 0 and kr <= 7 and kf >= 0 and kf <= 7:
				if board[mr * 8 + mf] == EMPTY:
					var ksq := kr * 8 + kf
					if board[ksq] == attacker_king and (ability_masks[ksq] & AB_EXTRA_STEP) != 0:
						return true

	return false


func is_in_check(color: int = -1) -> bool:
	var c := side_to_move if color == -1 else color
	var ksq := white_king_sq if c == WHITE else black_king_sq
	if ksq < 0:
		return false
	return is_square_attacked(ksq, opponent(c))


# --- Move Generation ---

func generate_legal_moves(captures_only: bool = false, include_special_actions: bool = false) -> PackedInt32Array:
	var pseudo := generate_pseudo_legal_moves(captures_only, include_special_actions)
	var legal := PackedInt32Array()
	var mover := side_to_move
	var enemy := opponent(mover)

	for i in range(pseudo.size()):
		var m := pseudo[i]
		var flags := move_flags(m)
		if (flags & FLAG_PASS_BONUS) != 0:
			var ksq_cur := white_king_sq if mover == WHITE else black_king_sq
			if ksq_cur >= 0 and not is_square_attacked(ksq_cur, enemy):
				legal.append(m)
			continue

		# King cannot capture an unshielded Vengeful piece (suicidal)
		if has_custom_abilities and (flags & FLAG_CAPTURE) != 0 and (flags & FLAG_DETONATE) == 0:
			var from_sq := move_from(m)
			var to_sq := move_to(m)
			if piece_type(board[from_sq]) == KING:
				if (ability_masks[to_sq] & AB_VENGEFUL) != 0 and (piece_state[to_sq] & STATE_SHIELD) == 0:
					continue

		var undo: Variant = make_move_fast(m)
		var enemy_king_sq := black_king_sq if mover == WHITE else white_king_sq
		var my_king_sq := white_king_sq if mover == WHITE else black_king_sq
		# Legal if we captured enemy king (possible on Swift 2nd move!) OR our own king is alive & not attacked
		if enemy_king_sq == -1 and my_king_sq >= 0:
			legal.append(m)
		elif my_king_sq >= 0 and not is_square_attacked(my_king_sq, enemy):
			legal.append(m)
		unmake_move_fast(undo)

	return legal


func generate_legal_moves_from(from_sq: int) -> PackedInt32Array:
	var all_legal := generate_legal_moves(false, false)
	var filtered := PackedInt32Array()
	for m in all_legal:
		if move_from(m) == from_sq and (move_flags(m) & (FLAG_DETONATE | FLAG_PASS_BONUS)) == 0:
			filtered.append(m)
	return filtered


func can_detonate_at(sq: int) -> bool:
	if not has_custom_abilities or status != GameStatus.ONGOING:
		return false
	if extra_move_sq != -1 and extra_move_sq != sq:
		return false
	if sq < 0 or sq >= 64:
		return false
	var p := board[sq]
	if p == EMPTY or piece_color(p) != side_to_move or piece_type(p) == KING:
		return false
	if (ability_masks[sq] & AB_EXPLOSIVE) == 0:
		return false
	var m := encode_move(sq, sq, 0, FLAG_DETONATE)
	var mover := side_to_move
	var undo: Variant = make_move_fast(m)
	var my_king_sq := white_king_sq if mover == WHITE else black_king_sq
	var ok := my_king_sq >= 0 and not is_square_attacked(my_king_sq, opponent(mover))
	unmake_move_fast(undo)
	return ok


func generate_pseudo_legal_moves(captures_only: bool = false, include_special_actions: bool = false) -> PackedInt32Array:
	var moves := PackedInt32Array()
	var us := side_to_move
	var them := opponent(us)

	if extra_move_sq != -1:
		if include_special_actions and not captures_only:
			moves.append(encode_move(extra_move_sq, extra_move_sq, 0, FLAG_PASS_BONUS))
		_gen_piece_moves_at(extra_move_sq, us, them, captures_only, include_special_actions, moves)
		return moves

	for sq in range(64):
		var p := board[sq]
		if p == EMPTY or (p & COLOR_MASK) != us:
			continue
		_gen_piece_moves_at(sq, us, them, captures_only, include_special_actions, moves)

	return moves


func _gen_piece_moves_at(sq: int, us: int, them: int, captures_only: bool, include_special_actions: bool, moves: PackedInt32Array) -> void:
	var p := board[sq]
	if p == EMPTY or (p & COLOR_MASK) != us:
		return
	var ptype := p & TYPE_MASK
	var ab := ability_masks[sq] if has_custom_abilities else AB_NONE
	var r := sq >> 3
	var f := sq & 7

	# Manual Detonate option (for AI / special queries)
	if include_special_actions and (ab & AB_EXPLOSIVE) != 0 and ptype != KING:
		# Only consider detonating if at least 1 enemy non-king piece is adjacent
		var has_adj_enemy := false
		for off in KING_OFFSETS:
			var nr := r + off.x
			var nf := f + off.y
			if nr >= 0 and nr <= 7 and nf >= 0 and nf <= 7:
				var ap := board[nr * 8 + nf]
				if ap != EMPTY and (ap & COLOR_MASK) == them and (ap & TYPE_MASK) != KING:
					has_adj_enemy = true
					break
		if has_adj_enemy:
			moves.append(encode_move(sq, sq, 0, FLAG_DETONATE))

	match ptype:
		PAWN:
			_gen_pawn_moves(sq, r, f, us, them, ab, captures_only, moves)
		KNIGHT:
			_gen_leap_moves(sq, r, f, them, KNIGHT_OFFSETS, captures_only, moves)
			if (ab & AB_EXTRA_STEP) != 0:
				_gen_leap_moves(sq, r, f, them, EXT_KNIGHT_OFFSETS, captures_only, moves)
			if (ab & AB_GHOST) != 0:
				_gen_leap_moves(sq, r, f, them, GHOST_KNIGHT_OFFSETS, captures_only, moves)
		BISHOP:
			_gen_slider_moves(sq, r, f, us, them, BISHOP_DIRS, (ab & AB_GHOST) != 0, captures_only, moves)
			if (ab & AB_EXTRA_STEP) != 0:
				_gen_leap_moves(sq, r, f, them, ROOK_DIRS, captures_only, moves)
		ROOK:
			_gen_slider_moves(sq, r, f, us, them, ROOK_DIRS, (ab & AB_GHOST) != 0, captures_only, moves)
			if (ab & AB_EXTRA_STEP) != 0:
				_gen_leap_moves(sq, r, f, them, BISHOP_DIRS, captures_only, moves)
		QUEEN:
			_gen_slider_moves(sq, r, f, us, them, QUEEN_DIRS, (ab & AB_GHOST) != 0, captures_only, moves)
			if (ab & AB_EXTRA_STEP) != 0:
				_gen_leap_moves(sq, r, f, them, KNIGHT_OFFSETS, captures_only, moves)
		KING:
			_gen_leap_moves(sq, r, f, them, KING_OFFSETS, captures_only, moves)
			if (ab & AB_EXTRA_STEP) != 0:
				for d in QUEEN_DIRS:
					var mr := r + d.x
					var mf := f + d.y
					var nr := r + d.x * 2
					var nf := f + d.y * 2
					if nr < 0 or nr > 7 or nf < 0 or nf > 7:
						continue
					if board[mr * 8 + mf] != EMPTY:
						continue
					var tsq := nr * 8 + nf
					var tp := board[tsq]
					if tp == EMPTY:
						if not captures_only:
							moves.append(encode_move(sq, tsq))
					elif (tp & COLOR_MASK) == them:
						moves.append(encode_move(sq, tsq, 0, FLAG_CAPTURE))
			if not captures_only and extra_move_sq == -1:
				_gen_castling_moves(us, them, moves)


func _gen_leap_moves(sq: int, r: int, f: int, them: int, offsets: Array[Vector2i], captures_only: bool, moves: PackedInt32Array) -> void:
	for off in offsets:
		var nr := r + off.x
		var nf := f + off.y
		if nr < 0 or nr > 7 or nf < 0 or nf > 7:
			continue
		var tsq := nr * 8 + nf
		var tp := board[tsq]
		if tp == EMPTY:
			if not captures_only:
				moves.append(encode_move(sq, tsq))
		elif (tp & COLOR_MASK) == them:
			moves.append(encode_move(sq, tsq, 0, FLAG_CAPTURE))


func _gen_pawn_moves(sq: int, r: int, f: int, us: int, them: int, ab: int, captures_only: bool, moves: PackedInt32Array) -> void:
	var dir := 1 if us == WHITE else -1
	var start_rank := 1 if us == WHITE else 6
	var promo_rank := 7 if us == WHITE else 0
	var nr := r + dir

	if nr < 0 or nr > 7:
		return

	var fwd_sq := nr * 8 + f
	var is_ext := (ab & AB_EXTRA_STEP) != 0
	var is_ghost := (ab & AB_GHOST) != 0

	# 1-step forward push
	if board[fwd_sq] == EMPTY:
		if nr == promo_rank:
			moves.append(encode_move(sq, fwd_sq, QUEEN))
			moves.append(encode_move(sq, fwd_sq, ROOK))
			moves.append(encode_move(sq, fwd_sq, BISHOP))
			moves.append(encode_move(sq, fwd_sq, KNIGHT))
		elif not captures_only:
			moves.append(encode_move(sq, fwd_sq))
			# 2-step push (standard from start rank, OR anytime with Extended!)
			var r2 := r + 2 * dir
			if (r == start_rank or is_ext) and r2 >= 0 and r2 <= 7:
				var sq2 := r2 * 8 + f
				if board[sq2] == EMPTY:
					if r2 == promo_rank:
						moves.append(encode_move(sq, sq2, QUEEN))
						moves.append(encode_move(sq, sq2, ROOK))
						moves.append(encode_move(sq, sq2, BISHOP))
						moves.append(encode_move(sq, sq2, KNIGHT))
					else:
						var dbl_flag := FLAG_DOUBLE_PAWN if r == start_rank else FLAG_NONE
						moves.append(encode_move(sq, sq2, 0, dbl_flag))
						# 3-step push from start rank with Extended!
						var r3 := r + 3 * dir
						if is_ext and r == start_rank and r3 >= 0 and r3 <= 7:
							var sq3 := r3 * 8 + f
							if board[sq3] == EMPTY:
								moves.append(encode_move(sq, sq3))
	elif is_ghost and (board[fwd_sq] & COLOR_MASK) == us and not captures_only:
		# Phantom Pawn can leap over 1 friendly piece directly ahead
		var r2 := r + 2 * dir
		if r2 >= 0 and r2 <= 7:
			var sq2 := r2 * 8 + f
			if board[sq2] == EMPTY:
				if r2 == promo_rank:
					moves.append(encode_move(sq, sq2, QUEEN))
					moves.append(encode_move(sq, sq2, ROOK))
					moves.append(encode_move(sq, sq2, BISHOP))
					moves.append(encode_move(sq, sq2, KNIGHT))
				else:
					moves.append(encode_move(sq, sq2))

	# Diagonal captures & en passant
	for df: int in [-1, 1]:
		var nf: int = f + df
		if nf < 0 or nf > 7:
			continue
		var tsq: int = nr * 8 + nf
		var tp := board[tsq]
		if tp != EMPTY and (tp & COLOR_MASK) == them:
			if nr == promo_rank:
				moves.append(encode_move(sq, tsq, QUEEN, FLAG_CAPTURE))
				moves.append(encode_move(sq, tsq, ROOK, FLAG_CAPTURE))
				moves.append(encode_move(sq, tsq, BISHOP, FLAG_CAPTURE))
				moves.append(encode_move(sq, tsq, KNIGHT, FLAG_CAPTURE))
			else:
				moves.append(encode_move(sq, tsq, 0, FLAG_CAPTURE))
		elif tsq == ep_square:
			moves.append(encode_move(sq, tsq, 0, FLAG_CAPTURE | FLAG_EN_PASSANT))


func _gen_slider_moves(sq: int, r: int, f: int, us: int, them: int, dirs: Array[Vector2i], is_ghost: bool, captures_only: bool, moves: PackedInt32Array) -> void:
	for d in dirs:
		var cr := r + d.x
		var cf := f + d.y
		var passed_friendly := false
		while cr >= 0 and cr <= 7 and cf >= 0 and cf <= 7:
			var tsq := cr * 8 + cf
			var tp := board[tsq]
			if tp == EMPTY:
				if not captures_only:
					moves.append(encode_move(sq, tsq))
			else:
				if (tp & COLOR_MASK) == them:
					moves.append(encode_move(sq, tsq, 0, FLAG_CAPTURE))
					break
				elif is_ghost and not passed_friendly:
					passed_friendly = true
				else:
					break
			cr += d.x
			cf += d.y


func _gen_castling_moves(us: int, them: int, moves: PackedInt32Array) -> void:
	if us == WHITE:
		if white_king_sq != 4 or is_square_attacked(4, them):
			return
		if (castling_rights & CASTLE_WK) != 0 and board[7] == (WHITE | ROOK):
			if board[5] == EMPTY and board[6] == EMPTY:
				if not is_square_attacked(5, them) and not is_square_attacked(6, them):
					moves.append(encode_move(4, 6, 0, FLAG_CASTLE_K))
		if (castling_rights & CASTLE_WQ) != 0 and board[0] == (WHITE | ROOK):
			if board[1] == EMPTY and board[2] == EMPTY and board[3] == EMPTY:
				if not is_square_attacked(3, them) and not is_square_attacked(2, them):
					moves.append(encode_move(4, 2, 0, FLAG_CASTLE_Q))
	else:
		if black_king_sq != 60 or is_square_attacked(60, them):
			return
		if (castling_rights & CASTLE_BK) != 0 and board[63] == (BLACK | ROOK):
			if board[61] == EMPTY and board[62] == EMPTY:
				if not is_square_attacked(61, them) and not is_square_attacked(62, them):
					moves.append(encode_move(60, 62, 0, FLAG_CASTLE_K))
		if (castling_rights & CASTLE_BQ) != 0 and board[56] == (BLACK | ROOK):
			if board[57] == EMPTY and board[58] == EMPTY and board[59] == EMPTY:
				if not is_square_attacked(59, them) and not is_square_attacked(58, them):
					moves.append(encode_move(60, 58, 0, FLAG_CASTLE_Q))


# --- Fast Make / Unmake (Standard fast path + Roguelike snapshot undo) ---

func make_move_fast(m: int, track_events: bool = false) -> Variant:
	if not has_custom_abilities:
		return _make_standard_fast(m)
	return _make_custom_fast(m, track_events)


func unmake_move_fast(undo: Variant) -> void:
	if undo is PackedInt32Array:
		_unmake_standard_fast(undo)
	else:
		_unmake_custom_fast(undo)


func _make_standard_fast(m: int) -> PackedInt32Array:
	var from_sq := m & 63
	var to_sq := (m >> 6) & 63
	var promo := (m >> 12) & 7
	var flags := (m >> 15) & 127

	var moved_piece := board[from_sq]
	var captured := board[to_sq]

	var undo := PackedInt32Array([
		m, moved_piece, captured, castling_rights, ep_square, halfmove_clock, fullmove_number
	])

	var us := side_to_move
	var ptype := moved_piece & TYPE_MASK

	board[from_sq] = EMPTY
	board[to_sq] = (us | promo) if promo != 0 else moved_piece

	if (flags & FLAG_EN_PASSANT) != 0:
		var cap_sq := (from_sq & 56) | (to_sq & 7)
		undo[2] = board[cap_sq]
		board[cap_sq] = EMPTY

	if (flags & FLAG_CASTLE_K) != 0:
		if us == WHITE:
			board[7] = EMPTY
			board[5] = WHITE | ROOK
		else:
			board[63] = EMPTY
			board[61] = BLACK | ROOK
	elif (flags & FLAG_CASTLE_Q) != 0:
		if us == WHITE:
			board[0] = EMPTY
			board[3] = WHITE | ROOK
		else:
			board[56] = EMPTY
			board[59] = BLACK | ROOK

	if ptype == KING:
		if us == WHITE:
			white_king_sq = to_sq
		else:
			black_king_sq = to_sq

	if castling_rights != 0:
		if from_sq == 4 or to_sq == 4: castling_rights &= ~(CASTLE_WK | CASTLE_WQ)
		if from_sq == 60 or to_sq == 60: castling_rights &= ~(CASTLE_BK | CASTLE_BQ)
		if from_sq == 0 or to_sq == 0: castling_rights &= ~CASTLE_WQ
		if from_sq == 7 or to_sq == 7: castling_rights &= ~CASTLE_WK
		if from_sq == 56 or to_sq == 56: castling_rights &= ~CASTLE_BQ
		if from_sq == 63 or to_sq == 63: castling_rights &= ~CASTLE_BK

	ep_square = ((from_sq + to_sq) >> 1) if (flags & FLAG_DOUBLE_PAWN) != 0 else -1

	if ptype == PAWN or (flags & FLAG_CAPTURE) != 0:
		halfmove_clock = 0
	else:
		halfmove_clock += 1

	if us == BLACK:
		fullmove_number += 1

	side_to_move = opponent(us)
	return undo


func _unmake_standard_fast(undo: PackedInt32Array) -> void:
	var m := undo[0]
	var moved_piece := undo[1]
	var captured := undo[2]
	castling_rights = undo[3]
	ep_square = undo[4]
	halfmove_clock = undo[5]
	fullmove_number = undo[6]

	side_to_move = opponent(side_to_move)
	var us := side_to_move

	var from_sq := m & 63
	var to_sq := (m >> 6) & 63
	var flags := (m >> 15) & 127

	board[from_sq] = moved_piece

	if (flags & FLAG_EN_PASSANT) != 0:
		board[to_sq] = EMPTY
		var cap_sq := (from_sq & 56) | (to_sq & 7)
		board[cap_sq] = captured
	else:
		board[to_sq] = captured

	if (flags & FLAG_CASTLE_K) != 0:
		if us == WHITE:
			board[5] = EMPTY
			board[7] = WHITE | ROOK
		else:
			board[61] = EMPTY
			board[63] = BLACK | ROOK
	elif (flags & FLAG_CASTLE_Q) != 0:
		if us == WHITE:
			board[3] = EMPTY
			board[0] = WHITE | ROOK
		else:
			board[59] = EMPTY
			board[56] = BLACK | ROOK

	if (moved_piece & TYPE_MASK) == KING:
		if us == WHITE:
			white_king_sq = from_sq
		else:
			black_king_sq = from_sq


func _find_phoenix_respawn_sq(color: int) -> int:
	var ranks: PackedInt32Array = PackedInt32Array([0, 1]) if color == WHITE else PackedInt32Array([7, 6])
	for r: int in ranks:
		for f: int in [3, 4, 2, 5, 1, 6, 0, 7]:
			var sq: int = r * 8 + f
			if board[sq] == EMPTY:
				return sq
	return -1


func _clear_square_meta(sq: int) -> void:
	board[sq] = EMPTY
	ability_masks[sq] = AB_NONE
	piece_state[sq] = STATE_NONE
	piece_rarity[sq] = 0
	piece_origin_sq[sq] = -1


func _move_square_meta(from_sq: int, to_sq: int) -> void:
	board[to_sq] = board[from_sq]
	ability_masks[to_sq] = ability_masks[from_sq]
	piece_state[to_sq] = piece_state[from_sq]
	piece_rarity[to_sq] = piece_rarity[from_sq]
	piece_origin_sq[to_sq] = piece_origin_sq[from_sq]
	_clear_square_meta(from_sq)


func _destroy_piece_at(sq: int, killer_color: int, track_events: bool, killed_list: Array[int]) -> bool:
	var p := board[sq]
	if p == EMPTY:
		return false
	var pt := p & TYPE_MASK
	var col := p & COLOR_MASK

	# Armored shield absorbs destruction
	if (piece_state[sq] & STATE_SHIELD) != 0 and pt != KING:
		piece_state[sq] &= ~STATE_SHIELD
		if track_events:
			last_events.append("ARMORED! %s's shield shattered!" % piece_name(pt))
		return false

	# Immortal Phoenix respawns once on home rank
	if (piece_state[sq] & STATE_PHOENIX) != 0 and pt != KING:
		var respawn := _find_phoenix_respawn_sq(col)
		if respawn != -1:
			var orig_sq := piece_origin_sq[sq]
			board[respawn] = p
			ability_masks[respawn] = ability_masks[sq]
			piece_state[respawn] = piece_state[sq] & ~STATE_PHOENIX
			piece_rarity[respawn] = piece_rarity[sq]
			piece_origin_sq[respawn] = orig_sq
			_clear_square_meta(sq)
			if track_events:
				last_events.append("IMMORTAL! %s respawned on %s!" % [piece_name(pt), sq_to_algebraic(respawn)])
				if col == WHITE:
					match_stats["phoenix_triggers"] += 1
			return true

	# Piece is destroyed
	if pt == KING:
		if col == WHITE:
			white_king_sq = -1
		else:
			black_king_sq = -1
	_clear_square_meta(sq)
	if col != killer_color:
		killed_list.append(p)
	return true


func _make_custom_fast(m: int, track_events: bool) -> Dictionary:
	var undo := {
		"move": m,
		"board": board.duplicate(),
		"ability_masks": ability_masks.duplicate(),
		"piece_state": piece_state.duplicate(),
		"piece_rarity": piece_rarity.duplicate(),
		"piece_origin_sq": piece_origin_sq.duplicate(),
		"side_to_move": side_to_move,
		"castling_rights": castling_rights,
		"ep_square": ep_square,
		"halfmove_clock": halfmove_clock,
		"fullmove_number": fullmove_number,
		"white_king_sq": white_king_sq,
		"black_king_sq": black_king_sq,
		"extra_move_sq": extra_move_sq,
		"killed_enemies": [] as Array[int],
		"killed_friendlies": [] as Array[int],
		"shield_blocked": false,
		"prev_stats": match_stats.duplicate() if track_events else {},
	}

	if track_events:
		last_events.clear()
		last_explosion_squares.clear()

	var from_sq := m & 63
	var to_sq := (m >> 6) & 63
	var promo := (m >> 12) & 7
	var flags := (m >> 15) & 127
	var us := side_to_move
	var them := opponent(us)
	var was_bonus_move := (extra_move_sq != -1)

	# Pass bonus move action (end Swift turn early)
	if (flags & FLAG_PASS_BONUS) != 0:
		extra_move_sq = -1
		if us == BLACK:
			fullmove_number += 1
		side_to_move = them
		return undo

	# Manual Detonate action (Volatile self-destruct 3x3 blast)
	if (flags & FLAG_DETONATE) != 0:
		var r := from_sq >> 3
		var f := from_sq & 7
		var self_p := board[from_sq]
		_clear_square_meta(from_sq)
		var boom_kills := 0
		if track_events:
			last_explosion_squares.append(from_sq)
		for off in KING_OFFSETS:
			var nr := r + off.x
			var nf := f + off.y
			if nr < 0 or nr > 7 or nf < 0 or nf > 7:
				continue
			var nsq := nr * 8 + nf
			if track_events:
				last_explosion_squares.append(nsq)
			var tp := board[nsq]
			if tp != EMPTY and (tp & TYPE_MASK) != KING:
				var before_col := tp & COLOR_MASK
				var killed_arr: Array[int] = undo["killed_enemies"]
				if before_col != them:
					killed_arr = undo["killed_friendlies"]
				if _destroy_piece_at(nsq, us, track_events, killed_arr) and before_col == them:
					boom_kills += 1
		if track_events:
			last_events.append("BOOM! %s detonated (%d enemy hit)!" % [piece_name(piece_type(self_p)), boom_kills])
			if us == WHITE:
				match_stats["explosion_kills"] += boom_kills
		extra_move_sq = -1
		ep_square = -1
		halfmove_clock = 0
		if us == BLACK:
			fullmove_number += 1
		side_to_move = them
		return undo

	var moved_piece := board[from_sq]
	var ptype := moved_piece & TYPE_MASK
	var mover_ab := ability_masks[from_sq]
	var mover_st := piece_state[from_sq]
	var mover_rar := piece_rarity[from_sq]
	var mover_orig := piece_origin_sq[from_sq]

	# Track Overclocked first move bonus for White
	if track_events and us == WHITE and (mover_st & STATE_MOVED_ONCE) == 0:
		if (mover_ab & (AB_DOUBLE_MOVE | AB_EXTRA_STEP)) != 0:
			match_stats["overclock_triggers"] += 1
	piece_state[from_sq] = mover_st | STATE_MOVED_ONCE
	mover_st = piece_state[from_sq]

	var is_capture := (flags & FLAG_CAPTURE) != 0
	var cap_sq := ((from_sq & 56) | (to_sq & 7)) if (flags & FLAG_EN_PASSANT) != 0 else to_sq
	var target_piece := board[cap_sq] if is_capture else EMPTY
	var target_ab := ability_masks[cap_sq] if is_capture else AB_NONE
	var target_st := piece_state[cap_sq] if is_capture else STATE_NONE
	var target_orig := piece_origin_sq[cap_sq] if is_capture else -1
	var target_pt := target_piece & TYPE_MASK

	# 1. Check Armored Shield on Defender!
	if is_capture and target_piece != EMPTY and (target_st & STATE_SHIELD) != 0 and target_pt != KING:
		piece_state[cap_sq] &= ~STATE_SHIELD
		undo["shield_blocked"] = true
		if track_events:
			last_events.append("SHIELD BROKEN! %s blocked the capture!" % piece_name(target_pt))
		extra_move_sq = -1
		ep_square = -1
		halfmove_clock = 0
		if us == BLACK:
			fullmove_number += 1
		side_to_move = them
		return undo

	# 2. Resolve capture of defender (including Phoenix respawn on defender)
	var capture_succeeded := false
	if is_capture and target_piece != EMPTY:
		capture_succeeded = true
		if (target_st & STATE_PHOENIX) != 0 and target_pt != KING:
			var rsq := _find_phoenix_respawn_sq(them)
			if rsq != -1:
				board[rsq] = target_piece
				ability_masks[rsq] = target_ab
				piece_state[rsq] = target_st & ~STATE_PHOENIX
				piece_rarity[rsq] = piece_rarity[cap_sq]
				piece_origin_sq[rsq] = target_orig
				_clear_square_meta(cap_sq)
				if track_events:
					last_events.append("IMMORTAL! Enemy %s respawned on %s!" % [piece_name(target_pt), sq_to_algebraic(rsq)])
					if them == WHITE:
						match_stats["phoenix_triggers"] += 1
			else:
				_clear_square_meta(cap_sq)
				undo["killed_enemies"].append(target_piece)
		else:
			if target_pt == KING:
				if them == WHITE:
					white_king_sq = -1
				else:
					black_king_sq = -1
			_clear_square_meta(cap_sq)
			undo["killed_enemies"].append(target_piece)

		# Midas gold bonus
		if track_events and us == WHITE and (mover_ab & AB_MIDAS) != 0:
			match_stats["midas_gold"] += 4
			last_events.append("+$4 GILDED CAPTURE!")

	# 3. Move attacker to destination
	_clear_square_meta(from_sq)
	board[to_sq] = (us | promo) if promo != 0 else moved_piece
	ability_masks[to_sq] = mover_ab
	piece_state[to_sq] = mover_st
	piece_rarity[to_sq] = mover_rar
	piece_origin_sq[to_sq] = mover_orig

	# Castling rook movement
	if (flags & FLAG_CASTLE_K) != 0:
		if us == WHITE:
			_move_square_meta(7, 5)
		else:
			_move_square_meta(63, 61)
	elif (flags & FLAG_CASTLE_Q) != 0:
		if us == WHITE:
			_move_square_meta(0, 3)
		else:
			_move_square_meta(56, 59)

	# Update king square tracker
	if ptype == KING:
		if us == WHITE:
			white_king_sq = to_sq
		else:
			black_king_sq = to_sq

	# 4. Explosive 3x3 blast on capture!
	if capture_succeeded and (mover_ab & AB_EXPLOSIVE) != 0:
		var tr := to_sq >> 3
		var tf := to_sq & 7
		var boom_kills := 0
		if track_events:
			last_explosion_squares.append(to_sq)
		for off in KING_OFFSETS:
			var nr := tr + off.x
			var nf := tf + off.y
			if nr < 0 or nr > 7 or nf < 0 or nf > 7:
				continue
			var nsq := nr * 8 + nf
			if track_events:
				last_explosion_squares.append(nsq)
			var ap := board[nsq]
			if ap != EMPTY and (ap & TYPE_MASK) != KING:
				var before_col := ap & COLOR_MASK
				var killed_arr: Array[int] = undo["killed_enemies"]
				if before_col != them:
					killed_arr = undo["killed_friendlies"]
				if _destroy_piece_at(nsq, us, track_events, killed_arr) and before_col == them:
					boom_kills += 1
		if track_events and boom_kills > 0:
			last_events.append("VOLATILE BLAST! Destroyed %d nearby!" % boom_kills)
			if us == WHITE:
				match_stats["explosion_kills"] += boom_kills

	# 5. Vengeful retaliation from captured defender!
	var mover_survived := true
	if capture_succeeded and (target_ab & AB_VENGEFUL) != 0 and ptype != KING:
		if _destroy_piece_at(to_sq, them, track_events, undo["killed_friendlies"]):
			mover_survived = false
			if track_events:
				last_events.append("VENGEFUL! %s dragged down its attacker!" % piece_name(target_pt))
				if them == WHITE:
					match_stats["vengeful_triggers"] += 1

	# Update castling rights
	if castling_rights != 0:
		if from_sq == 4 or to_sq == 4: castling_rights &= ~(CASTLE_WK | CASTLE_WQ)
		if from_sq == 60 or to_sq == 60: castling_rights &= ~(CASTLE_BK | CASTLE_BQ)
		if from_sq == 0 or to_sq == 0: castling_rights &= ~CASTLE_WQ
		if from_sq == 7 or to_sq == 7: castling_rights &= ~CASTLE_WK
		if from_sq == 56 or to_sq == 56: castling_rights &= ~CASTLE_BQ
		if from_sq == 63 or to_sq == 63: castling_rights &= ~CASTLE_BK

	ep_square = ((from_sq + to_sq) >> 1) if (flags & FLAG_DOUBLE_PAWN) != 0 else -1

	if ptype == PAWN or is_capture:
		halfmove_clock = 0
	else:
		halfmove_clock += 1

	# 6. Swift Double-Move turn continuation!
	var enemy_king_alive := (black_king_sq != -1) if us == WHITE else (white_king_sq != -1)
	if mover_survived and enemy_king_alive and not was_bonus_move and (mover_ab & AB_DOUBLE_MOVE) != 0:
		extra_move_sq = to_sq
		# Keep side_to_move == us for the bonus action!
	else:
		extra_move_sq = -1
		if us == BLACK:
			fullmove_number += 1
		side_to_move = them

	return undo


func _unmake_custom_fast(undo: Dictionary) -> void:
	board = undo["board"]
	ability_masks = undo["ability_masks"]
	piece_state = undo["piece_state"]
	piece_rarity = undo["piece_rarity"]
	piece_origin_sq = undo["piece_origin_sq"]
	side_to_move = undo["side_to_move"]
	castling_rights = undo["castling_rights"]
	ep_square = undo["ep_square"]
	halfmove_clock = undo["halfmove_clock"]
	fullmove_number = undo["fullmove_number"]
	white_king_sq = undo["white_king_sq"]
	black_king_sq = undo["black_king_sq"]
	extra_move_sq = undo["extra_move_sq"]
	if not undo["prev_stats"].is_empty():
		match_stats = undo["prev_stats"]


# --- High-Level Game Move Execution, SAN, Undo & End-State Detection ---

func play_detonate(sq: int) -> Dictionary:
	if not can_detonate_at(sq):
		return {}
	return play_move(encode_move(sq, sq, 0, FLAG_DETONATE))


func skip_extra_move() -> Dictionary:
	if extra_move_sq == -1 or status != GameStatus.ONGOING:
		return {}
	return play_move(encode_move(extra_move_sq, extra_move_sq, 0, FLAG_PASS_BONUS))


func play_move(m: int) -> Dictionary:
	if status != GameStatus.ONGOING:
		return {}

	var legal_moves := generate_legal_moves(false, true)
	if not legal_moves.has(m):
		return {}

	var mover := side_to_move
	var flags := move_flags(m)
	var was_bonus := (extra_move_sq != -1)
	var san_base := _format_san_base(m, legal_moves)

	var prev_cap_w := captured_by_white.duplicate()
	var prev_cap_b := captured_by_black.duplicate()
	var prev_move_num := fullmove_number

	var undo = make_move_fast(m, true)

	# Record captures & telemetry
	if undo is PackedInt32Array:
		var captured: int = undo[2]
		if captured != EMPTY:
			var cap_pt := piece_type(captured)
			if mover == WHITE:
				captured_by_white.append(cap_pt)
				match_stats["white_captures"] += 1
				if cap_pt != PAWN:
					match_stats["major_minor_captures"] += 1
			else:
				captured_by_black.append(cap_pt)
	else:
		var ke: Array[int] = undo["killed_enemies"]
		var kf: Array[int] = undo["killed_friendlies"]
		for p in ke:
			var pt := piece_type(p)
			if mover == WHITE:
				captured_by_white.append(pt)
				match_stats["white_captures"] += 1
				if pt != PAWN:
					match_stats["major_minor_captures"] += 1
			else:
				captured_by_black.append(pt)
		for p in kf:
			var pt := piece_type(p)
			if mover == WHITE:
				captured_by_black.append(pt)
			else:
				captured_by_white.append(pt)

	# If Swift bonus move was activated, verify the piece actually has a legal 2nd move;
	# if not, auto-pass so the player is never stuck!
	if extra_move_sq != -1:
		var bonus_moves := generate_legal_moves_from(extra_move_sq)
		var can_boom := can_detonate_at(extra_move_sq)
		if bonus_moves.is_empty() and not can_boom:
			extra_move_sq = -1
			if mover == BLACK:
				fullmove_number += 1
			side_to_move = opponent(mover)

	# Count full turns completed by White (for Speed Bonus payout!)
	if mover == WHITE and not was_bonus:
		match_stats["white_turns"] += 1

	var pos_key := get_position_key()
	position_counts[pos_key] = position_counts.get(pos_key, 0) + 1

	_update_game_status()

	var gave_check := (side_to_move != mover) and is_in_check(side_to_move)
	if gave_check and mover == WHITE:
		match_stats["checks_by_white"] += 1

	var san := san_base
	if status == GameStatus.CHECKMATE:
		san += "#"
	elif gave_check:
		san += "+"

	var entry := {
		"move": m,
		"undo": undo,
		"mover": mover,
		"san": san,
		"pos_key": pos_key,
		"prev_cap_w": prev_cap_w,
		"prev_cap_b": prev_cap_b,
		"is_check": gave_check,
		"move_number": prev_move_num,
		"events": last_events.duplicate(),
		"explosion_squares": last_explosion_squares.duplicate(),
		"shield_blocked": (undo is Dictionary and undo.get("shield_blocked", false)),
		"flags": flags,
	}
	history.append(entry)
	return entry


func undo_last_move() -> bool:
	if history.is_empty():
		return false

	var entry: Dictionary = history.pop_back()
	var pos_key: String = entry["pos_key"]
	var cnt: int = position_counts.get(pos_key, 0)
	if cnt <= 1:
		position_counts.erase(pos_key)
	else:
		position_counts[pos_key] = cnt - 1

	captured_by_white = entry["prev_cap_w"]
	captured_by_black = entry["prev_cap_b"]
	unmake_move_fast(entry["undo"])
	status = GameStatus.ONGOING
	winner = 0
	last_events.clear()
	last_explosion_squares.clear()
	return true


func resign(color: int) -> void:
	if status != GameStatus.ONGOING:
		return
	if color == WHITE:
		status = GameStatus.RESIGNED_WHITE
		winner = BLACK
	else:
		status = GameStatus.RESIGNED_BLACK
		winner = WHITE


func flag_timeout(color: int) -> void:
	if status != GameStatus.ONGOING:
		return
	if color == WHITE:
		status = GameStatus.TIMEOUT_WHITE
		winner = BLACK
	else:
		status = GameStatus.TIMEOUT_BLACK
		winner = WHITE


func agree_draw() -> void:
	if status != GameStatus.ONGOING:
		return
	status = GameStatus.DRAW_AGREED
	winner = 0


func _format_san_base(m: int, legal_moves: PackedInt32Array) -> String:
	var flags := move_flags(m)
	if (flags & FLAG_PASS_BONUS) != 0:
		return "(End)"
	if (flags & FLAG_DETONATE) != 0:
		return "BOOM@" + sq_to_algebraic(move_from(m))
	if (flags & FLAG_CASTLE_K) != 0:
		return "O-O"
	if (flags & FLAG_CASTLE_Q) != 0:
		return "O-O-O"

	var from_sq := move_from(m)
	var to_sq := move_to(m)
	var promo := move_promo(m)
	var p := board[from_sq]
	var ptype := piece_type(p)
	var is_cap := (flags & FLAG_CAPTURE) != 0

	var s := ""
	if ptype == PAWN:
		if is_cap:
			s += FILES[sq_file(from_sq)] + "x"
		s += sq_to_algebraic(to_sq)
		if promo != 0:
			s += "=" + piece_letter(promo)
	else:
		s += piece_letter(ptype)
		var same_target: Array[int] = []
		for om in legal_moves:
			if om == m or (move_flags(om) & (FLAG_DETONATE | FLAG_PASS_BONUS)) != 0:
				continue
			if move_to(om) == to_sq and board[move_from(om)] == p:
				same_target.append(move_from(om))
		if not same_target.is_empty():
			var from_f := sq_file(from_sq)
			var from_r := sq_rank(from_sq)
			var file_conflict := false
			var rank_conflict := false
			for osq in same_target:
				if sq_file(osq) == from_f:
					file_conflict = true
				if sq_rank(osq) == from_r:
					rank_conflict = true
			if not file_conflict:
				s += FILES[from_f]
			elif not rank_conflict:
				s += str(from_r + 1)
			else:
				s += FILES[from_f] + str(from_r + 1)
		if is_cap:
			s += "x"
		s += sq_to_algebraic(to_sq)

	return s


func _update_game_status() -> void:
	# Instant win if a King was directly captured (e.g., via Swift double-move!)
	if black_king_sq == -1:
		status = GameStatus.CHECKMATE
		winner = WHITE
		return
	if white_king_sq == -1:
		status = GameStatus.CHECKMATE
		winner = BLACK
		return

	# If a Swift piece is mid-bonus-move, game is still ongoing
	if extra_move_sq != -1:
		status = GameStatus.ONGOING
		winner = 0
		return

	var legal := generate_legal_moves()
	if legal.is_empty():
		if is_in_check(side_to_move):
			status = GameStatus.CHECKMATE
			winner = opponent(side_to_move)
		else:
			status = GameStatus.STALEMATE
			winner = 0
		return

	if not has_custom_abilities and is_insufficient_material():
		status = GameStatus.DRAW_INSUFFICIENT
		winner = 0
		return

	if halfmove_clock >= 100:
		status = GameStatus.DRAW_FIFTY_MOVE
		winner = 0
		return

	var key := get_position_key()
	if position_counts.get(key, 0) >= 3:
		status = GameStatus.DRAW_THREEFOLD
		winner = 0
		return

	status = GameStatus.ONGOING
	winner = 0


func is_insufficient_material() -> bool:
	var w_minors: Array[Vector2i] = []
	var b_minors: Array[Vector2i] = []

	for sq in range(64):
		var p := board[sq]
		if p == EMPTY:
			continue
		var ptype := piece_type(p)
		if ptype == KING:
			continue
		if ptype == PAWN or ptype == ROOK or ptype == QUEEN:
			return false
		var sq_col := ((sq >> 3) + (sq & 7)) & 1
		if piece_color(p) == WHITE:
			w_minors.append(Vector2i(ptype, sq_col))
		else:
			b_minors.append(Vector2i(ptype, sq_col))

	var total := w_minors.size() + b_minors.size()
	if total == 0:
		return true
	if total == 1:
		return true
	if total == 2 and w_minors.size() == 1 and b_minors.size() == 1:
		if w_minors[0].x == BISHOP and b_minors[0].x == BISHOP and w_minors[0].y == b_minors[0].y:
			return true
	return false


func get_material_balance() -> int:
	var score := 0
	for sq in range(64):
		var p := board[sq]
		if p == EMPTY:
			continue
		var v := piece_value(piece_type(p))
		score += v if piece_color(p) == WHITE else -v
	return score


func get_status_text() -> String:
	match status:
		GameStatus.ONGOING:
			var side_name := "White" if side_to_move == WHITE else "Black"
			if extra_move_sq != -1:
				return "%s — SWIFT BONUS MOVE! (%s)" % [side_name, sq_to_algebraic(extra_move_sq)]
			if is_in_check(side_to_move):
				return "%s to move — CHECK!" % side_name
			return "%s to move" % side_name
		GameStatus.CHECKMATE:
			return "Checkmate — %s Wins!" % ("White" if winner == WHITE else "Black")
		GameStatus.STALEMATE:
			return "Draw — Stalemate"
		GameStatus.DRAW_INSUFFICIENT:
			return "Draw — Insufficient Material"
		GameStatus.DRAW_THREEFOLD:
			return "Draw — Threefold Repetition"
		GameStatus.DRAW_FIFTY_MOVE:
			return "Draw — 50-Move Rule"
		GameStatus.RESIGNED_WHITE:
			return "White Resigned — Black Wins!"
		GameStatus.RESIGNED_BLACK:
			return "Black Resigned — White Wins!"
		GameStatus.TIMEOUT_WHITE:
			return "Out of Time — Black Wins!"
		GameStatus.TIMEOUT_BLACK:
			return "Enemy Flagged — White Wins!"
		GameStatus.DRAW_AGREED:
			return "Draw — By Agreement"
	return ""


func perft(depth: int) -> int:
	if depth <= 0:
		return 1
	var moves := generate_legal_moves()
	if depth == 1:
		return moves.size()
	var nodes := 0
	for m in moves:
		var undo = make_move_fast(m)
		nodes += perft(depth - 1)
		unmake_move_fast(undo)
	return nodes
