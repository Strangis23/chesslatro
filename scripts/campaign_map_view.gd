class_name CampaignMapView
extends Control

## Interactive 64-Square Campaign Progress Chessboard!
## Every victory advances your White King 1 square across the 8x8 board (Square 1 = a1 -> Square 64 = h8):
## - Every 4th square (file d): Minor Boss Battle with boss advantage
## - Every 8th square (file h): Major Boss Battle (+ AI Level up on next row + Ranked Trophy milestones!)
## On mobile portrait, uses clean [ 🗺 Board Map ] and [ 📜 Boss & Square Info ] tabs so the 8x8 board
## sits dead-center on a single screen with zero horizontal or vertical overflow!

signal play_battle_requested()
signal open_armory_requested()
signal main_menu_requested()

enum MapTab {
	BOARD = 0,
	DETAILS = 1,
}

var run_state: RunState
var trophy_mgr: TrophyManager
var _inspected_game: int = 1
var _ui_built: bool = false
var _mobile_tab: int = MapTab.BOARD

var _king_tex: Texture2D
var _minor_boss_tex: Texture2D
var _major_boss_tex: Texture2D
var _coin_tex: Texture2D
var _trophy_textures: Dictionary = {}

# Responsive UI nodes
var _outer_margin: MarginContainer
var _header_box: BoxContainer
var _split_box: BoxContainer
var _mobile_tab_bar: HBoxContainer
var _tab_board_btn: Button
var _tab_details_btn: Button
var _board_pane: VBoxContainer
var _quick_bar_card: PanelContainer
var _quick_bar_lbl: Label
var _title_lbl: Label
var _sub_lbl: Label
var _money_lbl: Label
var _play_btn: Button
var _armory_btn: Button
var _map_canvas: CampaignBoardCanvas
var _side_panel: PanelContainer
var _insp_badge_tr: TextureRect
var _insp_title_lbl: Label
var _insp_meta_lbl: Label
var _insp_desc_lbl: Label
var _insp_trophy_lbl: Label
var _progress_lbl: Label


class CampaignBoardCanvas extends Control:
	signal game_square_selected(game_num: int)

	var current_game: int = 1
	var selected_game: int = 1
	var king_tex: Texture2D
	var minor_tex: Texture2D
	var major_tex: Texture2D
	var trophy_texs: Dictionary = {}

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP

	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESIZED:
			queue_redraw()

	func _get_board_rect() -> Rect2:
		# Symmetrically center the entire walnut frame (left R1..R8 bezel + 8x8 board + right bezel)
		var bezel_l := 22.0
		var bezel_r := 8.0
		var bezel_v := 8.0
		var avail_w := maxf(64.0, size.x - bezel_l - bezel_r - 8.0)
		var avail_h := maxf(64.0, size.y - bezel_v * 2.0 - 8.0)
		var sq := floorf(minf(avail_w, avail_h) / 8.0)
		var blen := sq * 8.0
		var total_frame_w := blen + bezel_l + bezel_r
		var total_frame_h := blen + bezel_v * 2.0
		var frame_x := floorf((size.x - total_frame_w) * 0.5)
		var frame_y := floorf((size.y - total_frame_h) * 0.5)
		return Rect2(Vector2(frame_x + bezel_l, frame_y + bezel_v), Vector2(blen, blen))

	func _game_to_rect(g: int, board_rect: Rect2) -> Rect2:
		var sq_sz := board_rect.size.x / 8.0
		var idx := clampi(g - 1, 0, 63)
		var r := idx >> 3
		var f := idx & 7
		return Rect2(board_rect.position + Vector2(f * sq_sz, (7 - r) * sq_sz), Vector2(sq_sz, sq_sz))

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				var br := _get_board_rect()
				if br.has_point(mb.position):
					var sq_sz := br.size.x / 8.0
					var f := clampi(int((mb.position.x - br.position.x) / sq_sz), 0, 7)
					var row_vis := clampi(int((mb.position.y - br.position.y) / sq_sz), 0, 7)
					var r := 7 - row_vis
					var g := r * 8 + f + 1
					selected_game = g
					game_square_selected.emit(g)
					queue_redraw()

	func _draw() -> void:
		var br := _get_board_rect()
		var sq_sz := br.size.x / 8.0
		var font := ThemeDB.fallback_font

		# Symmetrical Walnut & Brass Frame
		var frame := Rect2(br.position - Vector2(22.0, 8.0), br.size + Vector2(30.0, 16.0))
		draw_rect(frame.grow(3.0), Color(0, 0, 0, 0.45), true)
		draw_rect(frame, Color(0.16, 0.11, 0.08), true)
		draw_rect(frame, ChessTheme.GOLD_DIM, false, 2.0)
		draw_rect(br.grow(1.5), Color(0.82, 0.66, 0.32, 0.85), false, 1.5)

		# Row AI Lv labels on left bezel (R1..R8)
		var rfont_sz := maxi(9, int(sq_sz * 0.21))
		for r in range(8):
			var rr := _game_to_rect(r * 8 + 1, br)
			var is_active_row := (int((current_game - 1) / 8.0) == r)
			var col := ChessTheme.GOLD_BRIGHT if is_active_row else ChessTheme.TEXT_MUTED
			draw_string(font, Vector2(frame.position.x + 3.0, rr.get_center().y + rfont_sz * 0.35), "R%d" % (r + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, rfont_sz, col)

		# Draw all 64 campaign squares
		var num_sz := maxi(9, int(sq_sz * 0.20))
		for g in range(1, 65):
			var idx := g - 1
			var r := idx >> 3
			var f := idx & 7
			var is_light := ((r + f) & 1) == 1
			var rect := _game_to_rect(g, br)
			var base_col := ChessTheme.SQ_LIGHT if is_light else ChessTheme.SQ_DARK

			var cleared := (g < current_game)
			var is_cur := (g == current_game)
			var is_sel := (g == selected_game)
			var step := f + 1
			var is_minor := (step == 4)
			var is_major := (step == 8)

			if cleared:
				base_col = base_col.lerp(Color(0.14, 0.56, 0.34), 0.52)
			elif g > current_game:
				base_col = base_col.darkened(0.32)

			draw_rect(rect, base_col, true)

			if is_major and not cleared:
				draw_rect(rect, Color(0.85, 0.16, 0.22, 0.25), true)
			elif is_minor and not cleared:
				draw_rect(rect, Color(0.30, 0.62, 0.95, 0.22), true)

			var num_col := Color(0.85, 1.0, 0.90) if cleared else (Color(0.20, 0.14, 0.10) if (is_light and g <= current_game) else ChessTheme.TEXT_CREAM)
			draw_string(font, rect.position + Vector2(3.0, num_sz + 1.5), str(g), HORIZONTAL_ALIGNMENT_LEFT, -1, num_sz, num_col)

			var icon_rect := rect.grow(-sq_sz * 0.16)
			if is_cur and king_tex != null:
				draw_rect(rect.grow(-1.5), Color(1.0, 0.86, 0.25, 0.36), true)
				draw_texture_rect(king_tex, rect.grow(-sq_sz * 0.08), false)
			elif is_major:
				var trank: int = TrophyManager.trophy_awarded_at_boss(int(g / 8.0))
				var ttex: Texture2D = trophy_texs.get(trank, major_tex)
				if ttex != null:
					var mod := Color(1, 1, 1, 0.95) if not cleared else Color(0.85, 1.0, 0.85, 0.85)
					draw_texture_rect(ttex, icon_rect, false, mod)
			elif is_minor and minor_tex != null:
				var mod2 := Color(1, 1, 1, 0.90) if not cleared else Color(0.80, 1.0, 0.85, 0.70)
				draw_texture_rect(minor_tex, icon_rect.grow(-sq_sz * 0.04), false, mod2)
			elif cleared:
				var chk_sz := maxi(11, int(sq_sz * 0.34))
				draw_string(font, Vector2(rect.position.x, rect.get_center().y + chk_sz * 0.36), "✓", HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, chk_sz, Color(0.72, 1.0, 0.82, 0.92))

			if is_cur:
				draw_rect(rect.grow(-1.5), ChessTheme.GOLD_BRIGHT, false, 3.0)
			elif is_sel:
				draw_rect(rect.grow(-1.5), Color(0.38, 0.95, 0.72), false, 2.5)


func _ready() -> void:
	_ensure_ui_built()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _ui_built:
		_apply_responsive_metrics()


func _ensure_ui_built() -> void:
	if _ui_built:
		return
	_ui_built = true
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_king_tex = BoardView.load_texture_safe("res://assets/pieces/w_king.png")
	_minor_boss_tex = BoardView.load_texture_safe("res://assets/icons/icon_minor_boss.png")
	_major_boss_tex = BoardView.load_texture_safe("res://assets/icons/icon_boss.png")
	_coin_tex = BoardView.load_texture_safe("res://assets/icons/icon_midas.png")
	for r in TrophyManager.ORDERED_RANKS:
		var ttex := BoardView.load_texture_safe(TrophyManager.TROPHY_TIERS[r]["icon"])
		if ttex != null:
			_trophy_textures[r] = ttex
	_build_ui()
	_apply_responsive_metrics()


func open_map(rs: RunState, tm: TrophyManager) -> void:
	_ensure_ui_built()
	run_state = rs
	trophy_mgr = tm
	_inspected_game = rs.game_number
	_mobile_tab = MapTab.BOARD
	refresh()


func _build_ui() -> void:
	var backdrop := ChessTheme.ChessBackdrop.new()
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_outer_margin = MarginContainer.new()
	_outer_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_outer_margin)
	_outer_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var root := VBoxContainer.new()
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_theme_constant_override("separation", 8)
	_outer_margin.add_child(root)

	# --- 1. Header Card ---
	var hdr_card := PanelContainer.new()
	hdr_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr_card.add_theme_stylebox_override("panel", ChessTheme.make_card_style(ChessTheme.BG_SURFACE, ChessTheme.GOLD_DIM, 14, 2, 6))
	root.add_child(hdr_card)
	var hm := MarginContainer.new()
	hm.add_theme_constant_override("margin_left", 12)
	hm.add_theme_constant_override("margin_right", 12)
	hm.add_theme_constant_override("margin_top", 8)
	hm.add_theme_constant_override("margin_bottom", 8)
	hdr_card.add_child(hm)

	_header_box = BoxContainer.new()
	_header_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_header_box.add_theme_constant_override("separation", 8)
	hm.add_child(_header_box)

	var tbox := VBoxContainer.new()
	tbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tbox.add_theme_constant_override("separation", 2)
	_header_box.add_child(tbox)

	_title_lbl = Label.new()
	_title_lbl.text = "64-SQUARE CAMPAIGN BOARD"
	_title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title_lbl.add_theme_font_size_override("font_size", 18)
	_title_lbl.add_theme_color_override("font_color", ChessTheme.GOLD_BRIGHT)
	tbox.add_child(_title_lbl)

	_sub_lbl = Label.new()
	_sub_lbl.text = "Win 64 matches across the chessboard. Minor Boss every 4th square • Major Boss & AI Level-Up every 8th!"
	_sub_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sub_lbl.add_theme_font_size_override("font_size", 12)
	_sub_lbl.add_theme_color_override("font_color", ChessTheme.TEXT_MUTED)
	tbox.add_child(_sub_lbl)

	var flow := HFlowContainer.new()
	flow.alignment = FlowContainer.ALIGNMENT_CENTER
	flow.add_theme_constant_override("h_separation", 6)
	flow.add_theme_constant_override("v_separation", 6)
	_header_box.add_child(flow)

	var gold_pill := PanelContainer.new()
	gold_pill.custom_minimum_size = Vector2(74, 38)
	gold_pill.add_theme_stylebox_override("panel", ChessTheme.make_card_style(Color(0.20, 0.15, 0.07), ChessTheme.GOLD, 10, 2, 0))
	flow.add_child(gold_pill)
	var gm := MarginContainer.new()
	gm.add_theme_constant_override("margin_left", 8)
	gm.add_theme_constant_override("margin_right", 10)
	gold_pill.add_child(gm)
	var ghb := HBoxContainer.new()
	ghb.alignment = BoxContainer.ALIGNMENT_CENTER
	ghb.add_theme_constant_override("separation", 4)
	gm.add_child(ghb)
	if _coin_tex != null:
		var ctr := TextureRect.new()
		ctr.texture = _coin_tex
		ctr.custom_minimum_size = Vector2(18, 18)
		ctr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ctr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ghb.add_child(ctr)
	_money_lbl = Label.new()
	_money_lbl.add_theme_font_size_override("font_size", 16)
	_money_lbl.add_theme_color_override("font_color", ChessTheme.GOLD_BRIGHT)
	ghb.add_child(_money_lbl)

	var menu_btn := Button.new()
	menu_btn.text = "Menu"
	menu_btn.custom_minimum_size = Vector2(68, 38)
	menu_btn.pressed.connect(func(): main_menu_requested.emit())
	flow.add_child(menu_btn)

	_armory_btn = Button.new()
	_armory_btn.text = "♛ Shop"
	_armory_btn.clip_text = true
	_armory_btn.custom_minimum_size = Vector2(96, 38)
	ChessTheme.style_gold_button(_armory_btn, 10)
	_armory_btn.pressed.connect(func(): open_armory_requested.emit())
	flow.add_child(_armory_btn)

	_play_btn = Button.new()
	_play_btn.text = "⚔ Play #1 →"
	_play_btn.clip_text = true
	_play_btn.custom_minimum_size = Vector2(138, 38)
	_play_btn.add_theme_font_size_override("font_size", 14)
	ChessTheme.style_primary_button(_play_btn, 10)
	_play_btn.pressed.connect(func(): play_battle_requested.emit())
	flow.add_child(_play_btn)

	# --- 2. Mobile Portrait Tabs Bar ---
	_mobile_tab_bar = HBoxContainer.new()
	_mobile_tab_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mobile_tab_bar.add_theme_constant_override("separation", 8)
	root.add_child(_mobile_tab_bar)

	_tab_board_btn = Button.new()
	_tab_board_btn.text = "🗺  64-Square Board"
	_tab_board_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_board_btn.custom_minimum_size = Vector2(0, 38)
	_tab_board_btn.pressed.connect(func():
		_mobile_tab = MapTab.BOARD
		_apply_responsive_metrics()
	)
	_mobile_tab_bar.add_child(_tab_board_btn)

	_tab_details_btn = Button.new()
	_tab_details_btn.text = "📜  Boss & Square Info"
	_tab_details_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_details_btn.custom_minimum_size = Vector2(0, 38)
	_tab_details_btn.pressed.connect(func():
		_mobile_tab = MapTab.DETAILS
		_apply_responsive_metrics()
	)
	_mobile_tab_bar.add_child(_tab_details_btn)

	# --- 3. Split Area: 8x8 Campaign Board + Square Inspector ---
	_split_box = BoxContainer.new()
	_split_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_split_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_split_box.add_theme_constant_override("separation", 12)
	root.add_child(_split_box)

	_board_pane = VBoxContainer.new()
	_board_pane.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_board_pane.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_board_pane.add_theme_constant_override("separation", 6)
	_split_box.add_child(_board_pane)

	_map_canvas = CampaignBoardCanvas.new()
	_map_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_map_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_map_canvas.king_tex = _king_tex
	_map_canvas.minor_tex = _minor_boss_tex
	_map_canvas.major_tex = _major_boss_tex
	_map_canvas.trophy_texs = _trophy_textures
	_map_canvas.game_square_selected.connect(func(g: int):
		_inspected_game = g
		_refresh_inspector()
	)
	_board_pane.add_child(_map_canvas)

	# Compact quick-preview strip right under the board on mobile!
	_quick_bar_card = PanelContainer.new()
	_quick_bar_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_quick_bar_card.add_theme_stylebox_override("panel", ChessTheme.make_card_style(ChessTheme.BG_SURFACE, ChessTheme.BORDER_STRONG, 10, 1, 0))
	_board_pane.add_child(_quick_bar_card)
	var qm := MarginContainer.new()
	qm.add_theme_constant_override("margin_left", 10)
	qm.add_theme_constant_override("margin_right", 10)
	qm.add_theme_constant_override("margin_top", 6)
	qm.add_theme_constant_override("margin_bottom", 6)
	_quick_bar_card.add_child(qm)
	_quick_bar_lbl = Label.new()
	_quick_bar_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_quick_bar_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_quick_bar_lbl.add_theme_font_size_override("font_size", 12)
	_quick_bar_lbl.add_theme_color_override("font_color", ChessTheme.TEXT_CREAM)
	qm.add_child(_quick_bar_lbl)

	_side_panel = PanelContainer.new()
	_side_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_side_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_side_panel.add_theme_stylebox_override("panel", ChessTheme.make_card_style(ChessTheme.BG_SURFACE, ChessTheme.BORDER_STRONG, 14, 1, 8))
	_split_box.add_child(_side_panel)

	var sscroll := ChessTheme.TouchScrollContainer.new()
	sscroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sscroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_side_panel.add_child(sscroll)

	var sm := MarginContainer.new()
	sm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sm.add_theme_constant_override("margin_left", 14)
	sm.add_theme_constant_override("margin_right", 14)
	sm.add_theme_constant_override("margin_top", 12)
	sm.add_theme_constant_override("margin_bottom", 12)
	sscroll.add_child(sm)

	var svb := VBoxContainer.new()
	svb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	svb.add_theme_constant_override("separation", 10)
	sm.add_child(svb)

	_progress_lbl = Label.new()
	_progress_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_progress_lbl.add_theme_font_size_override("font_size", 13)
	_progress_lbl.add_theme_color_override("font_color", ChessTheme.TEXT_CREAM)
	svb.add_child(_progress_lbl)

	var sep := HSeparator.new()
	svb.add_child(sep)

	var ihdr := HBoxContainer.new()
	ihdr.add_theme_constant_override("separation", 10)
	svb.add_child(ihdr)

	_insp_badge_tr = TextureRect.new()
	_insp_badge_tr.custom_minimum_size = Vector2(44, 44)
	_insp_badge_tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_insp_badge_tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ihdr.add_child(_insp_badge_tr)

	var itxt := VBoxContainer.new()
	itxt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ihdr.add_child(itxt)

	_insp_title_lbl = Label.new()
	_insp_title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_insp_title_lbl.add_theme_font_size_override("font_size", 15)
	_insp_title_lbl.add_theme_color_override("font_color", ChessTheme.GOLD_BRIGHT)
	itxt.add_child(_insp_title_lbl)

	_insp_meta_lbl = Label.new()
	_insp_meta_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_insp_meta_lbl.add_theme_font_size_override("font_size", 12)
	_insp_meta_lbl.add_theme_color_override("font_color", ChessTheme.TEXT_MUTED)
	itxt.add_child(_insp_meta_lbl)

	_insp_desc_lbl = Label.new()
	_insp_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_insp_desc_lbl.add_theme_font_size_override("font_size", 13)
	_insp_desc_lbl.add_theme_color_override("font_color", ChessTheme.TEXT_PRIMARY)
	svb.add_child(_insp_desc_lbl)

	_insp_trophy_lbl = Label.new()
	_insp_trophy_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_insp_trophy_lbl.add_theme_font_size_override("font_size", 13)
	_insp_trophy_lbl.add_theme_color_override("font_color", ChessTheme.EMERALD_BRIGHT)
	svb.add_child(_insp_trophy_lbl)

	var legend := Label.new()
	legend.text = "MAP LEGEND:\n• White King = Your Current Square\n• Silver Shield (Col d, every 4th) = Minor Boss\n• Trophy / Crown (Col h, every 8th) = Major Boss + Row AI Level-Up\n• Tap any of the 64 squares to preview!"
	legend.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	legend.add_theme_font_size_override("font_size", 11)
	legend.add_theme_color_override("font_color", ChessTheme.TEXT_MUTED)
	svb.add_child(legend)


func _apply_responsive_metrics() -> void:
	if _outer_margin == null:
		return
	var vp := size if (size.x > 0.0 and size.y > 0.0) else Vector2(1360, 860)
	var portrait := ChessTheme.is_portrait_or_compact(vp)
	var phone := vp.x < 560.0
	var pad := 8 if phone else (14 if portrait else 22)

	_outer_margin.add_theme_constant_override("margin_left", pad)
	_outer_margin.add_theme_constant_override("margin_right", pad)
	_outer_margin.add_theme_constant_override("margin_top", 8 if portrait else 14)
	_outer_margin.add_theme_constant_override("margin_bottom", 8 if portrait else 16)

	_header_box.vertical = portrait
	_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if portrait else HORIZONTAL_ALIGNMENT_LEFT
	_title_lbl.add_theme_font_size_override("font_size", 16 if phone else 20)
	_sub_lbl.visible = not phone

	_split_box.vertical = portrait
	_mobile_tab_bar.visible = portrait
	_quick_bar_card.visible = portrait

	if portrait:
		ChessTheme.style_tab_button(_tab_board_btn, _mobile_tab == MapTab.BOARD, 9)
		ChessTheme.style_tab_button(_tab_details_btn, _mobile_tab == MapTab.DETAILS, 9)
		_board_pane.visible = (_mobile_tab == MapTab.BOARD)
		_side_panel.visible = (_mobile_tab == MapTab.DETAILS)
		var span := clampf(minf(vp.x - float(pad * 2), vp.y * 0.56), 200.0, 560.0)
		_map_canvas.custom_minimum_size = Vector2(0, span)
		_side_panel.custom_minimum_size = Vector2(0, 180)
	else:
		_board_pane.visible = true
		_side_panel.visible = true
		_map_canvas.custom_minimum_size = Vector2(360, 360)
		_side_panel.custom_minimum_size = Vector2(360, 0)


func refresh() -> void:
	if run_state == null:
		return
	_apply_responsive_metrics()

	var minfo: Dictionary = RoguelikeData.MODE_INFO[run_state.army_mode]
	var sinfo: Dictionary = RoguelikeData.SPEED_INFO[run_state.speed_config]
	_title_lbl.text = "CAMPAIGN  •  #%d/64  •  ⭐ %d ELO  (%s)" % [
		run_state.game_number, run_state.player_elo, minfo["short"]
	]
	_money_lbl.text = "$%d" % run_state.money

	var cur_enc := run_state.get_current_encounter()
	_play_btn.text = "⚔ Play #%d (%s) →" % [run_state.game_number, cur_enc["sq_alg"]]

	_map_canvas.current_game = run_state.game_number
	_map_canvas.selected_game = _inspected_game
	_map_canvas.queue_redraw()

	var bosses_done := int((run_state.game_number - 1) / 8.0)
	var next_reset := run_state.get_next_trophy_reset_square()
	var reset_note := ("Row 4 Board Reset: #%d" % next_reset) if next_reset > 0 else "Upper Board (No More Resets!)"
	_progress_lbl.text = "Your Rating: %d ELO (%s • Peak %d)  •  Army %+d ELO\nSquare #%d (%s)  •  Bosses Cleared: %d/8  •  %s" % [
		run_state.player_elo, RoguelikeData.get_elo_rank_title(run_state.player_elo), run_state.peak_player_elo,
		run_state.get_player_army_elo_bonus(),
		run_state.game_number, cur_enc["sq_alg"], bosses_done, reset_note
	]

	_refresh_inspector()


func _refresh_inspector() -> void:
	var enc := RoguelikeData.get_game_encounter_info(_inspected_game)
	var state_tag := "COMPLETED" if _inspected_game < run_state.game_number else ("CURRENT" if _inspected_game == run_state.game_number else "UPCOMING")
	var e_elo := int(enc["enemy_elo"])
	var ai_elo := int(enc["ai_elo"])
	var arm_elo := int(enc["army_elo"])

	_insp_title_lbl.text = "#%d [%s] — %s  (%d ELO)" % [enc["game_number"], enc["sq_alg"], enc["title"], e_elo]
	_insp_meta_lbl.text = "%s  •  Enemy %d ELO (AI %d %+d Pieces)  •  Reward $%d  •  Par %d" % [
		state_tag, e_elo, ai_elo, arm_elo, enc["base_reward"], enc["par_turns"]
	]
	_insp_desc_lbl.text = enc["subtitle"]
	var rst_short := "  •  ♻ Resets Board!" if enc.get("resets_board_on_win", false) else ""
	_quick_bar_lbl.text = "#%d [%s] %s — %d ELO (AI %d %+d Army)%s\n%s" % [
		enc["game_number"], enc["sq_alg"], enc["title"], e_elo, ai_elo, arm_elo, rst_short, enc["subtitle"]
	]

	var trank: int = int(enc["trophy_rank"])
	if trank != TrophyManager.TROPHY_NONE:
		var tinfo: Dictionary = TrophyManager.TROPHY_TIERS[trank]
		_insp_trophy_lbl.visible = true
		if enc.get("resets_board_on_win", false):
			_insp_trophy_lbl.text = "🏆  ROW 4 FINALE: Awards %s! ♻ Beating Row 4 (#32) resets all purchased pieces — save Gold to rebuild in Row 5!" % tinfo["name"]
		elif int(enc["game_number"]) == 64:
			_insp_trophy_lbl.text = "🏆  FINAL CAMPAIGN BOSS: Awards %s & completes the 64-Square Campaign!" % tinfo["name"]
		else:
			_insp_trophy_lbl.text = "🏆  TROPHY MILESTONE: Awards %s (surviving pieces carry forward)!" % tinfo["name"]
		_insp_badge_tr.texture = _trophy_textures.get(trank, _major_boss_tex)
	elif enc["is_major_boss"]:
		_insp_trophy_lbl.visible = true
		_insp_trophy_lbl.text = "⚔  MAJOR BOSS: Defeating advances you to Row %d (Higher AI Difficulty)!" % mini(8, int(enc["row"]) + 1)
		_insp_badge_tr.texture = _major_boss_tex
	elif enc["is_minor_boss"]:
		_insp_trophy_lbl.visible = true
		_insp_trophy_lbl.text = "🛡  MINOR BOSS: Mid-row checkpoint with special enemy advantage!"
		_insp_badge_tr.texture = _minor_boss_tex
	else:
		_insp_trophy_lbl.visible = false
		_insp_badge_tr.texture = _king_tex
