class_name BoardView
extends Control

## Interactive 8x8 tournament chessboard Control with beveled walnut & brass frame,
## click-to-move + thumb-friendly drag-and-drop, smooth animations, rarity auras,
## ability corner badges, shield rings, explosion flashes, and pawn promotion picker.

signal move_chosen(move_code: int)
signal square_inspected(sq: int)
signal selection_changed(selected_sq: int)

const COL_SHADOW := Color(0.0, 0.0, 0.0, 0.46)
const COL_WOOD_OUTER := Color(0.16, 0.11, 0.08, 1.0)
const COL_WOOD_EDGE := Color(0.32, 0.23, 0.16, 1.0)
const COL_BRASS_INLAY := Color(0.82, 0.66, 0.32, 0.90)

const COL_LIGHT_SQ := ChessTheme.SQ_LIGHT
const COL_DARK_SQ := ChessTheme.SQ_DARK

const COL_SELECTED := Color(0.22, 0.74, 0.50, 0.48)
const COL_SELECTED_BORDER := Color(0.40, 0.95, 0.68, 0.92)
const COL_LAST_MOVE := Color(0.96, 0.78, 0.22, 0.40)
const COL_CHECK := Color(0.92, 0.16, 0.20, 0.68)
const COL_SWIFT_ACTIVE := Color(1.0, 0.82, 0.18, 0.58)
const COL_LEGAL_DOT := Color(0.08, 0.12, 0.10, 0.36)
const COL_LEGAL_RING := Color(0.12, 0.52, 0.34, 0.68)
const COL_HOVER_DROP := Color(1.0, 1.0, 1.0, 0.26)

var engine: ChessEngine
var flipped: bool = false
var interaction_enabled: bool = true

var piece_textures: Dictionary = {}
var ability_icons: Dictionary = {}
var _loaded: bool = false

var _selected_sq: int = -1
var _hover_sq: int = -1
var _legal_moves_for_selected: PackedInt32Array = PackedInt32Array()
var _last_from: int = -1
var _last_to: int = -1

# Drag state
var _dragging: bool = false
var _drag_from_sq: int = -1
var _drag_piece: int = ChessEngine.EMPTY
var _drag_start_pos: Vector2 = Vector2.ZERO
var _drag_cur_pos: Vector2 = Vector2.ZERO
var _drag_moved: bool = false

# Smooth move animation state
var _anim_active: bool = false
var _anim_pieces: Array[Dictionary] = []
var _anim_progress: float = 1.0
var _anim_tween: Tween

# Explosion flash overlay
var _boom_squares: Array[int] = []
var _boom_alpha: float = 0.0
var _boom_tween: Tween

# Promotion chooser state
var _promo_active: bool = false
var _promo_moves: Array[int] = []
var _promo_rects: Array[Rect2] = []
var _promo_hover_idx: int = -1


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_ensure_loaded()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		if _promo_active:
			_rebuild_promo_rects()
		queue_redraw()


func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var type_names := {
		ChessEngine.PAWN: "pawn",
		ChessEngine.KNIGHT: "knight",
		ChessEngine.BISHOP: "bishop",
		ChessEngine.ROOK: "rook",
		ChessEngine.QUEEN: "queen",
		ChessEngine.KING: "king",
	}
	for col_id in [ChessEngine.WHITE, ChessEngine.BLACK]:
		var prefix := "w" if col_id == ChessEngine.WHITE else "b"
		for pt in type_names.keys():
			var res_path := "res://assets/pieces/%s_%s.png" % [prefix, type_names[pt]]
			var tex := load_texture_safe(res_path)
			if tex != null:
				piece_textures[col_id | pt] = tex

	for ab_bit in RoguelikeData.ABILITIES.keys():
		var ipath: String = RoguelikeData.ABILITIES[ab_bit]["icon"]
		var itex := load_texture_safe(ipath)
		if itex != null:
			ability_icons[ab_bit] = itex


static func load_texture_safe(res_path: String) -> Texture2D:
	if ResourceLoader.exists(res_path):
		var loaded = load(res_path)
		if loaded is Texture2D:
			return loaded
	var abs_path := ProjectSettings.globalize_path(res_path)
	var img := Image.new()
	if img.load(abs_path) == OK:
		return ImageTexture.create_from_image(img)
	return null


func set_engine(e: ChessEngine) -> void:
	_ensure_loaded()
	engine = e
	clear_selection()
	_last_from = -1
	_last_to = -1
	_boom_squares.clear()
	_boom_alpha = 0.0
	queue_redraw()


func set_flipped(is_flipped: bool) -> void:
	flipped = is_flipped
	if _promo_active:
		_rebuild_promo_rects()
	queue_redraw()


func get_selected_square() -> int:
	return _selected_sq


func select_square_programmatically(sq: int) -> void:
	if engine == null or sq < 0 or sq >= 64:
		clear_selection()
		return
	var p := engine.board[sq]
	if p != ChessEngine.EMPTY and ChessEngine.piece_color(p) == engine.side_to_move:
		_selected_sq = sq
		_legal_moves_for_selected = engine.generate_legal_moves_from(sq)
		selection_changed.emit(_selected_sq)
		square_inspected.emit(sq)
		queue_redraw()


func clear_selection() -> void:
	_selected_sq = -1
	_legal_moves_for_selected = PackedInt32Array()
	_dragging = false
	_drag_from_sq = -1
	_drag_piece = ChessEngine.EMPTY
	_drag_moved = false
	_promo_active = false
	_promo_moves.clear()
	_promo_rects.clear()
	_promo_hover_idx = -1
	selection_changed.emit(-1)
	queue_redraw()


func set_last_move(from_sq: int, to_sq: int) -> void:
	_last_from = from_sq
	_last_to = to_sq
	queue_redraw()


func flash_explosion(squares: Array[int]) -> void:
	if squares.is_empty():
		return
	_boom_squares = squares.duplicate()
	_boom_alpha = 0.92
	if _boom_tween != null and _boom_tween.is_valid():
		_boom_tween.kill()
	_boom_tween = create_tween()
	_boom_tween.tween_method(func(a: float):
		_boom_alpha = a
		queue_redraw()
	, 0.92, 0.0, 0.44)
	_boom_tween.tween_callback(func():
		_boom_squares.clear()
		queue_redraw()
	)


func animate_move(m: int, moved_piece: int, skip_animation: bool = false) -> void:
	var flags := ChessEngine.move_flags(m)
	if (flags & (ChessEngine.FLAG_DETONATE | ChessEngine.FLAG_PASS_BONUS)) != 0:
		_anim_active = false
		_anim_pieces.clear()
		queue_redraw()
		return

	var from_sq := ChessEngine.move_from(m)
	var to_sq := ChessEngine.move_to(m)
	_last_from = from_sq
	_last_to = to_sq

	if skip_animation:
		_anim_active = false
		_anim_pieces.clear()
		queue_redraw()
		return

	if _anim_tween != null and _anim_tween.is_valid():
		_anim_tween.kill()

	_anim_pieces.clear()
	var display_piece := moved_piece
	var promo := ChessEngine.move_promo(m)
	if promo != 0:
		display_piece = ChessEngine.piece_color(moved_piece) | promo

	if engine != null and engine.board[to_sq] != ChessEngine.EMPTY:
		_anim_pieces.append({
			"piece": display_piece,
			"from_sq": from_sq,
			"to_sq": to_sq,
		})

	var col := ChessEngine.piece_color(moved_piece)
	if (flags & ChessEngine.FLAG_CASTLE_K) != 0:
		var r_from := 7 if col == ChessEngine.WHITE else 63
		var r_to := 5 if col == ChessEngine.WHITE else 61
		_anim_pieces.append({"piece": col | ChessEngine.ROOK, "from_sq": r_from, "to_sq": r_to})
	elif (flags & ChessEngine.FLAG_CASTLE_Q) != 0:
		var r_from := 0 if col == ChessEngine.WHITE else 56
		var r_to := 3 if col == ChessEngine.WHITE else 59
		_anim_pieces.append({"piece": col | ChessEngine.ROOK, "from_sq": r_from, "to_sq": r_to})

	if _anim_pieces.is_empty():
		_anim_active = false
		queue_redraw()
		return

	_anim_active = true
	_anim_progress = 0.0
	_anim_tween = create_tween()
	_anim_tween.set_trans(Tween.TRANS_CUBIC)
	_anim_tween.set_ease(Tween.EASE_OUT)
	_anim_tween.tween_method(_on_anim_step, 0.0, 1.0, 0.15)
	_anim_tween.tween_callback(_on_anim_done)


func _on_anim_step(t: float) -> void:
	_anim_progress = t
	queue_redraw()


func _on_anim_done() -> void:
	_anim_active = false
	_anim_pieces.clear()
	queue_redraw()


# --- Responsive Coordinate Geometry ---

func _get_frame_thickness() -> float:
	var min_dim := minf(size.x, size.y)
	return 7.0 if min_dim < 480.0 else 13.0


func _get_board_rect() -> Rect2:
	var pad := _get_frame_thickness() + 3.0
	var avail := minf(size.x, size.y) - pad * 2.0
	var sq := floorf(maxf(avail, 40.0) / 8.0)
	var board_len := sq * 8.0
	var origin := Vector2(floorf((size.x - board_len) * 0.5), floorf((size.y - board_len) * 0.5))
	return Rect2(origin, Vector2(board_len, board_len))


func _sq_to_rect(sq: int, board_rect: Rect2) -> Rect2:
	var sq_size := board_rect.size.x / 8.0
	var r := sq >> 3
	var f := sq & 7
	var col_idx := (7 - f) if flipped else f
	var row_idx := r if flipped else (7 - r)
	var pos := board_rect.position + Vector2(col_idx * sq_size, row_idx * sq_size)
	return Rect2(pos, Vector2(sq_size, sq_size))


func _pos_to_sq(pos: Vector2) -> int:
	var board_rect := _get_board_rect()
	if not board_rect.has_point(pos):
		return -1
	var sq_size := board_rect.size.x / 8.0
	var col_idx := int((pos.x - board_rect.position.x) / sq_size)
	var row_idx := int((pos.y - board_rect.position.y) / sq_size)
	if col_idx < 0 or col_idx > 7 or row_idx < 0 or row_idx > 7:
		return -1
	var f := (7 - col_idx) if flipped else col_idx
	var r := row_idx if flipped else (7 - row_idx)
	return r * 8 + f


# --- Input Handling ---

func _gui_input(event: InputEvent) -> void:
	if engine == null:
		return

	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		var hsq := _pos_to_sq(mm.position)
		if hsq != _hover_sq:
			_hover_sq = hsq
			if hsq != -1 and engine.board[hsq] != ChessEngine.EMPTY:
				square_inspected.emit(hsq)
			elif _selected_sq != -1:
				square_inspected.emit(_selected_sq)

	if not interaction_enabled or engine.status != ChessEngine.GameStatus.ONGOING:
		if event is InputEventMouseButton:
			var mb_ro := event as InputEventMouseButton
			if mb_ro.button_index == MOUSE_BUTTON_LEFT and mb_ro.pressed:
				var sq_ro := _pos_to_sq(mb_ro.position)
				if sq_ro != -1 and engine.board[sq_ro] != ChessEngine.EMPTY:
					square_inspected.emit(sq_ro)
		return

	if _promo_active:
		_handle_promo_input(event)
		return

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			clear_selection()
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_on_left_press(mb.position)
			else:
				_on_left_release(mb.position)
	elif event is InputEventMouseMotion:
		if _dragging:
			var mm := event as InputEventMouseMotion
			_drag_cur_pos = mm.position
			if _drag_cur_pos.distance_to(_drag_start_pos) > 6.0:
				_drag_moved = true
			queue_redraw()


func _on_left_press(pos: Vector2) -> void:
	var sq := _pos_to_sq(pos)
	if sq == -1:
		clear_selection()
		return

	if engine.board[sq] != ChessEngine.EMPTY:
		square_inspected.emit(sq)

	if _selected_sq != -1 and sq != _selected_sq:
		var matching := _matching_moves_to(sq)
		if not matching.is_empty():
			_commit_or_promote(matching)
			return

	if engine.extra_move_sq != -1 and sq != engine.extra_move_sq:
		select_square_programmatically(engine.extra_move_sq)
		return

	var p := engine.board[sq]
	if p != ChessEngine.EMPTY and ChessEngine.piece_color(p) == engine.side_to_move:
		_selected_sq = sq
		_legal_moves_for_selected = engine.generate_legal_moves_from(sq)
		_dragging = true
		_drag_from_sq = sq
		_drag_piece = p
		_drag_start_pos = pos
		_drag_cur_pos = pos
		_drag_moved = false
		selection_changed.emit(_selected_sq)
		queue_redraw()
	else:
		clear_selection()


func _on_left_release(pos: Vector2) -> void:
	if not _dragging:
		return
	var from_sq := _drag_from_sq
	_dragging = false
	_drag_piece = ChessEngine.EMPTY
	_drag_moved = false

	var drop_sq := _pos_to_sq(pos)
	if drop_sq != -1 and drop_sq != from_sq:
		var matching := _matching_moves_to(drop_sq)
		if not matching.is_empty():
			_commit_or_promote(matching, true)
			return

	queue_redraw()


func _matching_moves_to(target_sq: int) -> Array[int]:
	var res: Array[int] = []
	for m in _legal_moves_for_selected:
		if ChessEngine.move_to(m) == target_sq:
			res.append(m)
	return res


func _commit_or_promote(matching: Array[int], _from_drag: bool = false) -> void:
	if matching.size() == 1:
		var chosen := matching[0]
		clear_selection()
		move_chosen.emit(chosen)
	else:
		_promo_moves = matching.duplicate()
		var order := {
			ChessEngine.QUEEN: 0,
			ChessEngine.ROOK: 1,
			ChessEngine.BISHOP: 2,
			ChessEngine.KNIGHT: 3,
		}
		_promo_moves.sort_custom(func(a, b): return order.get(ChessEngine.move_promo(a), 9) < order.get(ChessEngine.move_promo(b), 9))
		_promo_active = true
		_promo_hover_idx = 0
		_rebuild_promo_rects()
		queue_redraw()


func _rebuild_promo_rects() -> void:
	_promo_rects.clear()
	if _promo_moves.is_empty():
		return
	var board_rect := _get_board_rect()
	var sq_size := board_rect.size.x / 8.0
	# Center a large, touch-friendly 4-tile horizontal promotion bar across the middle of the board!
	var tile := clampf(sq_size * 1.18, 52.0, 96.0)
	var gap := 8.0
	var total_w := tile * float(_promo_moves.size()) + gap * float(_promo_moves.size() - 1)
	var start_x := board_rect.position.x + (board_rect.size.x - total_w) * 0.5
	var start_y := board_rect.position.y + (board_rect.size.y - tile) * 0.5

	for i in range(_promo_moves.size()):
		_promo_rects.append(Rect2(Vector2(start_x + float(i) * (tile + gap), start_y), Vector2(tile, tile)))


func _handle_promo_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		_promo_hover_idx = -1
		for i in range(_promo_rects.size()):
			if _promo_rects[i].has_point(mm.position):
				_promo_hover_idx = i
				break
		queue_redraw()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if not mb.pressed:
			return
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			clear_selection()
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			for i in range(_promo_rects.size()):
				if _promo_rects[i].has_point(mb.position):
					var chosen := _promo_moves[i]
					clear_selection()
					move_chosen.emit(chosen)
					return
			clear_selection()


# --- Drawing ---

func _draw() -> void:
	var board_rect := _get_board_rect()
	var sq_size := board_rect.size.x / 8.0
	var frame_t := _get_frame_thickness()

	# 0. Drop shadow + Carved Walnut & Burnished Brass Tournament Frame
	var frame_rect := board_rect.grow(frame_t)
	draw_rect(frame_rect.grow(3.0) if frame_t > 8.0 else frame_rect.grow(1.5), COL_SHADOW, true)
	draw_rect(frame_rect, COL_WOOD_OUTER, true)
	draw_rect(frame_rect, COL_WOOD_EDGE, false, 2.0)
	draw_rect(board_rect.grow(2.0), COL_BRASS_INLAY, false, 2.0)

	var checked_king_sq := -1
	if engine != null and engine.is_in_check(engine.side_to_move):
		checked_king_sq = engine.white_king_sq if engine.side_to_move == ChessEngine.WHITE else engine.black_king_sq

	var drag_hover := _pos_to_sq(_drag_cur_pos) if (_dragging and _drag_moved) else -1

	# 1. Draw 64 squares & tactical highlights
	for sq in range(64):
		var r := sq >> 3
		var f := sq & 7
		var is_light := ((r + f) & 1) == 1
		var rect := _sq_to_rect(sq, board_rect)
		draw_rect(rect, COL_LIGHT_SQ if is_light else COL_DARK_SQ, true)

		if sq == _last_from or sq == _last_to:
			draw_rect(rect, COL_LAST_MOVE, true)
		if sq == _selected_sq:
			draw_rect(rect, COL_SELECTED, true)
			draw_rect(rect.grow(-1.5), COL_SELECTED_BORDER, false, 2.5)
		if engine != null and sq == engine.extra_move_sq:
			draw_rect(rect, COL_SWIFT_ACTIVE, true)
			draw_rect(rect.grow(-2.0), ChessTheme.GOLD_BRIGHT, false, 3.0)
		if sq == checked_king_sq:
			draw_rect(rect, COL_CHECK, true)
			draw_rect(rect.grow(-2.0), Color(1.0, 0.45, 0.45, 0.95), false, 3.0)
		if sq == drag_hover and not _matching_moves_to(sq).is_empty():
			draw_rect(rect, COL_HOVER_DROP, true)

	# 2. Draw rank & file labels
	var font := ThemeDB.fallback_font
	var font_size := maxi(10, int(sq_size * 0.165))
	for i in range(8):
		var rank_idx := i if flipped else (7 - i)
		var file_left := 7 if flipped else 0
		var is_light_l := ((rank_idx + file_left) & 1) == 1
		var sq_l := rank_idx * 8 + file_left
		var rect_l := _sq_to_rect(sq_l, board_rect)
		var col_l := COL_DARK_SQ.darkened(0.12) if is_light_l else COL_LIGHT_SQ
		draw_string(font, rect_l.position + Vector2(3.5, font_size + 1.5), str(rank_idx + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, col_l)

		var file_idx := (7 - i) if flipped else i
		var rank_bottom := 7 if flipped else 0
		var is_light_b := ((rank_bottom + file_idx) & 1) == 1
		var sq_b := rank_bottom * 8 + file_idx
		var rect_b := _sq_to_rect(sq_b, board_rect)
		var col_b := COL_DARK_SQ.darkened(0.12) if is_light_b else COL_LIGHT_SQ
		draw_string(
			font,
			rect_b.position + Vector2(rect_b.size.x - font_size * 0.72, rect_b.size.y - 3.5),
			ChessEngine.FILES[file_idx],
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			font_size,
			col_b
		)

	if engine == null:
		return

	# 3. Draw legal move indicators
	var seen_targets: Dictionary = {}
	for m in _legal_moves_for_selected:
		var tsq := ChessEngine.move_to(m)
		if seen_targets.has(tsq):
			continue
		seen_targets[tsq] = true
		var rect := _sq_to_rect(tsq, board_rect)
		var center := rect.get_center()
		var is_cap := (ChessEngine.move_flags(m) & ChessEngine.FLAG_CAPTURE) != 0
		if is_cap:
			draw_arc(center, sq_size * 0.42, 0.0, TAU, 40, COL_LEGAL_RING, maxf(3.5, sq_size * 0.075), true)
		else:
			draw_circle(center, sq_size * 0.15, COL_LEGAL_DOT)

	# 4. Draw board pieces + Chesslatro rarity borders, shields, and ability icons
	var hidden_sqs: Dictionary = {}
	if _anim_active:
		for ap in _anim_pieces:
			hidden_sqs[ap["to_sq"]] = true

	var piece_pad := sq_size * 0.04
	for sq in range(64):
		if hidden_sqs.has(sq):
			continue
		var p := engine.board[sq]
		if p == ChessEngine.EMPTY:
			continue
		var sq_rect := _sq_to_rect(sq, board_rect)
		var rect := sq_rect.grow(-piece_pad)
		var mod := Color(1, 1, 1, 0.25) if (_dragging and _drag_moved and sq == _drag_from_sq) else Color.WHITE

		if engine.has_custom_abilities:
			var rar := engine.piece_rarity[sq]
			if rar >= RoguelikeData.RARITY_COMMON:
				var rcol: Color = RoguelikeData.RARITY_INFO[rar]["color"]
				draw_rect(sq_rect.grow(-2.5), Color(rcol.r, rcol.g, rcol.b, 0.78), false, 2.6 if rar >= RoguelikeData.RARITY_RARE else 1.8)

		_draw_piece(p, rect, mod)

		if engine.has_custom_abilities:
			var ab := engine.ability_masks[sq]
			var st := engine.piece_state[sq]
			if (st & ChessEngine.STATE_SHIELD) != 0:
				draw_arc(sq_rect.get_center(), sq_size * 0.40, 0.0, TAU, 36, Color(0.35, 0.80, 1.0, 0.88), 2.8, true)
			if ab != ChessEngine.AB_NONE:
				_draw_ability_badges(sq_rect, ab, sq_size)

	# 5. Draw animating pieces
	if _anim_active:
		for ap in _anim_pieces:
			var r_from := _sq_to_rect(ap["from_sq"], board_rect).grow(-piece_pad)
			var r_to := _sq_to_rect(ap["to_sq"], board_rect).grow(-piece_pad)
			var cur_pos := r_from.position.lerp(r_to.position, _anim_progress)
			_draw_piece(ap["piece"], Rect2(cur_pos, r_from.size), Color.WHITE)

	# 6. Draw explosion flash effect
	if _boom_alpha > 0.01 and not _boom_squares.is_empty():
		for bsq in _boom_squares:
			var brect := _sq_to_rect(bsq, board_rect)
			draw_rect(brect, Color(1.0, 0.42, 0.08, _boom_alpha * 0.78), true)
			draw_rect(brect.grow(-3.0), Color(1.0, 0.88, 0.30, _boom_alpha), false, 3.0)

	# 7. Draw dragged piece (shifted slightly above finger on compact/touch screens so thumb never blocks view!)
	if _dragging and _drag_moved and _drag_piece != ChessEngine.EMPTY:
		var drag_size := Vector2(sq_size, sq_size) * 1.12
		var lift_y := -sq_size * 0.28 if minf(size.x, size.y) < 520.0 else 0.0
		var drag_rect := Rect2(_drag_cur_pos + Vector2(0, lift_y) - drag_size * 0.5, drag_size)
		_draw_piece(_drag_piece, drag_rect, Color.WHITE)

	# 8. Touch-friendly centered Promotion Modal
	if _promo_active and not _promo_moves.is_empty():
		draw_rect(board_rect, Color(0.03, 0.04, 0.06, 0.70), true)
		var union_rect := _promo_rects[0]
		for r in _promo_rects:
			union_rect = union_rect.merge(r)
		var modal_bg := union_rect.grow(14.0)
		modal_bg.position.y -= 22.0
		modal_bg.size.y += 22.0
		draw_rect(modal_bg, ChessTheme.BG_SURFACE, true)
		draw_rect(modal_bg, ChessTheme.GOLD, false, 2.0)
		draw_string(font, modal_bg.position + Vector2(12.0, 18.0), "PROMOTE PAWN", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, ChessTheme.GOLD_BRIGHT)

		var color := engine.side_to_move
		for i in range(_promo_moves.size()):
			var r := _promo_rects[i]
			var is_hl := (i == _promo_hover_idx)
			var bg := Color(0.28, 0.34, 0.44, 1.0) if is_hl else ChessTheme.BG_SURFACE_ELEVATED
			draw_rect(r, bg, true)
			draw_rect(r, ChessTheme.GOLD_BRIGHT if is_hl else ChessTheme.BORDER_STRONG, false, 2.0)
			var ptype := ChessEngine.move_promo(_promo_moves[i])
			_draw_piece(color | ptype, r.grow(-r.size.x * 0.08), Color.WHITE)


func _draw_ability_badges(sq_rect: Rect2, ab_mask: int, sq_size: float) -> void:
	var bits := RoguelikeData.get_ability_list(ab_mask)
	var icon_sz := clampf(sq_size * 0.28, 12.0, 26.0)
	for i in range(mini(3, bits.size())):
		var bit := bits[i]
		var itex: Texture2D = ability_icons.get(bit, null)
		var pos := Vector2(
			sq_rect.position.x + sq_rect.size.x - icon_sz - 1.5,
			sq_rect.position.y + 1.5 + float(i) * (icon_sz * 0.90)
		)
		var badge_rect := Rect2(pos, Vector2(icon_sz, icon_sz))
		draw_circle(badge_rect.get_center(), icon_sz * 0.54, Color(0.06, 0.07, 0.10, 0.80))
		if itex != null:
			draw_texture_rect(itex, badge_rect, false)


func _draw_piece(piece: int, rect: Rect2, modulate_col: Color) -> void:
	var tex: Texture2D = piece_textures.get(piece, null)
	if tex != null:
		draw_texture_rect(tex, rect, false, modulate_col)
	else:
		var font := ThemeDB.fallback_font
		var sym := ChessEngine.piece_letter(ChessEngine.piece_type(piece))
		var col := Color.WHITE if ChessEngine.piece_color(piece) == ChessEngine.WHITE else Color.BLACK
		draw_string(font, rect.get_center() + Vector2(-8, 8), sym, HORIZONTAL_ALIGNMENT_CENTER, -1, int(rect.size.x * 0.5), col * modulate_col)
