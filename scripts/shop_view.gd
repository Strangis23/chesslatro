class_name ShopView
extends Control

## Responsive, Chess-Themed Balatro Shop & Starter Draft Screen:
## - Pinned compact Header + 2x8 Starting Chessboard so placing pieces requires zero up/down scrolling
## - Tabbed Armory shelves ([ ♛ Pieces ] • [ ◈ Relics ] • [ ❖ Equipped ]) instead of long scrolling pages
## - TouchScrollContainer allows swiping up/down directly on top of buttons and cards

signal next_battle_requested()
signal open_map_requested()
signal main_menu_requested()
signal purchase_sfx()

enum ShopTab {
	PIECES = 0,
	RELICS = 1,
	EQUIPPED = 2,
	BUYBACK = 3,
}

var run_state: RunState
var is_starter_draft: bool = false
var _active_tab: int = ShopTab.PIECES

var _piece_textures: Dictionary = {}
var _ability_icons: Dictionary = {}
var _coin_tex: Texture2D
var _boss_tex: Texture2D
var _relic_tex: Texture2D

var _pending_offer_idx: int = -1
var _pending_buyback_idx: int = -1
var _swap_first_sq: int = -1
var _warning_msg: String = ""
var _ui_built: bool = false

# Responsive containers & labels
var _outer_margin: MarginContainer
var _header_box: BoxContainer
var _controls_flow: HFlowContainer
var _shop_title_lbl: Label
var _money_lbl: Label
var _next_enc_lbl: Label
var _next_desc_lbl: Label
var _map_btn: Button
var _reroll_btn: Button
var _next_btn: Button
var _army_hdr_lbl: Label

var _shop_tab_bar: HBoxContainer
var _tab_buyback_btn: Button
var _tab_pieces_btn: Button
var _tab_relics_btn: Button
var _tab_equipped_btn: Button
var _tab_scroll: ChessTheme.TouchScrollContainer

var _buyback_col: VBoxContainer
var _buyback_hdr: Label
var _buyback_shelf: GridContainer

var _pieces_col: VBoxContainer
var _pieces_hdr: Label
var _pieces_shelf: GridContainer

var _rel_col: VBoxContainer
var _passives_shelf: GridContainer

var _equipped_col: VBoxContainer
var _passives_hdr: Label
var _passives_box: GridContainer

var _placement_banner: PanelContainer
var _placement_lbl: Label
var _army_grid: GridContainer
var _inspector_lbl: Label


func _ready() -> void:
	_ensure_ui_built()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _ui_built:
		_apply_responsive_metrics()
		if run_state != null:
			_rebuild_army_grid()
			if not is_starter_draft:
				_rebuild_passive_cards()


func _ensure_ui_built() -> void:
	if _ui_built:
		return
	_ui_built = true
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_load_assets()
	_build_ui()
	_apply_responsive_metrics()


func _load_assets() -> void:
	var type_names := {
		ChessEngine.PAWN: "pawn",
		ChessEngine.KNIGHT: "knight",
		ChessEngine.BISHOP: "bishop",
		ChessEngine.ROOK: "rook",
		ChessEngine.QUEEN: "queen",
		ChessEngine.KING: "king",
	}
	for pt in type_names.keys():
		var tex := BoardView.load_texture_safe("res://assets/pieces/w_%s.png" % type_names[pt])
		if tex != null:
			_piece_textures[pt] = tex
	for ab_bit in RoguelikeData.ABILITIES.keys():
		var itex := BoardView.load_texture_safe(RoguelikeData.ABILITIES[ab_bit]["icon"])
		if itex != null:
			_ability_icons[ab_bit] = itex
	_coin_tex = BoardView.load_texture_safe("res://assets/icons/icon_midas.png")
	_boss_tex = BoardView.load_texture_safe("res://assets/icons/icon_boss.png")
	_relic_tex = BoardView.load_texture_safe("res://assets/icons/icon_relic.png")


func open_starter_draft(rs: RunState) -> void:
	_ensure_ui_built()
	run_state = rs
	is_starter_draft = true
	_active_tab = ShopTab.PIECES
	_pending_offer_idx = 0 if not rs.starter_pieces.is_empty() else -1
	_pending_buyback_idx = -1
	_swap_first_sq = -1
	_warning_msg = ""
	refresh()


func open_for_run(rs: RunState) -> void:
	_ensure_ui_built()
	run_state = rs
	is_starter_draft = false
	_active_tab = ShopTab.BUYBACK if rs.get_unreclaimed_fallen_count() > 0 else ShopTab.PIECES
	_pending_offer_idx = -1
	_pending_buyback_idx = -1
	_swap_first_sq = -1
	_warning_msg = ""
	refresh()


func set_active_tab(tab_id: int) -> void:
	_active_tab = tab_id
	if _active_tab != ShopTab.PIECES:
		_pending_offer_idx = -1
	if _active_tab != ShopTab.BUYBACK:
		_pending_buyback_idx = -1
	refresh()


func _build_ui() -> void:
	# Child 0: Subtle Chessboard Backdrop
	var backdrop := ChessTheme.ChessBackdrop.new()
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# Child 1: Full-screen structured layout (pinned Header + Board + Tabbed Shelf!)
	_outer_margin = MarginContainer.new()
	_outer_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_outer_margin)
	_outer_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var root := VBoxContainer.new()
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_theme_constant_override("separation", 8)
	_outer_margin.add_child(root)

	# --- 1. Compact Royal Grandmaster Header Card ---
	var header_panel := PanelContainer.new()
	header_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_panel.add_theme_stylebox_override("panel", ChessTheme.make_card_style(ChessTheme.BG_SURFACE, ChessTheme.GOLD_DIM, 12, 2, 6))
	root.add_child(header_panel)

	var hm := MarginContainer.new()
	hm.add_theme_constant_override("margin_left", 12)
	hm.add_theme_constant_override("margin_right", 12)
	hm.add_theme_constant_override("margin_top", 8)
	hm.add_theme_constant_override("margin_bottom", 8)
	header_panel.add_child(hm)

	_header_box = BoxContainer.new()
	_header_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_header_box.add_theme_constant_override("separation", 8)
	hm.add_child(_header_box)

	var title_row := HBoxContainer.new()
	title_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_theme_constant_override("separation", 8)
	_header_box.add_child(title_row)

	var emblem_tex: Texture2D = _piece_textures.get(ChessEngine.KING, null)
	if emblem_tex != null:
		var ktr := TextureRect.new()
		ktr.texture = emblem_tex
		ktr.custom_minimum_size = Vector2(34, 34)
		ktr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ktr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		title_row.add_child(ktr)

	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.add_theme_constant_override("separation", 1)
	title_row.add_child(title_box)

	_shop_title_lbl = Label.new()
	_shop_title_lbl.text = "GRANDMASTER ARMORY"
	_shop_title_lbl.add_theme_font_size_override("font_size", 18)
	_shop_title_lbl.add_theme_color_override("font_color", ChessTheme.GOLD_BRIGHT)
	_shop_title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_box.add_child(_shop_title_lbl)

	_next_enc_lbl = Label.new()
	_next_enc_lbl.add_theme_font_size_override("font_size", 12)
	_next_enc_lbl.add_theme_color_override("font_color", ChessTheme.TEXT_PRIMARY)
	_next_enc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_box.add_child(_next_enc_lbl)

	_next_desc_lbl = Label.new()
	_next_desc_lbl.add_theme_font_size_override("font_size", 11)
	_next_desc_lbl.add_theme_color_override("font_color", ChessTheme.TEXT_MUTED)
	_next_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_box.add_child(_next_desc_lbl)

	# Centered Action & Gold Controls Flow
	_controls_flow = HFlowContainer.new()
	_controls_flow.alignment = FlowContainer.ALIGNMENT_CENTER
	_controls_flow.add_theme_constant_override("h_separation", 6)
	_controls_flow.add_theme_constant_override("v_separation", 6)
	_header_box.add_child(_controls_flow)

	# Gold Pill
	var money_panel := PanelContainer.new()
	money_panel.custom_minimum_size = Vector2(76, 38)
	money_panel.add_theme_stylebox_override("panel", ChessTheme.make_card_style(Color(0.20, 0.15, 0.07), ChessTheme.GOLD, 10, 2, 0))
	_controls_flow.add_child(money_panel)
	var mm := MarginContainer.new()
	mm.add_theme_constant_override("margin_left", 8)
	mm.add_theme_constant_override("margin_right", 10)
	mm.add_theme_constant_override("margin_top", 4)
	mm.add_theme_constant_override("margin_bottom", 4)
	money_panel.add_child(mm)
	var mhb := HBoxContainer.new()
	mhb.alignment = BoxContainer.ALIGNMENT_CENTER
	mhb.add_theme_constant_override("separation", 4)
	mm.add_child(mhb)
	if _coin_tex != null:
		var ctr := TextureRect.new()
		ctr.texture = _coin_tex
		ctr.custom_minimum_size = Vector2(18, 18)
		ctr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ctr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		mhb.add_child(ctr)
	_money_lbl = Label.new()
	_money_lbl.text = "$4"
	_money_lbl.add_theme_font_size_override("font_size", 16)
	_money_lbl.add_theme_color_override("font_color", ChessTheme.GOLD_BRIGHT)
	mhb.add_child(_money_lbl)

	var menu_btn := Button.new()
	menu_btn.text = "Menu"
	menu_btn.custom_minimum_size = Vector2(64, 38)
	menu_btn.pressed.connect(func(): main_menu_requested.emit())
	_controls_flow.add_child(menu_btn)

	_map_btn = Button.new()
	_map_btn.text = "🗺 Map"
	_map_btn.clip_text = true
	_map_btn.custom_minimum_size = Vector2(82, 38)
	_map_btn.pressed.connect(func(): open_map_requested.emit())
	_controls_flow.add_child(_map_btn)

	_reroll_btn = Button.new()
	_reroll_btn.text = "Reroll $3"
	_reroll_btn.clip_text = true
	_reroll_btn.custom_minimum_size = Vector2(96, 38)
	ChessTheme.style_gold_button(_reroll_btn, 9)
	_reroll_btn.pressed.connect(_on_reroll_pressed)
	_controls_flow.add_child(_reroll_btn)

	_next_btn = Button.new()
	_next_btn.text = "Play →"
	_next_btn.clip_text = true
	_next_btn.custom_minimum_size = Vector2(132, 38)
	_next_btn.add_theme_font_size_override("font_size", 14)
	ChessTheme.style_primary_button(_next_btn, 9)
	_next_btn.pressed.connect(func(): next_battle_requested.emit())
	_controls_flow.add_child(_next_btn)

	# --- 2. Placement / Warning Banner ---
	_placement_banner = PanelContainer.new()
	_placement_banner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_placement_banner.visible = false
	root.add_child(_placement_banner)
	var pm := MarginContainer.new()
	pm.add_theme_constant_override("margin_left", 10)
	pm.add_theme_constant_override("margin_right", 10)
	pm.add_theme_constant_override("margin_top", 6)
	pm.add_theme_constant_override("margin_bottom", 6)
	_placement_banner.add_child(pm)
	var phb := HBoxContainer.new()
	phb.add_theme_constant_override("separation", 8)
	pm.add_child(phb)
	_placement_lbl = Label.new()
	_placement_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_placement_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_placement_lbl.add_theme_font_size_override("font_size", 12)
	_placement_lbl.add_theme_color_override("font_color", ChessTheme.GOLD_BRIGHT)
	phb.add_child(_placement_lbl)
	var cancel_btn := Button.new()
	cancel_btn.text = "Cancel"
	cancel_btn.custom_minimum_size = Vector2(68, 34)
	cancel_btn.pressed.connect(func():
		_pending_offer_idx = -1
		_pending_buyback_idx = -1
		_warning_msg = ""
		refresh()
	)
	phb.add_child(cancel_btn)

	# --- 3. Pinned Interactive 2x8 Starting Chessboard ---
	var army_section := VBoxContainer.new()
	army_section.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	army_section.add_theme_constant_override("separation", 4)
	root.add_child(army_section)

	_army_hdr_lbl = Label.new()
	_army_hdr_lbl.text = "♟  YOUR STARTING BOARD"
	_army_hdr_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_army_hdr_lbl.add_theme_font_size_override("font_size", 11)
	_army_hdr_lbl.add_theme_color_override("font_color", ChessTheme.TEXT_CREAM)
	army_section.add_child(_army_hdr_lbl)

	var army_board_frame := PanelContainer.new()
	army_board_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	army_board_frame.add_theme_stylebox_override("panel", ChessTheme.make_card_style(Color(0.16, 0.11, 0.08), Color(0.76, 0.60, 0.30), 10, 2, 6))
	army_section.add_child(army_board_frame)

	var am := MarginContainer.new()
	am.add_theme_constant_override("margin_left", 8)
	am.add_theme_constant_override("margin_right", 8)
	am.add_theme_constant_override("margin_top", 6)
	am.add_theme_constant_override("margin_bottom", 6)
	army_board_frame.add_child(am)

	var avb := VBoxContainer.new()
	avb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	avb.add_theme_constant_override("separation", 5)
	am.add_child(avb)

	_army_grid = GridContainer.new()
	_army_grid.columns = 8
	_army_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_army_grid.add_theme_constant_override("h_separation", 3)
	_army_grid.add_theme_constant_override("v_separation", 3)
	avb.add_child(_army_grid)

	var insp_bar := PanelContainer.new()
	insp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	insp_bar.add_theme_stylebox_override("panel", ChessTheme.make_card_style(ChessTheme.BG_INSET, ChessTheme.BORDER_SUBTLE, 6, 1, 0))
	avb.add_child(insp_bar)
	var im := MarginContainer.new()
	im.add_theme_constant_override("margin_left", 8)
	im.add_theme_constant_override("margin_right", 8)
	im.add_theme_constant_override("margin_top", 4)
	im.add_theme_constant_override("margin_bottom", 4)
	insp_bar.add_child(im)

	_inspector_lbl = Label.new()
	_inspector_lbl.text = "Tap any piece or card to see what it does."
	_inspector_lbl.add_theme_font_size_override("font_size", 11)
	_inspector_lbl.add_theme_color_override("font_color", ChessTheme.TEXT_PRIMARY)
	_inspector_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	im.add_child(_inspector_lbl)

	# --- 4. Armory Category Tabs Bar ([ ✚ Buyback ] • [ ♛ Pieces ] • [ ◈ Relics ] • [ ❖ Equipped ]) ---
	_shop_tab_bar = HBoxContainer.new()
	_shop_tab_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_shop_tab_bar.add_theme_constant_override("separation", 5)
	root.add_child(_shop_tab_bar)

	_tab_buyback_btn = Button.new()
	_tab_buyback_btn.text = "✚ Buyback (0)"
	_tab_buyback_btn.visible = false
	_tab_buyback_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_buyback_btn.custom_minimum_size = Vector2(0, 38)
	_tab_buyback_btn.add_theme_font_size_override("font_size", 12)
	_tab_buyback_btn.pressed.connect(func(): set_active_tab(ShopTab.BUYBACK))
	_shop_tab_bar.add_child(_tab_buyback_btn)

	_tab_pieces_btn = Button.new()
	_tab_pieces_btn.text = "♛ Pieces (4)"
	_tab_pieces_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_pieces_btn.custom_minimum_size = Vector2(0, 38)
	_tab_pieces_btn.add_theme_font_size_override("font_size", 12)
	_tab_pieces_btn.pressed.connect(func(): set_active_tab(ShopTab.PIECES))
	_shop_tab_bar.add_child(_tab_pieces_btn)

	_tab_relics_btn = Button.new()
	_tab_relics_btn.text = "◈ Relics (2)"
	_tab_relics_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_relics_btn.custom_minimum_size = Vector2(0, 38)
	_tab_relics_btn.add_theme_font_size_override("font_size", 12)
	_tab_relics_btn.pressed.connect(func(): set_active_tab(ShopTab.RELICS))
	_shop_tab_bar.add_child(_tab_relics_btn)

	_tab_equipped_btn = Button.new()
	_tab_equipped_btn.text = "❖ Equipped (0/5)"
	_tab_equipped_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_equipped_btn.custom_minimum_size = Vector2(0, 38)
	_tab_equipped_btn.add_theme_font_size_override("font_size", 12)
	_tab_equipped_btn.pressed.connect(func(): set_active_tab(ShopTab.EQUIPPED))
	_shop_tab_bar.add_child(_tab_equipped_btn)

	# --- 5. Touch-Scrollable Active Tab Content Area ---
	_tab_scroll = ChessTheme.TouchScrollContainer.new()
	_tab_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(_tab_scroll)

	var shelf_wrap := VBoxContainer.new()
	shelf_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shelf_wrap.add_theme_constant_override("separation", 8)
	_tab_scroll.add_child(shelf_wrap)

	# Tab 0: Casualty Ward (75% Buyback of Fallen Advanced Pieces!)
	_buyback_col = VBoxContainer.new()
	_buyback_col.visible = false
	_buyback_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_buyback_col.add_theme_constant_override("separation", 6)
	shelf_wrap.add_child(_buyback_col)

	_buyback_hdr = Label.new()
	_buyback_hdr.text = "Lost last match — buy back now or lose forever"
	_buyback_hdr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_buyback_hdr.add_theme_font_size_override("font_size", 12)
	_buyback_hdr.add_theme_color_override("font_color", ChessTheme.CRIMSON_BRIGHT)
	_buyback_col.add_child(_buyback_hdr)

	_buyback_shelf = GridContainer.new()
	_buyback_shelf.columns = 4
	_buyback_shelf.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_buyback_shelf.add_theme_constant_override("h_separation", 8)
	_buyback_shelf.add_theme_constant_override("v_separation", 8)
	_buyback_col.add_child(_buyback_shelf)

	# Tab 1: Pieces Shelf
	_pieces_col = VBoxContainer.new()
	_pieces_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pieces_col.add_theme_constant_override("separation", 6)
	shelf_wrap.add_child(_pieces_col)

	_pieces_hdr = Label.new()
	_pieces_hdr.visible = false
	_pieces_hdr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_pieces_hdr.add_theme_font_size_override("font_size", 12)
	_pieces_hdr.add_theme_color_override("font_color", ChessTheme.GOLD_BRIGHT)
	_pieces_col.add_child(_pieces_hdr)

	_pieces_shelf = GridContainer.new()
	_pieces_shelf.columns = 4
	_pieces_shelf.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pieces_shelf.add_theme_constant_override("h_separation", 8)
	_pieces_shelf.add_theme_constant_override("v_separation", 8)
	_pieces_col.add_child(_pieces_shelf)

	# Tab 2: Passive Relics For Sale
	_rel_col = VBoxContainer.new()
	_rel_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rel_col.add_theme_constant_override("separation", 6)
	shelf_wrap.add_child(_rel_col)

	_passives_shelf = GridContainer.new()
	_passives_shelf.columns = 2
	_passives_shelf.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_passives_shelf.add_theme_constant_override("h_separation", 10)
	_passives_shelf.add_theme_constant_override("v_separation", 10)
	_rel_col.add_child(_passives_shelf)

	# Tab 3: Equipped Relics Tray
	_equipped_col = VBoxContainer.new()
	_equipped_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_equipped_col.add_theme_constant_override("separation", 6)
	shelf_wrap.add_child(_equipped_col)

	_passives_hdr = Label.new()
	_passives_hdr.text = "Max 5 Relics  •  Sell for 50% Gold"
	_passives_hdr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_passives_hdr.add_theme_font_size_override("font_size", 11)
	_passives_hdr.add_theme_color_override("font_color", ChessTheme.TEXT_MUTED)
	_equipped_col.add_child(_passives_hdr)

	_passives_box = GridContainer.new()
	_passives_box.columns = 5
	_passives_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_passives_box.add_theme_constant_override("h_separation", 8)
	_passives_box.add_theme_constant_override("v_separation", 8)
	_equipped_col.add_child(_passives_box)


func _apply_responsive_metrics() -> void:
	if _outer_margin == null:
		return
	var w := size.x if size.x > 0.0 else 1360.0
	var compact := w < 860.0
	var phone := w < 560.0

	var pad_h := 8 if phone else (14 if compact else 24)
	_outer_margin.add_theme_constant_override("margin_left", pad_h)
	_outer_margin.add_theme_constant_override("margin_right", pad_h)
	_outer_margin.add_theme_constant_override("margin_top", 8 if phone else 14)
	_outer_margin.add_theme_constant_override("margin_bottom", 8 if phone else 14)

	_header_box.vertical = compact
	_shop_title_lbl.add_theme_font_size_override("font_size", 15 if phone else 20)
	_next_desc_lbl.visible = false

	var offer_cnt := 3 if is_starter_draft else 4
	if phone:
		_buyback_shelf.columns = 1 if w < 350.0 else 2
		_pieces_shelf.columns = 1 if w < 350.0 else 2
		_passives_shelf.columns = 1
		_passives_box.columns = 1 if w < 350.0 else 2
	elif compact:
		_buyback_shelf.columns = 2
		_pieces_shelf.columns = 2
		_passives_shelf.columns = 2
		_passives_box.columns = 3
	else:
		_buyback_shelf.columns = 4
		_pieces_shelf.columns = offer_cnt
		_passives_shelf.columns = 2
		_passives_box.columns = 5

	_update_tab_visibility()


func _update_tab_visibility() -> void:
	if _shop_tab_bar == null:
		return
	if is_starter_draft:
		_shop_tab_bar.visible = false
		_buyback_col.visible = false
		_pieces_col.visible = true
		_rel_col.visible = false
		_equipped_col.visible = false
	else:
		_shop_tab_bar.visible = true
		var has_fallen := (run_state != null and not run_state.fallen_pieces.is_empty())
		_tab_buyback_btn.visible = has_fallen
		if not has_fallen and _active_tab == ShopTab.BUYBACK:
			_active_tab = ShopTab.PIECES
		ChessTheme.style_tab_button(_tab_buyback_btn, _active_tab == ShopTab.BUYBACK, 9)
		ChessTheme.style_tab_button(_tab_pieces_btn, _active_tab == ShopTab.PIECES, 9)
		ChessTheme.style_tab_button(_tab_relics_btn, _active_tab == ShopTab.RELICS, 9)
		ChessTheme.style_tab_button(_tab_equipped_btn, _active_tab == ShopTab.EQUIPPED, 9)
		_buyback_col.visible = (_active_tab == ShopTab.BUYBACK)
		_pieces_col.visible = (_active_tab == ShopTab.PIECES)
		_rel_col.visible = (_active_tab == ShopTab.RELICS)
		_equipped_col.visible = (_active_tab == ShopTab.EQUIPPED)


func _active_offers() -> Array[Dictionary]:
	return run_state.starter_pieces if is_starter_draft else run_state.shop_pieces


func _format_abilities_explanation(mask: int) -> String:
	var parts: PackedStringArray = []
	for b in RoguelikeData.get_ability_list(mask):
		var info: Dictionary = RoguelikeData.ABILITIES[b]
		parts.append("%s: %s" % [info["name"], info["desc"]])
	return "  •  ".join(parts)


func _make_ability_pill(ab_bit: int, phone: bool) -> PanelContainer:
	var ab_info: Dictionary = RoguelikeData.ABILITIES[ab_bit]
	var col: Color = ab_info["color"]
	var pill := PanelContainer.new()
	pill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_theme_stylebox_override("panel", ChessTheme.make_card_style(Color(0.08, 0.09, 0.13, 0.85), Color(col.r, col.g, col.b, 0.45), 7, 1, 0))
	var pm := MarginContainer.new()
	pm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pm.add_theme_constant_override("margin_left", 6)
	pm.add_theme_constant_override("margin_right", 6)
	pm.add_theme_constant_override("margin_top", 3)
	pm.add_theme_constant_override("margin_bottom", 3)
	pill.add_child(pm)
	var hb := HBoxContainer.new()
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 4)
	pm.add_child(hb)
	var itex: Texture2D = _ability_icons.get(ab_bit, null)
	if itex != null:
		var itr := TextureRect.new()
		itr.texture = itex
		itr.custom_minimum_size = Vector2(15, 15)
		itr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		itr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		itr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(itr)
	var lbl := Label.new()
	lbl.text = "%s · %s" % [ab_info["name"], ab_info["short"]]
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.add_theme_font_size_override("font_size", 10 if phone else 11)
	lbl.add_theme_color_override("font_color", col)
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(lbl)
	return pill


func refresh() -> void:
	if run_state == null:
		return

	_apply_responsive_metrics()
	_money_lbl.text = "$%d" % run_state.money

	var enc := run_state.get_current_encounter()
	var reset_hint := ""
	if not is_starter_draft:
		if run_state.last_trophy_reset_triggered and run_state.count_upgraded_roster_pieces() == 0:
			reset_hint = "  •  ♻ Board Reset! Rebuild your army"
		elif run_state.game_number >= 28 and run_state.game_number <= 32:
			var left_to_rst := 32 - run_state.game_number + 1
			reset_hint = "  •  ⚠ Resets in %d match%s" % [left_to_rst, "" if left_to_rst == 1 else "es"]
	_army_hdr_lbl.text = "♟  YOUR BOARD" + reset_hint

	if is_starter_draft:
		_shop_title_lbl.text = "PICK 3 FREE UPGRADES"
		var left := run_state.get_unplaced_starter_count()
		_next_enc_lbl.text = ("Tap a green square to place (%d left)" % left) if left > 0 else "Ready! Tap Start when set."
		_next_enc_lbl.add_theme_color_override("font_color", ChessTheme.GOLD_BRIGHT if left > 0 else ChessTheme.EMERALD_BRIGHT)
		_reroll_btn.visible = false
		_next_btn.text = ("Skip (%d) →" % left) if left > 0 else "Start →"
	else:
		_shop_title_lbl.text = "ARMORY  •  Sq %d/64" % run_state.game_number
		var prefix := "⚔ Boss: " if enc["is_boss"] else "Next: "
		_next_enc_lbl.text = "%s%s  •  Win +$%d" % [prefix, enc["title"], enc["base_reward"]]
		_next_enc_lbl.add_theme_color_override("font_color", ChessTheme.CRIMSON_BRIGHT if enc["is_boss"] else ChessTheme.TEXT_MUTED)
		_buyback_hdr.text = "Lost last match — buy back now or lose forever"
		_reroll_btn.visible = true
		var rcost := run_state.get_current_reroll_cost()
		_reroll_btn.text = "Reroll FREE" if rcost == 0 else ("Reroll $%d" % rcost)
		_reroll_btn.disabled = run_state.money < rcost
		_next_btn.text = "Play #%d →" % run_state.game_number

		var unreclaimed := run_state.get_unreclaimed_fallen_count()
		var avail_p := 0
		for op in run_state.shop_pieces:
			if not op["sold"]:
				avail_p += 1
		var avail_r := 0
		for rp in run_state.shop_passives:
			if not rp["sold"]:
				avail_r += 1
		_tab_buyback_btn.text = "✚ Rescue (%d)" % unreclaimed
		_tab_pieces_btn.text = "♛ Pieces (%d)" % avail_p
		_tab_relics_btn.text = "◈ Relics (%d)" % avail_r
		_tab_equipped_btn.text = "❖ Owned (%d/5)" % run_state.passives.size()

	_update_tab_visibility()

	var offers := _active_offers()
	if not _warning_msg.is_empty():
		_placement_banner.visible = true
		_placement_banner.add_theme_stylebox_override("panel", ChessTheme.make_card_style(Color(0.34, 0.11, 0.13), ChessTheme.CRIMSON_BRIGHT, 10, 2, 4))
		_placement_lbl.text = _warning_msg
	else:
		_placement_banner.visible = false

	if _pending_buyback_idx != -1 and _pending_buyback_idx < run_state.fallen_pieces.size():
		var fp: Dictionary = run_state.fallen_pieces[_pending_buyback_idx]
		var fpname := RoguelikeData.get_piece_display_name(int(fp["type"]), int(fp["abilities"]))
		_inspector_lbl.text = "▶ Tap a green square to place %s  •  %s" % [fpname, _format_abilities_explanation(int(fp["abilities"]))]
		_inspector_lbl.add_theme_color_override("font_color", ChessTheme.GOLD_BRIGHT)
	elif _pending_offer_idx != -1 and _pending_offer_idx < offers.size():
		var off: Dictionary = offers[_pending_offer_idx]
		var pname := RoguelikeData.get_piece_display_name(off["type"], off["abilities"])
		_inspector_lbl.text = "▶ Tap a green square for %s  •  %s" % [pname, _format_abilities_explanation(int(off["abilities"]))]
		_inspector_lbl.add_theme_color_override("font_color", ChessTheme.GOLD_BRIGHT)
	elif _swap_first_sq != -1:
		_inspector_lbl.text = "▶ Tap another square in the same row to swap."
		_inspector_lbl.add_theme_color_override("font_color", ChessTheme.GOLD_BRIGHT)
	else:
		_inspector_lbl.text = "Tap any piece or card to see its details."
		_inspector_lbl.add_theme_color_override("font_color", ChessTheme.TEXT_MUTED)

	if not is_starter_draft:
		_rebuild_buyback_cards()
		_rebuild_equipped_passives()
		_rebuild_passive_cards()
	_rebuild_piece_cards()
	_rebuild_army_grid()
	_tab_scroll.scroll_vertical = 0


func _rebuild_buyback_cards() -> void:
	for c in _buyback_shelf.get_children():
		c.queue_free()

	var w := size.x if size.x > 0.0 else 1360.0
	var phone := w < 560.0

	for i in range(run_state.fallen_pieces.size()):
		var fp: Dictionary = run_state.fallen_pieces[i]
		var rar: int = int(fp["rarity"])
		var rinfo: Dictionary = RoguelikeData.RARITY_INFO[rar]
		var is_reclaimed: bool = fp.get("reclaimed", false)
		var is_anchored: bool = fp.get("soul_anchored", false)
		var is_sel := (i == _pending_buyback_idx)
		var border_col: Color = ChessTheme.GOLD_BRIGHT if (is_sel or is_anchored) else rinfo["color"]

		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", ChessTheme.make_card_style(rinfo["bg"], border_col, 12, 2, 6))
		var full_rule := "%s — %s" % [
			RoguelikeData.get_piece_display_name(int(fp["type"]), int(fp["abilities"])),
			_format_abilities_explanation(int(fp["abilities"]))
		]
		card.tooltip_text = full_rule
		card.mouse_entered.connect(func():
			_inspector_lbl.text = full_rule
			_inspector_lbl.add_theme_color_override("font_color", ChessTheme.TEXT_PRIMARY)
		)
		_buyback_shelf.add_child(card)

		var m := MarginContainer.new()
		var cpad := 8 if phone else 10
		m.add_theme_constant_override("margin_left", cpad)
		m.add_theme_constant_override("margin_right", cpad)
		m.add_theme_constant_override("margin_top", cpad)
		m.add_theme_constant_override("margin_bottom", cpad)
		card.add_child(m)

		var vb := VBoxContainer.new()
		vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vb.add_theme_constant_override("separation", 5)
		m.add_child(vb)

		var sq_str := ChessEngine.sq_to_algebraic(int(fp["origin_sq"])).to_upper()
		var rlbl := Label.new()
		rlbl.text = ("FREE RESCUE • %s" % sq_str) if is_anchored else ("%s • %s" % [rinfo["name"].to_upper(), sq_str])
		rlbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		rlbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rlbl.add_theme_font_size_override("font_size", 10)
		rlbl.add_theme_color_override("font_color", ChessTheme.EMERALD_BRIGHT if is_anchored else rinfo["color"])
		vb.add_child(rlbl)

		var ptex: Texture2D = _piece_textures.get(int(fp["type"]), null)
		if ptex != null:
			var tr := TextureRect.new()
			tr.texture = ptex
			var pdim := 50.0 if phone else 60.0
			tr.custom_minimum_size = Vector2(pdim, pdim)
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			tr.modulate = Color(1, 1, 1, 0.35) if is_reclaimed else Color.WHITE
			vb.add_child(tr)

		var title := Label.new()
		title.text = ChessEngine.piece_name(int(fp["type"]))
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		title.add_theme_font_size_override("font_size", 14 if phone else 15)
		title.add_theme_color_override("font_color", ChessTheme.TEXT_PRIMARY)
		vb.add_child(title)

		for ab_bit in RoguelikeData.get_ability_list(int(fp["abilities"])):
			vb.add_child(_make_ability_pill(ab_bit, phone))

		var spacer := Control.new()
		spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
		vb.add_child(spacer)

		var cost := int(fp["buyback_cost"])
		var btn := Button.new()
		btn.clip_text = true
		btn.custom_minimum_size = Vector2(0, 38 if phone else 40)
		if is_reclaimed:
			btn.text = "SAVED"
			btn.disabled = true
		elif is_sel:
			btn.text = "Tap Green Square ↑"
			ChessTheme.style_gold_button(btn, 9)
		else:
			btn.text = "Rescue FREE" if cost == 0 else ("Rescue $%d" % cost)
			btn.disabled = run_state.money < cost
			if not btn.disabled:
				if cost == 0:
					ChessTheme.style_gold_button(btn, 9)
				else:
					ChessTheme.style_primary_button(btn, 9)

		var idx_copy := i
		btn.pressed.connect(func():
			_pending_offer_idx = -1
			_swap_first_sq = -1
			_warning_msg = ""
			if run_state.can_auto_reclaim_to_origin(idx_copy):
				if run_state.buyback_fallen_piece(idx_copy):
					_pending_buyback_idx = -1
					purchase_sfx.emit()
					if run_state.get_unreclaimed_fallen_count() == 0:
						_active_tab = ShopTab.PIECES
					refresh()
			else:
				_pending_buyback_idx = -1 if _pending_buyback_idx == idx_copy else idx_copy
				refresh()
		)
		vb.add_child(btn)


func _rebuild_equipped_passives() -> void:
	for c in _passives_box.get_children():
		c.queue_free()

	for i in range(RunState.MAX_PASSIVES):
		if i < run_state.passives.size():
			var pid: String = run_state.passives[i]
			var pdata: Dictionary = RoguelikeData.PASSIVES[pid]
			var rinfo: Dictionary = RoguelikeData.RARITY_INFO[pdata["rarity"]]
			var card := PanelContainer.new()
			card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			card.add_theme_stylebox_override("panel", ChessTheme.make_card_style(rinfo["bg"], rinfo["color"], 10, 2, 4))
			var full_r := "%s — %s" % [pdata["name"], pdata["desc"]]
			card.tooltip_text = full_r
			card.mouse_entered.connect(func():
				_inspector_lbl.text = full_r
				_inspector_lbl.add_theme_color_override("font_color", ChessTheme.TEXT_PRIMARY)
			)
			_passives_box.add_child(card)

			var m := MarginContainer.new()
			m.add_theme_constant_override("margin_left", 10)
			m.add_theme_constant_override("margin_right", 10)
			m.add_theme_constant_override("margin_top", 8)
			m.add_theme_constant_override("margin_bottom", 8)
			card.add_child(m)

			var vb := VBoxContainer.new()
			vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			vb.add_theme_constant_override("separation", 4)
			m.add_child(vb)

			var nlbl := Label.new()
			nlbl.text = pdata["name"]
			nlbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			nlbl.add_theme_font_size_override("font_size", 13)
			nlbl.add_theme_color_override("font_color", rinfo["color"])
			vb.add_child(nlbl)

			var dlbl := Label.new()
			dlbl.text = pdata.get("short_desc", pdata["desc"])
			dlbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			dlbl.add_theme_font_size_override("font_size", 11)
			dlbl.add_theme_color_override("font_color", ChessTheme.TEXT_MUTED)
			vb.add_child(dlbl)

			var refund := maxi(1, int(floor(float(pdata["cost"]) * 0.5)))
			var sell_btn := Button.new()
			sell_btn.text = "Sell +$%d" % refund
			sell_btn.clip_text = true
			sell_btn.custom_minimum_size = Vector2(0, 34)
			sell_btn.add_theme_font_size_override("font_size", 12)
			ChessTheme.style_danger_button(sell_btn, 8)
			sell_btn.pressed.connect(func():
				run_state.sell_passive(pid)
				purchase_sfx.emit()
				refresh()
			)
			vb.add_child(sell_btn)
		else:
			var empty_card := PanelContainer.new()
			empty_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			empty_card.custom_minimum_size = Vector2(0, 68)
			empty_card.add_theme_stylebox_override("panel", ChessTheme.make_card_style(ChessTheme.BG_INSET, ChessTheme.BORDER_SUBTLE, 10, 1, 0))
			_passives_box.add_child(empty_card)
			var elbl := Label.new()
			elbl.text = "Empty Slot"
			elbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			elbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			elbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			elbl.add_theme_font_size_override("font_size", 11)
			elbl.add_theme_color_override("font_color", Color(0.40, 0.44, 0.52))
			empty_card.add_child(elbl)


func _rebuild_piece_cards() -> void:
	for c in _pieces_shelf.get_children():
		c.queue_free()

	var w := size.x if size.x > 0.0 else 1360.0
	var phone := w < 560.0

	var offers := _active_offers()
	for i in range(offers.size()):
		var offer: Dictionary = offers[i]
		var rar: int = offer["rarity"]
		var rinfo: Dictionary = RoguelikeData.RARITY_INFO[rar]
		var is_selected := (i == _pending_offer_idx)
		var border_col: Color = ChessTheme.GOLD_BRIGHT if is_selected else rinfo["color"]

		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", ChessTheme.make_card_style(rinfo["bg"], border_col, 12, 3 if is_selected else 2, 6))
		var full_rule := "%s — %s" % [
			RoguelikeData.get_piece_display_name(int(offer["type"]), int(offer["abilities"])),
			_format_abilities_explanation(int(offer["abilities"]))
		]
		card.tooltip_text = full_rule
		card.mouse_entered.connect(func():
			_inspector_lbl.text = full_rule
			_inspector_lbl.add_theme_color_override("font_color", ChessTheme.TEXT_PRIMARY)
		)
		_pieces_shelf.add_child(card)

		var m := MarginContainer.new()
		var cpad := 8 if phone else 10
		m.add_theme_constant_override("margin_left", cpad)
		m.add_theme_constant_override("margin_right", cpad)
		m.add_theme_constant_override("margin_top", cpad)
		m.add_theme_constant_override("margin_bottom", cpad)
		card.add_child(m)

		var vb := VBoxContainer.new()
		vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vb.add_theme_constant_override("separation", 5)
		m.add_child(vb)

		var rlbl := Label.new()
		rlbl.text = rinfo["name"].to_upper()
		rlbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		rlbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rlbl.add_theme_font_size_override("font_size", 10)
		rlbl.add_theme_color_override("font_color", rinfo["color"])
		vb.add_child(rlbl)

		var ptex: Texture2D = _piece_textures.get(offer["type"], null)
		if ptex != null:
			var tr := TextureRect.new()
			tr.texture = ptex
			var pdim := 52.0 if phone else 64.0
			tr.custom_minimum_size = Vector2(pdim, pdim)
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			tr.modulate = Color(1, 1, 1, 0.35) if offer["sold"] else Color.WHITE
			vb.add_child(tr)

		var title := Label.new()
		title.text = ChessEngine.piece_name(offer["type"])
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		title.add_theme_font_size_override("font_size", 14 if phone else 16)
		title.add_theme_color_override("font_color", ChessTheme.TEXT_PRIMARY)
		vb.add_child(title)

		for ab_bit in RoguelikeData.get_ability_list(offer["abilities"]):
			vb.add_child(_make_ability_pill(ab_bit, phone))

		var spacer := Control.new()
		spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
		vb.add_child(spacer)

		var buy_btn := Button.new()
		buy_btn.clip_text = true
		buy_btn.custom_minimum_size = Vector2(0, 38 if phone else 40)
		if offer["sold"]:
			buy_btn.text = "PLACED" if is_starter_draft else "SOLD"
			buy_btn.disabled = true
		elif is_starter_draft:
			buy_btn.text = "Tap Green Square ↑" if is_selected else "Select (FREE)"
			if is_selected:
				ChessTheme.style_gold_button(buy_btn, 9)
			else:
				ChessTheme.style_primary_button(buy_btn, 9)
		else:
			buy_btn.text = "Tap Green Square ↑" if is_selected else ("Buy  $%d" % offer["cost"])
			buy_btn.disabled = run_state.money < int(offer["cost"])
			if is_selected:
				ChessTheme.style_gold_button(buy_btn, 9)
			elif not buy_btn.disabled:
				ChessTheme.style_primary_button(buy_btn, 9)
		var idx_copy := i
		buy_btn.pressed.connect(func():
			_swap_first_sq = -1
			_warning_msg = ""
			_pending_offer_idx = -1 if _pending_offer_idx == idx_copy else idx_copy
			refresh()
		)
		vb.add_child(buy_btn)


func _rebuild_passive_cards() -> void:
	for c in _passives_shelf.get_children():
		c.queue_free()

	var w := size.x if size.x > 0.0 else 1360.0
	var phone := w < 560.0

	for i in range(run_state.shop_passives.size()):
		var offer: Dictionary = run_state.shop_passives[i]
		var rinfo: Dictionary = RoguelikeData.RARITY_INFO[offer["rarity"]]

		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", ChessTheme.make_card_style(rinfo["bg"], rinfo["color"], 12, 2, 6))
		var full_r := "%s — %s" % [offer["name"], offer["desc"]]
		card.tooltip_text = full_r
		card.mouse_entered.connect(func():
			_inspector_lbl.text = full_r
			_inspector_lbl.add_theme_color_override("font_color", ChessTheme.TEXT_PRIMARY)
		)
		_passives_shelf.add_child(card)

		var m := MarginContainer.new()
		m.add_theme_constant_override("margin_left", 12)
		m.add_theme_constant_override("margin_right", 12)
		m.add_theme_constant_override("margin_top", 10)
		m.add_theme_constant_override("margin_bottom", 10)
		card.add_child(m)

		var outer_box := BoxContainer.new()
		outer_box.vertical = phone
		outer_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		outer_box.add_theme_constant_override("separation", 8)
		m.add_child(outer_box)

		var top_hb := HBoxContainer.new()
		top_hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top_hb.add_theme_constant_override("separation", 10)
		outer_box.add_child(top_hb)

		if _relic_tex != null:
			var rtr := TextureRect.new()
			rtr.texture = _relic_tex
			rtr.custom_minimum_size = Vector2(40, 40)
			rtr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			rtr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			rtr.modulate = Color(1, 1, 1, 0.35) if offer["sold"] else rinfo["color"]
			top_hb.add_child(rtr)

		var vb := VBoxContainer.new()
		vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vb.add_theme_constant_override("separation", 2)
		top_hb.add_child(vb)

		var tag_lbl := Label.new()
		tag_lbl.text = "%s • %s" % [offer["tag"], rinfo["name"].to_upper()]
		tag_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tag_lbl.add_theme_font_size_override("font_size", 10)
		tag_lbl.add_theme_color_override("font_color", rinfo["color"])
		vb.add_child(tag_lbl)

		var nlbl := Label.new()
		nlbl.text = offer["name"]
		nlbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		nlbl.add_theme_font_size_override("font_size", 14)
		nlbl.add_theme_color_override("font_color", ChessTheme.TEXT_PRIMARY)
		vb.add_child(nlbl)

		var dlbl := Label.new()
		dlbl.text = offer.get("short_desc", offer["desc"])
		dlbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		dlbl.add_theme_font_size_override("font_size", 12)
		dlbl.add_theme_color_override("font_color", ChessTheme.TEXT_CREAM)
		vb.add_child(dlbl)

		var buy_btn := Button.new()
		buy_btn.clip_text = true
		buy_btn.custom_minimum_size = Vector2(0 if phone else 96, 38)
		if phone:
			buy_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		else:
			buy_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var slots_full := run_state.passives.size() >= RunState.MAX_PASSIVES
		if offer["sold"]:
			buy_btn.text = "OWNED"
			buy_btn.disabled = true
		elif slots_full:
			buy_btn.text = "Full (5/5)"
			buy_btn.disabled = true
		else:
			buy_btn.text = "Buy  $%d" % offer["cost"]
			buy_btn.disabled = run_state.money < int(offer["cost"])
			if not buy_btn.disabled:
				ChessTheme.style_primary_button(buy_btn, 9)
		var idx_copy := i
		buy_btn.pressed.connect(func():
			if run_state.buy_passive(idx_copy):
				purchase_sfx.emit()
				refresh()
		)
		outer_box.add_child(buy_btn)


func _rebuild_army_grid() -> void:
	for c in _army_grid.get_children():
		c.queue_free()

	var by_sq: Dictionary = {}
	for slot in run_state.player_roster:
		by_sq[int(slot["sq"])] = slot

	var offers := _active_offers()
	var placing_type := ChessEngine.EMPTY
	if _pending_buyback_idx != -1 and _pending_buyback_idx < run_state.fallen_pieces.size():
		placing_type = int(run_state.fallen_pieces[_pending_buyback_idx]["type"])
	elif _pending_offer_idx != -1 and _pending_offer_idx < offers.size():
		placing_type = int(offers[_pending_offer_idx]["type"])

	var w := size.x if size.x > 0.0 else 1360.0
	var phone := w < 560.0
	var tile_h := 50.0 if phone else 76.0
	var icon_sz := 26.0 if phone else 42.0

	var order: Array[int] = [8, 9, 10, 11, 12, 13, 14, 15, 0, 1, 2, 3, 4, 5, 6, 7]
	for sq in order:
		var slot: Dictionary = by_sq.get(sq, {"sq": sq, "type": ChessEngine.EMPTY, "abilities": 0, "rarity": 0})
		var rar: int = slot["rarity"]
		var rinfo: Dictionary = RoguelikeData.RARITY_INFO[rar]
		var is_swap_sel := (sq == _swap_first_sq)
		var is_placing := (placing_type != ChessEngine.EMPTY)
		var can_place_here := is_placing and run_state.can_replace_square_with_type(sq, placing_type)
		var blocked_slot := is_placing and not can_place_here

		var r := sq >> 3
		var f := sq & 7
		var is_light_sq := ((r + f) & 1) == 1
		var base_board_col := ChessTheme.SQ_LIGHT.darkened(0.10) if is_light_sq else ChessTheme.SQ_DARK
		var coord_col := ChessTheme.SQ_DARK.darkened(0.25) if is_light_sq else ChessTheme.SQ_LIGHT

		var bg_col: Color = base_board_col
		var bd_col: Color = rinfo["color"] if rar > 0 else Color(0, 0, 0, 0.25)
		var bw := 3 if rar >= RoguelikeData.RARITY_RARE else (2 if rar > 0 else 1)

		if can_place_here:
			bg_col = base_board_col.lerp(Color(0.18, 0.72, 0.42), 0.46)
			bd_col = Color(0.45, 0.98, 0.62)
			bw = 3
		elif blocked_slot:
			bg_col = base_board_col.darkened(0.52)
			bd_col = Color(0.75, 0.28, 0.28, 0.75)
			bw = 1
		elif is_swap_sel:
			bg_col = base_board_col.lerp(ChessTheme.GOLD, 0.45)
			bd_col = ChessTheme.GOLD_BRIGHT
			bw = 3

		var btn := Button.new()
		btn.clip_contents = true
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, tile_h)
		btn.add_theme_stylebox_override("normal", ChessTheme.make_card_style(bg_col, bd_col, 6, bw, 0))
		btn.add_theme_stylebox_override("hover", ChessTheme.make_card_style(bg_col.lightened(0.10), ChessTheme.GOLD_BRIGHT, 6, 2, 0))
		btn.add_theme_stylebox_override("pressed", ChessTheme.make_card_style(bg_col.darkened(0.10), ChessTheme.GOLD_BRIGHT, 6, 2, 0))
		_army_grid.add_child(btn)

		var vb := VBoxContainer.new()
		vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.alignment = BoxContainer.ALIGNMENT_CENTER
		vb.add_theme_constant_override("separation", 1)
		btn.add_child(vb)
		vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

		var top_row := HBoxContainer.new()
		top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top_row.alignment = BoxContainer.ALIGNMENT_CENTER
		top_row.add_theme_constant_override("separation", 1)
		vb.add_child(top_row)

		var sq_lbl := Label.new()
		sq_lbl.text = ChessEngine.sq_to_algebraic(sq)
		sq_lbl.add_theme_font_size_override("font_size", 8 if phone else 10)
		sq_lbl.add_theme_color_override("font_color", Color(0.85, 0.85, 0.88) if blocked_slot else coord_col)
		top_row.add_child(sq_lbl)

		for ab_bit in RoguelikeData.get_ability_list(slot["abilities"]):
			var itex: Texture2D = _ability_icons.get(ab_bit, null)
			if itex != null:
				var itr := TextureRect.new()
				itr.texture = itex
				var bsz := 10.0 if phone else 14.0
				itr.custom_minimum_size = Vector2(bsz, bsz)
				itr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				itr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				itr.mouse_filter = Control.MOUSE_FILTER_IGNORE
				top_row.add_child(itr)

		var ptex: Texture2D = _piece_textures.get(slot["type"], null)
		if ptex != null:
			var tr := TextureRect.new()
			tr.texture = ptex
			tr.custom_minimum_size = Vector2(icon_sz, icon_sz)
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			tr.modulate = Color(1, 1, 1, 0.45) if blocked_slot else Color.WHITE
			vb.add_child(tr)

		if not phone:
			var nm := Label.new()
			if blocked_slot:
				if int(slot["type"]) == ChessEngine.KING:
					nm.text = "1 KING"
				elif run_state.army_mode == RoguelikeData.ArmyMode.RESTRICTED:
					nm.text = "LOCKED"
				else:
					nm.text = "PAWN"
			else:
				nm.text = ChessEngine.piece_name(slot["type"])
			nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			nm.add_theme_font_size_override("font_size", 10)
			var txt_col: Color = Color(1.0, 0.55, 0.55) if blocked_slot else (rinfo["color"] if rar > 0 else coord_col)
			nm.add_theme_color_override("font_color", txt_col)
			vb.add_child(nm)

		var sq_copy := sq
		var slot_copy := slot.duplicate()
		btn.mouse_entered.connect(func(): _inspect_army_slot(slot_copy))
		btn.pressed.connect(func():
			_inspect_army_slot(slot_copy)
			_on_army_square_clicked(sq_copy)
		)


func _inspect_army_slot(slot: Dictionary) -> void:
	var sq_name := ChessEngine.sq_to_algebraic(slot["sq"]).to_upper()
	var pname := RoguelikeData.get_piece_display_name(slot["type"], slot["abilities"])
	var ab_list := RoguelikeData.get_ability_list(slot["abilities"])
	_inspector_lbl.add_theme_color_override("font_color", ChessTheme.TEXT_PRIMARY)
	if ab_list.is_empty():
		_inspector_lbl.text = "[%s] %s  •  Tap two squares to swap" % [sq_name, pname]
	else:
		_inspector_lbl.text = "[%s] %s  •  %s" % [sq_name, pname, _format_abilities_explanation(int(slot["abilities"]))]


func _on_army_square_clicked(sq: int) -> void:
	if _pending_buyback_idx != -1:
		if run_state.buyback_fallen_piece(_pending_buyback_idx, sq):
			_pending_buyback_idx = -1
			_warning_msg = ""
			purchase_sfx.emit()
			if run_state.get_unreclaimed_fallen_count() == 0:
				_active_tab = ShopTab.PIECES
			refresh()
		else:
			_warning_msg = "Pick a highlighted green square!"
			refresh()
		return

	if _pending_offer_idx != -1:
		var ok := false
		if is_starter_draft:
			ok = run_state.install_starter_piece(_pending_offer_idx, sq)
		else:
			ok = run_state.buy_and_install_piece(_pending_offer_idx, sq)

		if ok:
			_warning_msg = ""
			purchase_sfx.emit()
			if is_starter_draft:
				_pending_offer_idx = -1
				for i in range(run_state.starter_pieces.size()):
					if not run_state.starter_pieces[i]["sold"]:
						_pending_offer_idx = i
						break
			else:
				_pending_offer_idx = -1
			refresh()
		else:
			if run_state.army_mode == RoguelikeData.ArmyMode.RESTRICTED:
				_warning_msg = "Must replace the matching piece type!"
			elif sq >= 8 and run_state.army_mode == RoguelikeData.ArmyMode.NORMAL:
				_warning_msg = "Front row holds Pawns only — tap a green square!"
			else:
				_warning_msg = "Your King cannot be replaced!"
			refresh()
		return

	if _swap_first_sq == -1:
		_swap_first_sq = sq
		_warning_msg = ""
		refresh()
	elif _swap_first_sq == sq:
		_swap_first_sq = -1
		refresh()
	else:
		if not run_state.swap_roster_squares(_swap_first_sq, sq):
			if run_state.army_mode == RoguelikeData.ArmyMode.RESTRICTED:
				_warning_msg = "Classic Slots mode locks starting positions!"
			else:
				_warning_msg = "Swaps must stay in the same row!"
		else:
			_warning_msg = ""
		_swap_first_sq = -1
		refresh()


func _on_reroll_pressed() -> void:
	if run_state.reroll_shop():
		_pending_offer_idx = -1
		_warning_msg = ""
		purchase_sfx.emit()
		refresh()
