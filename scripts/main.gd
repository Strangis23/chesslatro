extends Control

## Main controller for CHESSLATRO's 64-Game Chessboard Campaign + Trophy Cabinet + Classic Chess.

enum AppScreen {
	TITLE,
	BATTLE,
	SHOP,
	CAMPAIGN_MAP,
	TROPHY_CABINET,
}

enum ClassicMode {
	VS_AI_WHITE,
	VS_AI_BLACK,
	LOCAL_2P,
}

enum MobileTab {
	INFO,
	MOVES,
	MENU,
}

enum TitleTab {
	CAMPAIGN,
	CLASSIC,
}

var engine := ChessEngine.new()
var ai := ChessAI.new()
var sfx := SoundFX.new()
var run_state := RunState.new()
var trophy_mgr := TrophyManager.new()

var is_roguelike: bool = true
var current_encounter: Dictionary = {}
var selected_army_mode: int = RoguelikeData.ArmyMode.NORMAL
var selected_speed_cfg: int = RoguelikeData.SpeedConfig.NORMAL

var classic_mode: ClassicMode = ClassicMode.VS_AI_WHITE
var classic_ai_diff: ChessAI.Difficulty = ChessAI.Difficulty.MEDIUM
var auto_flip_2p: bool = false
var _mobile_tab: MobileTab = MobileTab.INFO

# Live Chess Clock state (active when speed_config != NORMAL)
var _clocks_enabled: bool = false
var _white_time_sec: float = 0.0
var _black_time_sec: float = 0.0
var _clock_inc_sec: float = 0.0

var _ai_thread: Thread
var _ai_thinking: bool = false
var _ai_request_id: int = 0
var _pending_payout: Dictionary = {}

# Top-level screen layers
var _safe_root: Control
var _title_layer: Control
var _title_outer_pad: MarginContainer
var _title_card: PanelContainer
var _title_card_margin: MarginContainer
var _title_lbl: Label
var _title_blurb_lbl: Label
var _title_tab: TitleTab = TitleTab.CAMPAIGN
var _title_tab_camp_btn: Button
var _title_tab_classic_btn: Button
var _title_camp_box: VBoxContainer
var _title_classic_box: VBoxContainer
var _title_cfg_open: bool = false
var _title_cfg_toggle_btn: Button
var _title_cfg_card: PanelContainer
var _title_cfg_grid: GridContainer
var _title_mode_opt: OptionButton
var _title_speed_opt: OptionButton
var _title_cfg_desc_lbl: Label
var _title_trophy_btn: Button
var _title_help_btn: Button
var _title_classic_mode_opt: OptionButton
var _title_classic_diff_opt: OptionButton

var _battle_layer: Control
var _shop_view: ShopView
var _campaign_map_view: CampaignMapView
var _trophy_cabinet_view: TrophyCabinetView
var _modal_layer: Control
var _modal_pad: MarginContainer
var _modal_card: PanelContainer
var _modal_card_margin: MarginContainer
var _modal_box: VBoxContainer

# Responsive Battle containers
var _battle_margin: MarginContainer
var _battle_split: BoxContainer
var _board_col: VBoxContainer
var _sidebar_card: PanelContainer
var _mobile_tab_bar: HBoxContainer
var _tab_info_btn: Button
var _tab_moves_btn: Button
var _tab_menu_btn: Button

# Battle UI widgets
var _relic_bar_panel: PanelContainer
var _relic_bar_hbox: HFlowContainer
var _encounter_banner: PanelContainer
var _encounter_title_lbl: Label
var _encounter_sub_lbl: Label
var _run_stats_lbl: Label
var _board_view: BoardView
var _top_icon_tr: TextureRect
var _top_name_lbl: Label
var _top_cap_box: HBoxContainer
var _top_adv_lbl: Label
var _top_clock_panel: PanelContainer
var _top_clock_lbl: Label
var _bot_icon_tr: TextureRect
var _bot_name_lbl: Label
var _bot_cap_box: HBoxContainer
var _bot_adv_lbl: Label
var _bot_clock_panel: PanelContainer
var _bot_clock_lbl: Label

var _status_panel: PanelContainer
var _status_lbl: Label
var _classic_setup_box: VBoxContainer
var _mode_opt: OptionButton
var _diff_opt: OptionButton
var _autoflip_chk: CheckBox

var _inspector_panel: PanelContainer
var _inspector_title: Label
var _inspector_body: Label
var _detonate_btn: Button
var _skip_bonus_btn: Button
var _event_lbl: Label

var _hist_panel: PanelContainer
var _move_list: RichTextLabel
var _actions_section: VBoxContainer
var _undo_btn: Button
var _draw_btn: Button
var _resign_btn: Button
var _mute_btn: Button
var _map_hud_btn: Button
var _new_game_btn: Button
var _menu_btn: Button

var _w_king_tex: Texture2D
var _b_king_tex: Texture2D
var _boss_crown_tex: Texture2D
var _minor_boss_tex: Texture2D
var _coin_tex: Texture2D
var _trophy_textures: Dictionary = {}


func _ready() -> void:
	if OS.has_feature("web_android") or OS.has_feature("web_ios"):
		get_window().content_scale_size = Vector2i(430, 760)
	theme = ChessTheme.build_global_theme()
	_w_king_tex = BoardView.load_texture_safe("res://assets/pieces/w_king.png")
	_b_king_tex = BoardView.load_texture_safe("res://assets/pieces/b_king.png")
	_boss_crown_tex = BoardView.load_texture_safe("res://assets/icons/icon_boss.png")
	_minor_boss_tex = BoardView.load_texture_safe("res://assets/icons/icon_minor_boss.png")
	_coin_tex = BoardView.load_texture_safe("res://assets/icons/icon_midas.png")
	for r in TrophyManager.ORDERED_RANKS:
		var ttex := BoardView.load_texture_safe(TrophyManager.TROPHY_TIERS[r]["icon"])
		if ttex != null:
			_trophy_textures[r] = ttex

	add_child(sfx)
	_build_all_ui()
	_apply_responsive_layout()
	_show_screen(AppScreen.TITLE)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _battle_layer != null:
		_apply_responsive_layout()


func _process(delta: float) -> void:
	if not _battle_layer.visible or not _clocks_enabled or _modal_layer.visible:
		return
	if engine.status != ChessEngine.GameStatus.ONGOING:
		return

	if engine.side_to_move == ChessEngine.WHITE:
		_white_time_sec = maxf(0.0, _white_time_sec - delta)
		if _white_time_sec <= 0.0:
			_on_clock_flagged(ChessEngine.WHITE)
			return
	else:
		_black_time_sec = maxf(0.0, _black_time_sec - delta)
		if _black_time_sec <= 0.0:
			_on_clock_flagged(ChessEngine.BLACK)
			return

	_refresh_clock_labels()


func _exit_tree() -> void:
	_cancel_ai_and_join()


# --- UI Construction ---

func _build_all_ui() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var backdrop := ChessTheme.ChessBackdrop.new()
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_safe_root = Control.new()
	_safe_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_safe_root)
	_safe_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_build_battle_layer()
	_build_shop_layer()
	_build_campaign_map_layer()
	_build_trophy_cabinet_layer()
	_build_title_layer()
	_build_modal_layer()


func _build_title_layer() -> void:
	_title_layer = Control.new()
	_title_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_safe_root.add_child(_title_layer)
	_title_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var bg := ChessTheme.ChessBackdrop.new()
	_title_layer.add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var scroll := ChessTheme.TouchScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_title_layer.add_child(scroll)
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_title_outer_pad = MarginContainer.new()
	_title_outer_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_outer_pad.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_title_outer_pad.add_theme_constant_override("margin_left", 12)
	_title_outer_pad.add_theme_constant_override("margin_right", 12)
	_title_outer_pad.add_theme_constant_override("margin_top", 12)
	_title_outer_pad.add_theme_constant_override("margin_bottom", 16)
	scroll.add_child(_title_outer_pad)

	var center_vb := VBoxContainer.new()
	center_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center_vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	_title_outer_pad.add_child(center_vb)

	_title_card = PanelContainer.new()
	_title_card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_title_card.add_theme_stylebox_override("panel", ChessTheme.make_card_style(ChessTheme.BG_SURFACE, ChessTheme.GOLD, 20, 2, 16))
	center_vb.add_child(_title_card)

	var m := MarginContainer.new()
	_title_card_margin = m
	m.add_theme_constant_override("margin_left", 22)
	m.add_theme_constant_override("margin_right", 22)
	m.add_theme_constant_override("margin_top", 18)
	m.add_theme_constant_override("margin_bottom", 18)
	_title_card.add_child(m)

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 10)
	m.add_child(vb)

	# Decorative Staunton + Grand Master Trophy Lineup
	var piece_row := HFlowContainer.new()
	piece_row.alignment = FlowContainer.ALIGNMENT_CENTER
	piece_row.add_theme_constant_override("h_separation", 6)
	piece_row.add_theme_constant_override("v_separation", 4)
	vb.add_child(piece_row)
	for ppath in [
		"res://assets/pieces/w_rook.png",
		"res://assets/pieces/w_knight.png",
		"res://assets/pieces/w_queen.png",
		"res://assets/trophies/trophy_grandmaster.png",
		"res://assets/pieces/b_king.png",
		"res://assets/pieces/b_bishop.png",
		"res://assets/pieces/b_knight.png",
	]:
		var tex := BoardView.load_texture_safe(ppath)
		if tex != null:
			var tr := TextureRect.new()
			tr.texture = tex
			tr.custom_minimum_size = Vector2(36, 36)
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			piece_row.add_child(tr)

	_title_lbl = Label.new()
	_title_lbl.text = "CHESSLATRO"
	_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_lbl.add_theme_font_size_override("font_size", 38)
	_title_lbl.add_theme_color_override("font_color", ChessTheme.GOLD_BRIGHT)
	vb.add_child(_title_lbl)

	_title_blurb_lbl = Label.new()
	_title_blurb_lbl.text = "Upgrade pieces  •  Collect Relics  •  Beat 64 squares"
	_title_blurb_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_blurb_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title_blurb_lbl.add_theme_font_size_override("font_size", 13)
	_title_blurb_lbl.add_theme_color_override("font_color", ChessTheme.TEXT_CREAM)
	vb.add_child(_title_blurb_lbl)

	# --- Mode Switcher Tabs (Campaign vs Classic Chess) ---
	var tbar := HBoxContainer.new()
	tbar.add_theme_constant_override("separation", 8)
	vb.add_child(tbar)

	_title_tab_camp_btn = Button.new()
	_title_tab_camp_btn.text = "⚔  Campaign"
	_title_tab_camp_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_tab_camp_btn.custom_minimum_size = Vector2(0, 40)
	_title_tab_camp_btn.pressed.connect(func():
		_title_tab = TitleTab.CAMPAIGN
		_refresh_title_tabs()
	)
	tbar.add_child(_title_tab_camp_btn)

	_title_tab_classic_btn = Button.new()
	_title_tab_classic_btn.text = "♔  Classic Chess"
	_title_tab_classic_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_tab_classic_btn.custom_minimum_size = Vector2(0, 40)
	_title_tab_classic_btn.pressed.connect(func():
		_title_tab = TitleTab.CLASSIC
		_refresh_title_tabs()
	)
	tbar.add_child(_title_tab_classic_btn)

	# --- TAB 1: Campaign Setup & Trophy Cabinet ---
	_title_camp_box = VBoxContainer.new()
	_title_camp_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_camp_box.add_theme_constant_override("separation", 10)
	vb.add_child(_title_camp_box)

	var start_run_btn := Button.new()
	start_run_btn.text = "▶  PLAY CAMPAIGN"
	start_run_btn.clip_text = true
	start_run_btn.custom_minimum_size = Vector2(0, 54)
	start_run_btn.add_theme_font_size_override("font_size", 18)
	ChessTheme.style_primary_button(start_run_btn, 12)
	start_run_btn.pressed.connect(func(): _start_roguelike_run(selected_army_mode, selected_speed_cfg))
	_title_camp_box.add_child(start_run_btn)

	_title_cfg_toggle_btn = Button.new()
	_title_cfg_toggle_btn.clip_text = true
	_title_cfg_toggle_btn.custom_minimum_size = Vector2(0, 38)
	_title_cfg_toggle_btn.add_theme_font_size_override("font_size", 13)
	_title_cfg_toggle_btn.pressed.connect(func():
		_title_cfg_open = not _title_cfg_open
		_refresh_title_config_preview()
	)
	_title_camp_box.add_child(_title_cfg_toggle_btn)

	var cfg_card := PanelContainer.new()
	_title_cfg_card = cfg_card
	cfg_card.visible = false
	cfg_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cfg_card.add_theme_stylebox_override("panel", ChessTheme.make_card_style(ChessTheme.BG_INSET, ChessTheme.BORDER_STRONG, 12, 1, 0))
	_title_camp_box.add_child(cfg_card)
	var cm := MarginContainer.new()
	cm.add_theme_constant_override("margin_left", 12)
	cm.add_theme_constant_override("margin_right", 12)
	cm.add_theme_constant_override("margin_top", 10)
	cm.add_theme_constant_override("margin_bottom", 10)
	cfg_card.add_child(cm)
	var cvb := VBoxContainer.new()
	cvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cvb.add_theme_constant_override("separation", 8)
	cm.add_child(cvb)

	_title_cfg_grid = GridContainer.new()
	_title_cfg_grid.columns = 2
	_title_cfg_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_cfg_grid.add_theme_constant_override("h_separation", 10)
	_title_cfg_grid.add_theme_constant_override("v_separation", 6)
	cvb.add_child(_title_cfg_grid)

	var ml := Label.new()
	ml.text = "Board Rules"
	ml.add_theme_font_size_override("font_size", 12)
	ml.add_theme_color_override("font_color", ChessTheme.TEXT_CREAM)
	_title_cfg_grid.add_child(ml)

	_title_mode_opt = OptionButton.new()
	_title_mode_opt.clip_text = true
	_title_mode_opt.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	_title_mode_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_mode_opt.custom_minimum_size = Vector2(0, 40)
	_title_mode_opt.add_item("Normal", RoguelikeData.ArmyMode.NORMAL)
	_title_mode_opt.add_item("Unrestricted (Any Slot)", RoguelikeData.ArmyMode.UNRESTRICTED)
	_title_mode_opt.add_item("Restricted (Classic Slots)", RoguelikeData.ArmyMode.RESTRICTED)
	_title_mode_opt.item_selected.connect(func(idx: int):
		selected_army_mode = _title_mode_opt.get_item_id(idx)
		_refresh_title_config_preview()
	)
	_title_cfg_grid.add_child(_title_mode_opt)

	var sl := Label.new()
	sl.text = "Time Limit"
	sl.add_theme_font_size_override("font_size", 12)
	sl.add_theme_color_override("font_color", ChessTheme.TEXT_CREAM)
	_title_cfg_grid.add_child(sl)

	_title_speed_opt = OptionButton.new()
	_title_speed_opt.clip_text = true
	_title_speed_opt.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	_title_speed_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_speed_opt.custom_minimum_size = Vector2(0, 40)
	_title_speed_opt.add_item("Untimed", RoguelikeData.SpeedConfig.NORMAL)
	_title_speed_opt.add_item("Rapid (10 min)", RoguelikeData.SpeedConfig.RAPID)
	_title_speed_opt.add_item("Blitz (3 min)", RoguelikeData.SpeedConfig.BLITZ)
	_title_speed_opt.add_item("Bullet (1 min)", RoguelikeData.SpeedConfig.BULLET)
	_title_speed_opt.item_selected.connect(func(idx: int):
		selected_speed_cfg = _title_speed_opt.get_item_id(idx)
		_refresh_title_config_preview()
	)
	_title_cfg_grid.add_child(_title_speed_opt)

	_title_cfg_desc_lbl = Label.new()
	_title_cfg_desc_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_cfg_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title_cfg_desc_lbl.add_theme_font_size_override("font_size", 12)
	_title_cfg_desc_lbl.add_theme_color_override("font_color", ChessTheme.GOLD_BRIGHT)
	cvb.add_child(_title_cfg_desc_lbl)

	var util_row := HBoxContainer.new()
	util_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	util_row.add_theme_constant_override("separation", 8)
	_title_camp_box.add_child(util_row)

	_title_trophy_btn = Button.new()
	_title_trophy_btn.text = "🏆  Trophies"
	_title_trophy_btn.clip_text = true
	_title_trophy_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_trophy_btn.custom_minimum_size = Vector2(0, 42)
	_title_trophy_btn.add_theme_font_size_override("font_size", 13)
	ChessTheme.style_gold_button(_title_trophy_btn, 10)
	_title_trophy_btn.pressed.connect(_open_trophy_cabinet)
	util_row.add_child(_title_trophy_btn)

	_title_help_btn = Button.new()
	_title_help_btn.text = "?  How to Play"
	_title_help_btn.clip_text = true
	_title_help_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_help_btn.custom_minimum_size = Vector2(0, 42)
	_title_help_btn.add_theme_font_size_override("font_size", 13)
	_title_help_btn.pressed.connect(_show_how_to_play_modal)
	util_row.add_child(_title_help_btn)

	# --- TAB 2: Classic Standard Chess Setup ---
	_title_classic_box = VBoxContainer.new()
	_title_classic_box.visible = false
	_title_classic_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_classic_box.add_theme_constant_override("separation", 10)
	vb.add_child(_title_classic_box)

	var cl_card := PanelContainer.new()
	cl_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cl_card.add_theme_stylebox_override("panel", ChessTheme.make_card_style(ChessTheme.BG_INSET, ChessTheme.BORDER_STRONG, 12, 1, 0))
	_title_classic_box.add_child(cl_card)
	var clm := MarginContainer.new()
	clm.add_theme_constant_override("margin_left", 12)
	clm.add_theme_constant_override("margin_right", 12)
	clm.add_theme_constant_override("margin_top", 10)
	clm.add_theme_constant_override("margin_bottom", 10)
	cl_card.add_child(clm)
	var clvb := VBoxContainer.new()
	clvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	clvb.add_theme_constant_override("separation", 8)
	clm.add_child(clvb)

	var cl_lbl := Label.new()
	cl_lbl.text = "Standard chess rules — vs AI or 2 Players"
	cl_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cl_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cl_lbl.add_theme_font_size_override("font_size", 12)
	cl_lbl.add_theme_color_override("font_color", ChessTheme.TEXT_MUTED)
	clvb.add_child(cl_lbl)

	_title_classic_mode_opt = OptionButton.new()
	_title_classic_mode_opt.clip_text = true
	_title_classic_mode_opt.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	_title_classic_mode_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_classic_mode_opt.custom_minimum_size = Vector2(0, 40)
	_title_classic_mode_opt.add_item("Play as White vs AI", ClassicMode.VS_AI_WHITE)
	_title_classic_mode_opt.add_item("Play as Black vs AI", ClassicMode.VS_AI_BLACK)
	_title_classic_mode_opt.add_item("2 Players (Pass & Play)", ClassicMode.LOCAL_2P)
	_title_classic_mode_opt.item_selected.connect(func(idx: int):
		classic_mode = _title_classic_mode_opt.get_item_id(idx) as ClassicMode
		if _mode_opt != null:
			_mode_opt.select(idx)
		_title_classic_diff_opt.disabled = (classic_mode == ClassicMode.LOCAL_2P)
	)
	clvb.add_child(_title_classic_mode_opt)

	_title_classic_diff_opt = OptionButton.new()
	_title_classic_diff_opt.clip_text = true
	_title_classic_diff_opt.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	_title_classic_diff_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_classic_diff_opt.custom_minimum_size = Vector2(0, 40)
	_title_classic_diff_opt.add_item("AI: Easy", ChessAI.Difficulty.EASY)
	_title_classic_diff_opt.add_item("AI: Medium", ChessAI.Difficulty.MEDIUM)
	_title_classic_diff_opt.add_item("AI: Hard", ChessAI.Difficulty.HARD)
	_title_classic_diff_opt.select(1)
	_title_classic_diff_opt.item_selected.connect(func(idx: int):
		classic_ai_diff = _title_classic_diff_opt.get_item_id(idx) as ChessAI.Difficulty
		if _diff_opt != null:
			_diff_opt.select(idx)
	)
	clvb.add_child(_title_classic_diff_opt)

	var classic_btn := Button.new()
	classic_btn.text = "▶  PLAY CLASSIC CHESS"
	classic_btn.clip_text = true
	classic_btn.custom_minimum_size = Vector2(0, 52)
	classic_btn.add_theme_font_size_override("font_size", 17)
	ChessTheme.style_primary_button(classic_btn, 12)
	classic_btn.pressed.connect(_start_classic_chess)
	_title_classic_box.add_child(classic_btn)

	_refresh_title_tabs()
	_refresh_title_config_preview()


func _refresh_title_tabs() -> void:
	if _title_camp_box == null:
		return
	var is_camp := (_title_tab == TitleTab.CAMPAIGN)
	_title_camp_box.visible = is_camp
	_title_classic_box.visible = not is_camp
	ChessTheme.style_tab_button(_title_tab_camp_btn, is_camp, 10)
	ChessTheme.style_tab_button(_title_tab_classic_btn, not is_camp, 10)


func _refresh_title_config_preview() -> void:
	if _title_cfg_desc_lbl == null:
		return
	var minfo: Dictionary = RoguelikeData.MODE_INFO[selected_army_mode]
	var sinfo: Dictionary = RoguelikeData.SPEED_INFO[selected_speed_cfg]
	var rec := trophy_mgr.get_slot_record(selected_army_mode, selected_speed_cfg)
	var best_g: int = int(rec["best_game"])
	var arrow := "▴" if _title_cfg_open else "▾"
	var best_tag := ("  •  Best Sq %d" % best_g) if best_g > 0 else ""

	if _title_cfg_toggle_btn != null:
		_title_cfg_toggle_btn.text = "⚙  %s  •  %s%s  %s" % [minfo["short"], sinfo["short"], best_tag, arrow]
	if _title_cfg_card != null:
		_title_cfg_card.visible = _title_cfg_open

	_title_cfg_desc_lbl.text = "%s  •  %s" % [minfo["desc"], sinfo["desc"]]

	if _title_trophy_btn != null:
		var tot := trophy_mgr.get_total_trophies_unlocked()
		_title_trophy_btn.text = ("🏆  Trophies (%d)" % tot) if tot > 0 else "🏆  Trophies"


func _show_how_to_play_modal() -> void:
	for c in _modal_box.get_children():
		c.queue_free()

	var hdr := Label.new()
	hdr.text = "♔  HOW TO PLAY"
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hdr.add_theme_font_size_override("font_size", 20)
	hdr.add_theme_color_override("font_color", ChessTheme.GOLD_BRIGHT)
	_modal_box.add_child(hdr)

	var steps := [
		{
			"icon": "res://assets/pieces/w_queen.png",
			"title": "1. Draft Power Pieces",
			"desc": "Place upgraded pieces onto glowing green squares.",
		},
		{
			"icon": "res://assets/icons/icon_midas.png",
			"title": "2. Win Gold & Relics",
			"desc": "Win fast for bonus Gold. Save $5s to earn Interest.",
		},
		{
			"icon": "res://assets/icons/icon_minor_boss.png",
			"title": "3. Climb 64 Squares",
			"desc": "Mini-Boss every 4th square • Boss & Trophy every 8th.",
		},
		{
			"icon": "res://assets/icons/icon_shield.png",
			"title": "4. Protect Your Upgrades",
			"desc": "Lost upgrades cost 75% to buy back after the match.",
		},
	]

	for st in steps:
		var row_card := PanelContainer.new()
		row_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row_card.add_theme_stylebox_override("panel", ChessTheme.make_card_style(ChessTheme.BG_INSET, ChessTheme.BORDER_SUBTLE, 10, 1, 0))
		_modal_box.add_child(row_card)
		var rm := MarginContainer.new()
		rm.add_theme_constant_override("margin_left", 12)
		rm.add_theme_constant_override("margin_right", 12)
		rm.add_theme_constant_override("margin_top", 8)
		rm.add_theme_constant_override("margin_bottom", 8)
		row_card.add_child(rm)
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 10)
		rm.add_child(hb)

		var itex := BoardView.load_texture_safe(st["icon"])
		if itex != null:
			var tr := TextureRect.new()
			tr.texture = itex
			tr.custom_minimum_size = Vector2(36, 36)
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			hb.add_child(tr)

		var tvb := VBoxContainer.new()
		tvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tvb.add_theme_constant_override("separation", 1)
		hb.add_child(tvb)

		var tlbl := Label.new()
		tlbl.text = st["title"]
		tlbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tlbl.add_theme_font_size_override("font_size", 14)
		tlbl.add_theme_color_override("font_color", ChessTheme.GOLD_BRIGHT)
		tvb.add_child(tlbl)

		var dlbl := Label.new()
		dlbl.text = st["desc"]
		dlbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		dlbl.add_theme_font_size_override("font_size", 12)
		dlbl.add_theme_color_override("font_color", ChessTheme.TEXT_MUTED)
		tvb.add_child(dlbl)

	var ok_btn := Button.new()
	ok_btn.text = "Got It!"
	ok_btn.custom_minimum_size = Vector2(0, 44)
	ok_btn.add_theme_font_size_override("font_size", 15)
	ChessTheme.style_primary_button(ok_btn, 10)
	ok_btn.pressed.connect(func(): _modal_layer.visible = false)
	_modal_box.add_child(ok_btn)

	_apply_responsive_layout()
	_modal_layer.visible = true


func _build_shop_layer() -> void:
	_shop_view = ShopView.new()
	_shop_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shop_view.visible = false
	_shop_view.next_battle_requested.connect(_launch_current_run_battle)
	_shop_view.open_map_requested.connect(_open_campaign_map)
	_shop_view.main_menu_requested.connect(func():
		_cancel_ai_and_join()
		_modal_layer.visible = false
		_show_screen(AppScreen.TITLE)
	)
	_shop_view.purchase_sfx.connect(func(): sfx.play("cash"))
	_safe_root.add_child(_shop_view)
	_shop_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _build_campaign_map_layer() -> void:
	_campaign_map_view = CampaignMapView.new()
	_campaign_map_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_campaign_map_view.visible = false
	_campaign_map_view.play_battle_requested.connect(_launch_current_run_battle)
	_campaign_map_view.open_armory_requested.connect(func():
		if run_state.shop_pieces.is_empty():
			run_state.open_shop()
		_shop_view.open_for_run(run_state)
		_show_screen(AppScreen.SHOP)
	)
	_campaign_map_view.main_menu_requested.connect(func():
		_cancel_ai_and_join()
		_modal_layer.visible = false
		_show_screen(AppScreen.TITLE)
	)
	_safe_root.add_child(_campaign_map_view)
	_campaign_map_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _build_trophy_cabinet_layer() -> void:
	_trophy_cabinet_view = TrophyCabinetView.new()
	_trophy_cabinet_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_trophy_cabinet_view.visible = false
	_trophy_cabinet_view.back_requested.connect(func(): _show_screen(AppScreen.TITLE))
	_trophy_cabinet_view.start_challenge_requested.connect(func(mode_id: int, speed_id: int):
		selected_army_mode = mode_id
		selected_speed_cfg = speed_id
		_title_mode_opt.select(mode_id)
		_title_speed_opt.select(speed_id)
		_start_roguelike_run(mode_id, speed_id)
	)
	_safe_root.add_child(_trophy_cabinet_view)
	_trophy_cabinet_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _build_battle_layer() -> void:
	_battle_layer = Control.new()
	_battle_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_battle_layer.visible = false
	_safe_root.add_child(_battle_layer)
	_battle_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_battle_margin = MarginContainer.new()
	_battle_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_battle_layer.add_child(_battle_margin)
	_battle_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var outer_vbox := VBoxContainer.new()
	outer_vbox.add_theme_constant_override("separation", 8)
	_battle_margin.add_child(outer_vbox)

	# --- Top Roguelike Gold, Progress & Relic Bar ---
	_relic_bar_panel = PanelContainer.new()
	_relic_bar_panel.add_theme_stylebox_override("panel", ChessTheme.make_card_style(ChessTheme.BG_SURFACE, ChessTheme.BORDER_SUBTLE, 10, 1, 6))
	outer_vbox.add_child(_relic_bar_panel)
	var rbm := MarginContainer.new()
	rbm.add_theme_constant_override("margin_left", 10)
	rbm.add_theme_constant_override("margin_right", 10)
	rbm.add_theme_constant_override("margin_top", 5)
	rbm.add_theme_constant_override("margin_bottom", 5)
	_relic_bar_panel.add_child(rbm)
	_relic_bar_hbox = HFlowContainer.new()
	_relic_bar_hbox.add_theme_constant_override("h_separation", 8)
	_relic_bar_hbox.add_theme_constant_override("v_separation", 6)
	rbm.add_child(_relic_bar_hbox)

	# --- Adaptive Split Container ---
	_battle_split = BoxContainer.new()
	_battle_split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_battle_split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_battle_split.add_theme_constant_override("separation", 14)
	outer_vbox.add_child(_battle_split)

	_board_col = VBoxContainer.new()
	_board_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_board_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_board_col.add_theme_constant_override("separation", 6)
	_battle_split.add_child(_board_col)

	_board_col.add_child(_create_player_bar(true))

	_board_view = BoardView.new()
	_board_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_board_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_board_view.custom_minimum_size = Vector2(240, 240)
	_board_view.move_chosen.connect(_on_human_move_chosen)
	_board_view.square_inspected.connect(_on_square_inspected)
	_board_view.selection_changed.connect(_on_selection_changed)
	_board_col.add_child(_board_view)

	_board_col.add_child(_create_player_bar(false))

	# --- Sidebar / Mobile Bottom Sheet Card ---
	_sidebar_card = PanelContainer.new()
	_sidebar_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_sidebar_card.add_theme_stylebox_override("panel", ChessTheme.make_card_style(ChessTheme.BG_SURFACE, ChessTheme.BORDER_STRONG, 14, 1, 10))
	_battle_split.add_child(_sidebar_card)

	var side_scroll := ChessTheme.TouchScrollContainer.new()
	side_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_sidebar_card.add_child(side_scroll)

	var side_margin := MarginContainer.new()
	side_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side_margin.add_theme_constant_override("margin_left", 12)
	side_margin.add_theme_constant_override("margin_right", 12)
	side_margin.add_theme_constant_override("margin_top", 10)
	side_margin.add_theme_constant_override("margin_bottom", 10)
	side_scroll.add_child(side_margin)

	var side_vbox := VBoxContainer.new()
	side_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side_vbox.add_theme_constant_override("separation", 8)
	side_margin.add_child(side_vbox)

	_status_panel = PanelContainer.new()
	_status_panel.add_theme_stylebox_override("panel", ChessTheme.make_card_style(ChessTheme.BG_SURFACE_ELEVATED, ChessTheme.BORDER_STRONG, 10, 1, 0))
	side_vbox.add_child(_status_panel)
	var stm := MarginContainer.new()
	stm.add_theme_constant_override("margin_left", 10)
	stm.add_theme_constant_override("margin_right", 10)
	stm.add_theme_constant_override("margin_top", 7)
	stm.add_theme_constant_override("margin_bottom", 7)
	_status_panel.add_child(stm)
	_status_lbl = Label.new()
	_status_lbl.text = "White to move"
	_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_lbl.add_theme_font_size_override("font_size", 15)
	stm.add_child(_status_lbl)

	_detonate_btn = Button.new()
	_detonate_btn.text = "💥  DETONATE!  (3x3 Blast)"
	_detonate_btn.custom_minimum_size = Vector2(0, 44)
	_detonate_btn.visible = false
	_detonate_btn.add_theme_font_size_override("font_size", 15)
	ChessTheme.style_danger_button(_detonate_btn, 10)
	_detonate_btn.pressed.connect(_on_detonate_pressed)
	side_vbox.add_child(_detonate_btn)

	_skip_bonus_btn = Button.new()
	_skip_bonus_btn.text = "⚡  End Swift Bonus Move"
	_skip_bonus_btn.custom_minimum_size = Vector2(0, 42)
	_skip_bonus_btn.visible = false
	ChessTheme.style_gold_button(_skip_bonus_btn, 10)
	_skip_bonus_btn.pressed.connect(_on_skip_bonus_pressed)
	side_vbox.add_child(_skip_bonus_btn)

	_event_lbl = Label.new()
	_event_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_event_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_event_lbl.add_theme_font_size_override("font_size", 12)
	_event_lbl.add_theme_color_override("font_color", ChessTheme.GOLD_BRIGHT)
	_event_lbl.visible = false
	side_vbox.add_child(_event_lbl)

	_mobile_tab_bar = HBoxContainer.new()
	_mobile_tab_bar.add_theme_constant_override("separation", 6)
	side_vbox.add_child(_mobile_tab_bar)

	_tab_info_btn = _make_tab_btn("♟ Info", MobileTab.INFO)
	_tab_moves_btn = _make_tab_btn("📜 Moves", MobileTab.MOVES)
	_tab_menu_btn = _make_tab_btn("⚙ Controls", MobileTab.MENU)
	_mobile_tab_bar.add_child(_tab_info_btn)
	_mobile_tab_bar.add_child(_tab_moves_btn)
	_mobile_tab_bar.add_child(_tab_menu_btn)

	_encounter_banner = PanelContainer.new()
	_encounter_banner.add_theme_stylebox_override("panel", ChessTheme.make_card_style(Color(0.18, 0.15, 0.09), ChessTheme.GOLD, 10, 2, 0))
	side_vbox.add_child(_encounter_banner)
	var em := MarginContainer.new()
	em.add_theme_constant_override("margin_left", 10)
	em.add_theme_constant_override("margin_right", 10)
	em.add_theme_constant_override("margin_top", 8)
	em.add_theme_constant_override("margin_bottom", 8)
	_encounter_banner.add_child(em)
	var evb := VBoxContainer.new()
	evb.add_theme_constant_override("separation", 3)
	em.add_child(evb)

	_encounter_title_lbl = Label.new()
	_encounter_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_encounter_title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_encounter_title_lbl.add_theme_font_size_override("font_size", 14)
	_encounter_title_lbl.add_theme_color_override("font_color", ChessTheme.GOLD_BRIGHT)
	evb.add_child(_encounter_title_lbl)

	_encounter_sub_lbl = Label.new()
	_encounter_sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_encounter_sub_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_encounter_sub_lbl.add_theme_font_size_override("font_size", 11)
	_encounter_sub_lbl.add_theme_color_override("font_color", ChessTheme.TEXT_PRIMARY)
	evb.add_child(_encounter_sub_lbl)

	_run_stats_lbl = Label.new()
	_run_stats_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_run_stats_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_run_stats_lbl.add_theme_font_size_override("font_size", 12)
	_run_stats_lbl.add_theme_color_override("font_color", Color(0.42, 0.90, 0.98))
	evb.add_child(_run_stats_lbl)

	_inspector_panel = PanelContainer.new()
	_inspector_panel.add_theme_stylebox_override("panel", ChessTheme.make_card_style(ChessTheme.BG_INSET, ChessTheme.BORDER_SUBTLE, 10, 1, 0))
	side_vbox.add_child(_inspector_panel)
	var im := MarginContainer.new()
	im.add_theme_constant_override("margin_left", 10)
	im.add_theme_constant_override("margin_right", 10)
	im.add_theme_constant_override("margin_top", 8)
	im.add_theme_constant_override("margin_bottom", 8)
	_inspector_panel.add_child(im)
	var ivb := VBoxContainer.new()
	ivb.add_theme_constant_override("separation", 3)
	im.add_child(ivb)
	_inspector_title = Label.new()
	_inspector_title.text = "♟  Tap any glowing piece to inspect"
	_inspector_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_inspector_title.add_theme_font_size_override("font_size", 12)
	_inspector_title.add_theme_color_override("font_color", ChessTheme.TEXT_MUTED)
	ivb.add_child(_inspector_title)
	_inspector_body = Label.new()
	_inspector_body.visible = false
	_inspector_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_inspector_body.add_theme_font_size_override("font_size", 12)
	_inspector_body.add_theme_color_override("font_color", ChessTheme.TEXT_CREAM)
	ivb.add_child(_inspector_body)

	_classic_setup_box = VBoxContainer.new()
	_classic_setup_box.add_theme_constant_override("separation", 6)
	side_vbox.add_child(_classic_setup_box)

	var setup_grid := GridContainer.new()
	setup_grid.columns = 2
	setup_grid.add_theme_constant_override("h_separation", 8)
	setup_grid.add_theme_constant_override("v_separation", 6)
	_classic_setup_box.add_child(setup_grid)

	var ml := Label.new()
	ml.text = "Mode"
	ml.add_theme_color_override("font_color", ChessTheme.TEXT_MUTED)
	setup_grid.add_child(ml)
	_mode_opt = OptionButton.new()
	_mode_opt.clip_text = true
	_mode_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mode_opt.custom_minimum_size = Vector2(0, 38)
	_mode_opt.add_item("Play vs AI (White)", ClassicMode.VS_AI_WHITE)
	_mode_opt.add_item("Play vs AI (Black)", ClassicMode.VS_AI_BLACK)
	_mode_opt.add_item("2 Players (Local)", ClassicMode.LOCAL_2P)
	_mode_opt.item_selected.connect(_on_classic_mode_changed)
	setup_grid.add_child(_mode_opt)

	var dl := Label.new()
	dl.text = "AI Level"
	dl.add_theme_color_override("font_color", ChessTheme.TEXT_MUTED)
	setup_grid.add_child(dl)
	_diff_opt = OptionButton.new()
	_diff_opt.clip_text = true
	_diff_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_diff_opt.custom_minimum_size = Vector2(0, 38)
	_diff_opt.add_item("Easy", ChessAI.Difficulty.EASY)
	_diff_opt.add_item("Medium", ChessAI.Difficulty.MEDIUM)
	_diff_opt.add_item("Hard", ChessAI.Difficulty.HARD)
	_diff_opt.select(1)
	_diff_opt.item_selected.connect(func(idx: int):
		classic_ai_diff = _diff_opt.get_item_id(idx) as ChessAI.Difficulty
		_refresh_status_and_bars()
	)
	setup_grid.add_child(_diff_opt)

	_autoflip_chk = CheckBox.new()
	_autoflip_chk.text = "Auto-flip board in 2P mode"
	_autoflip_chk.visible = false
	_autoflip_chk.toggled.connect(func(v): auto_flip_2p = v)
	_classic_setup_box.add_child(_autoflip_chk)

	_hist_panel = PanelContainer.new()
	_hist_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_hist_panel.custom_minimum_size = Vector2(0, 110)
	_hist_panel.add_theme_stylebox_override("panel", ChessTheme.make_card_style(ChessTheme.BG_INSET, ChessTheme.BORDER_SUBTLE, 10, 1, 0))
	side_vbox.add_child(_hist_panel)
	var hm := MarginContainer.new()
	hm.add_theme_constant_override("margin_left", 10)
	hm.add_theme_constant_override("margin_right", 10)
	hm.add_theme_constant_override("margin_top", 8)
	hm.add_theme_constant_override("margin_bottom", 8)
	_hist_panel.add_child(hm)
	_move_list = RichTextLabel.new()
	_move_list.bbcode_enabled = true
	_move_list.scroll_following = true
	_move_list.add_theme_font_size_override("normal_font_size", 13)
	_move_list.add_theme_font_size_override("mono_font_size", 13)
	hm.add_child(_move_list)

	_actions_section = VBoxContainer.new()
	_actions_section.add_theme_constant_override("separation", 6)
	side_vbox.add_child(_actions_section)

	var btn_grid := GridContainer.new()
	btn_grid.columns = 2
	btn_grid.add_theme_constant_override("h_separation", 8)
	btn_grid.add_theme_constant_override("v_separation", 8)
	_actions_section.add_child(btn_grid)

	_undo_btn = _make_btn("Undo Move", _on_undo_pressed)
	btn_grid.add_child(_undo_btn)

	btn_grid.add_child(_make_btn("Flip Board", _on_flip_pressed))

	_draw_btn = _make_btn("Agree Draw", _on_draw_pressed)
	btn_grid.add_child(_draw_btn)

	_map_hud_btn = _make_btn("🗺  Board Map", _open_campaign_map)
	btn_grid.add_child(_map_hud_btn)

	_resign_btn = _make_btn("Resign", _on_resign_pressed)
	ChessTheme.style_danger_button(_resign_btn, 9)
	btn_grid.add_child(_resign_btn)

	_mute_btn = _make_btn("Sound: On", _on_mute_pressed)
	btn_grid.add_child(_mute_btn)

	_new_game_btn = _make_btn("Restart", _on_restart_pressed)
	btn_grid.add_child(_new_game_btn)

	_menu_btn = _make_btn("♔  Main Menu", func():
		_cancel_ai_and_join()
		_modal_layer.visible = false
		_show_screen(AppScreen.TITLE)
	)
	ChessTheme.style_gold_button(_menu_btn, 9)
	_actions_section.add_child(_menu_btn)


func _make_tab_btn(label: String, tab: MobileTab) -> Button:
	var btn := Button.new()
	btn.text = label
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(0, 38)
	btn.pressed.connect(func():
		_mobile_tab = tab
		_apply_section_visibility()
	)
	return btn


func _build_modal_layer() -> void:
	_modal_layer = Control.new()
	_modal_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_modal_layer.visible = false
	add_child(_modal_layer)
	_modal_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var shade := ColorRect.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.02, 0.03, 0.05, 0.84)
	_modal_layer.add_child(shade)

	var scroll := ChessTheme.TouchScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_modal_layer.add_child(scroll)
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_modal_pad = MarginContainer.new()
	_modal_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_modal_pad.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_modal_pad.add_theme_constant_override("margin_left", 14)
	_modal_pad.add_theme_constant_override("margin_right", 14)
	_modal_pad.add_theme_constant_override("margin_top", 16)
	_modal_pad.add_theme_constant_override("margin_bottom", 16)
	scroll.add_child(_modal_pad)

	var center_vb := VBoxContainer.new()
	center_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center_vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	_modal_pad.add_child(center_vb)

	_modal_card = PanelContainer.new()
	_modal_card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_modal_card.add_theme_stylebox_override("panel", ChessTheme.make_card_style(ChessTheme.BG_SURFACE, ChessTheme.GOLD, 18, 2, 20))
	center_vb.add_child(_modal_card)

	var m := MarginContainer.new()
	_modal_card_margin = m
	m.add_theme_constant_override("margin_left", 20)
	m.add_theme_constant_override("margin_right", 20)
	m.add_theme_constant_override("margin_top", 18)
	m.add_theme_constant_override("margin_bottom", 18)
	_modal_card.add_child(m)

	_modal_box = VBoxContainer.new()
	_modal_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_modal_box.add_theme_constant_override("separation", 10)
	m.add_child(_modal_box)


func _create_player_bar(is_top: bool) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", ChessTheme.make_card_style(ChessTheme.BG_SURFACE, ChessTheme.BORDER_SUBTLE, 10, 1, 4))
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 8)
	m.add_theme_constant_override("margin_right", 8)
	m.add_theme_constant_override("margin_top", 4)
	m.add_theme_constant_override("margin_bottom", 4)
	panel.add_child(m)
	var hb := HBoxContainer.new()
	hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_theme_constant_override("separation", 6)
	m.add_child(hb)

	var icon_tr := TextureRect.new()
	icon_tr.custom_minimum_size = Vector2(22, 22)
	icon_tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hb.add_child(icon_tr)

	var name_lbl := Label.new()
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.clip_text = true
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_lbl.add_theme_font_size_override("font_size", 13)
	name_lbl.add_theme_color_override("font_color", ChessTheme.TEXT_PRIMARY)
	hb.add_child(name_lbl)

	var cap_box := HBoxContainer.new()
	cap_box.add_theme_constant_override("separation", 1)
	hb.add_child(cap_box)

	var adv_lbl := Label.new()
	adv_lbl.add_theme_font_size_override("font_size", 13)
	adv_lbl.add_theme_color_override("font_color", ChessTheme.EMERALD_BRIGHT)
	hb.add_child(adv_lbl)

	# Digital Chess Clock Pill (Shown in Rapid / Blitz / Bullet!)
	var clk_panel := PanelContainer.new()
	clk_panel.visible = false
	clk_panel.add_theme_stylebox_override("panel", ChessTheme.make_card_style(ChessTheme.BG_INSET, ChessTheme.BORDER_STRONG, 6, 1, 0))
	hb.add_child(clk_panel)
	var cm := MarginContainer.new()
	cm.add_theme_constant_override("margin_left", 8)
	cm.add_theme_constant_override("margin_right", 8)
	cm.add_theme_constant_override("margin_top", 2)
	cm.add_theme_constant_override("margin_bottom", 2)
	clk_panel.add_child(cm)
	var clk_lbl := Label.new()
	clk_lbl.text = "10:00"
	clk_lbl.add_theme_font_size_override("font_size", 14)
	clk_lbl.add_theme_color_override("font_color", ChessTheme.TEXT_CREAM)
	cm.add_child(clk_lbl)

	if is_top:
		_top_icon_tr = icon_tr
		_top_name_lbl = name_lbl
		_top_cap_box = cap_box
		_top_adv_lbl = adv_lbl
		_top_clock_panel = clk_panel
		_top_clock_lbl = clk_lbl
	else:
		_bot_icon_tr = icon_tr
		_bot_name_lbl = name_lbl
		_bot_cap_box = cap_box
		_bot_adv_lbl = adv_lbl
		_bot_clock_panel = clk_panel
		_bot_clock_lbl = clk_lbl
	return panel


func _make_btn(label: String, cb: Callable) -> Button:
	var btn := Button.new()
	btn.text = label
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(0, 40)
	btn.pressed.connect(cb)
	return btn


# --- Responsive Portrait / Landscape Layout Engine ---

func _apply_responsive_layout() -> void:
	var full_vp := size if (size.x > 0.0 and size.y > 0.0) else Vector2(1360, 860)

	# Respect mobile display cutouts (punch-hole camera) and gesture bars cleanly
	var safe_l := 0.0
	var safe_t := 0.0
	var safe_r := 0.0
	var safe_b := 0.0
	if OS.has_feature("mobile"):
		var win_px := DisplayServer.window_get_size()
		var safe_px := DisplayServer.get_display_safe_area()
		if win_px.x > 0 and win_px.y > 0 and safe_px.size.x > 0 and safe_px.size.y > 0:
			var sx := full_vp.x / float(win_px.x)
			var sy := full_vp.y / float(win_px.y)
			safe_l = clampf(maxf(0.0, float(safe_px.position.x)) * sx, 0.0, 96.0)
			safe_t = clampf(maxf(0.0, float(safe_px.position.y)) * sy, 0.0, 96.0)
			safe_r = clampf(maxf(0.0, float(win_px.x - (safe_px.position.x + safe_px.size.x))) * sx, 0.0, 96.0)
			safe_b = clampf(maxf(0.0, float(win_px.y - (safe_px.position.y + safe_px.size.y))) * sy, 0.0, 96.0)

	if _safe_root != null:
		_safe_root.offset_left = safe_l
		_safe_root.offset_top = safe_t
		_safe_root.offset_right = -safe_r
		_safe_root.offset_bottom = -safe_b

	var vp := Vector2(maxf(260.0, full_vp.x - safe_l - safe_r), maxf(260.0, full_vp.y - safe_t - safe_b))
	var portrait := ChessTheme.is_portrait_or_compact(vp)
	var phone := vp.x < 560.0

	if _title_outer_pad != null:
		var opad := 10 if phone else 18
		_title_outer_pad.add_theme_constant_override("margin_left", opad)
		_title_outer_pad.add_theme_constant_override("margin_right", opad)
		_title_outer_pad.add_theme_constant_override("margin_top", 10 if phone else 18)
		_title_outer_pad.add_theme_constant_override("margin_bottom", 12 if phone else 18)
	if _title_card != null:
		if phone:
			_title_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_title_card.custom_minimum_size.x = 0.0
		else:
			_title_card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			_title_card.custom_minimum_size.x = minf(580.0, vp.x - 36.0)
	if _title_card_margin != null:
		var tpad := 14 if phone else 24
		_title_card_margin.add_theme_constant_override("margin_left", tpad)
		_title_card_margin.add_theme_constant_override("margin_right", tpad)
		_title_card_margin.add_theme_constant_override("margin_top", 14 if phone else 20)
		_title_card_margin.add_theme_constant_override("margin_bottom", 14 if phone else 20)
	if _title_lbl != null:
		_title_lbl.add_theme_font_size_override("font_size", 30 if phone else 40)
	if _title_cfg_grid != null:
		_title_cfg_grid.columns = 1 if phone else 2

	if _modal_pad != null:
		_modal_pad.add_theme_constant_override("margin_left", 10 + int(safe_l))
		_modal_pad.add_theme_constant_override("margin_right", 10 + int(safe_r))
		_modal_pad.add_theme_constant_override("margin_top", 14 + int(safe_t))
		_modal_pad.add_theme_constant_override("margin_bottom", 14 + int(safe_b))
	if _modal_card != null:
		if phone:
			_modal_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_modal_card.custom_minimum_size.x = 0.0
		else:
			_modal_card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			_modal_card.custom_minimum_size.x = minf(500.0, vp.x - 36.0)
	if _modal_card_margin != null:
		var mpad := 14 if phone else 22
		_modal_card_margin.add_theme_constant_override("margin_left", mpad)
		_modal_card_margin.add_theme_constant_override("margin_right", mpad)

	var pad := 8 if phone else (12 if portrait else 18)
	_battle_margin.add_theme_constant_override("margin_left", pad)
	_battle_margin.add_theme_constant_override("margin_right", pad)
	_battle_margin.add_theme_constant_override("margin_top", 6 if portrait else 12)
	_battle_margin.add_theme_constant_override("margin_bottom", 6 if portrait else 14)

	_battle_split.vertical = portrait
	_battle_split.add_theme_constant_override("separation", 6 if portrait else 18)

	if portrait:
		_sidebar_card.custom_minimum_size = Vector2(0, 150)
		_board_col.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		var board_span := clampf(minf(vp.x - float(pad * 2), vp.y * 0.47), 200.0, 620.0)
		_board_view.custom_minimum_size = Vector2(board_span, board_span)
	else:
		_sidebar_card.custom_minimum_size = Vector2(365, 0)
		_board_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_board_view.custom_minimum_size = Vector2(360, 360)

	_apply_section_visibility()


func _apply_section_visibility() -> void:
	var vp := _safe_root.size if (_safe_root != null and _safe_root.size.x > 0.0) else (size if size.x > 0.0 else Vector2(1360, 860))
	var portrait := ChessTheme.is_portrait_or_compact(vp)
	_mobile_tab_bar.visible = portrait

	if not portrait:
		_encounter_banner.visible = is_roguelike
		_inspector_panel.visible = is_roguelike
		_classic_setup_box.visible = not is_roguelike
		_hist_panel.visible = true
		_actions_section.visible = true
	else:
		ChessTheme.style_tab_button(_tab_info_btn, _mobile_tab == MobileTab.INFO, 8)
		ChessTheme.style_tab_button(_tab_moves_btn, _mobile_tab == MobileTab.MOVES, 8)
		ChessTheme.style_tab_button(_tab_menu_btn, _mobile_tab == MobileTab.MENU, 8)

		_encounter_banner.visible = is_roguelike and (_mobile_tab == MobileTab.INFO)
		_inspector_panel.visible = is_roguelike and (_mobile_tab == MobileTab.INFO)
		_classic_setup_box.visible = (not is_roguelike) and (_mobile_tab == MobileTab.MENU)
		_hist_panel.visible = (_mobile_tab == MobileTab.MOVES) or (not is_roguelike and _mobile_tab == MobileTab.INFO)
		_actions_section.visible = (_mobile_tab == MobileTab.MENU)


func _style_active_tab(btn: Button, active: bool) -> void:
	if active:
		ChessTheme.style_gold_button(btn, 8)
	else:
		btn.remove_theme_stylebox_override("normal")
		btn.remove_theme_stylebox_override("hover")
		btn.remove_theme_stylebox_override("pressed")
		btn.remove_theme_color_override("font_color")
		btn.remove_theme_color_override("font_hover_color")


# --- Screen Flow ---

func _show_screen(scr: AppScreen) -> void:
	if scr == AppScreen.TITLE:
		_refresh_title_config_preview()
	_title_layer.visible = (scr == AppScreen.TITLE)
	_battle_layer.visible = (scr == AppScreen.BATTLE)
	_shop_view.visible = (scr == AppScreen.SHOP)
	_campaign_map_view.visible = (scr == AppScreen.CAMPAIGN_MAP)
	_trophy_cabinet_view.visible = (scr == AppScreen.TROPHY_CABINET)
	_apply_responsive_layout()


func _open_campaign_map() -> void:
	_cancel_ai_and_join()
	_modal_layer.visible = false
	_campaign_map_view.open_map(run_state, trophy_mgr)
	_show_screen(AppScreen.CAMPAIGN_MAP)


func _open_trophy_cabinet() -> void:
	_cancel_ai_and_join()
	_modal_layer.visible = false
	_trophy_cabinet_view.open_cabinet(trophy_mgr)
	_show_screen(AppScreen.TROPHY_CABINET)


func _start_roguelike_run(mode: int = selected_army_mode, speed: int = selected_speed_cfg) -> void:
	is_roguelike = true
	selected_army_mode = mode
	selected_speed_cfg = speed
	_cancel_ai_and_join()
	_modal_layer.visible = false
	run_state.start_new_run(mode, speed)
	_shop_view.open_starter_draft(run_state)
	_show_screen(AppScreen.SHOP)


func _start_classic_chess() -> void:
	is_roguelike = false
	_clocks_enabled = false
	_mobile_tab = MobileTab.INFO
	_cancel_ai_and_join()
	_modal_layer.visible = false
	engine.reset()
	_board_view.set_engine(engine)
	_board_view.set_flipped(classic_mode == ClassicMode.VS_AI_BLACK)
	_configure_battle_chrome()
	_show_screen(AppScreen.BATTLE)
	_refresh_all_ui()
	_maybe_trigger_ai()


func _launch_current_run_battle() -> void:
	_mobile_tab = MobileTab.INFO
	_cancel_ai_and_join()
	_modal_layer.visible = false
	current_encounter = run_state.setup_current_battle(engine)
	_init_speed_clocks()
	_board_view.set_engine(engine)
	_board_view.set_flipped(false)
	_configure_battle_chrome()
	_show_screen(AppScreen.BATTLE)
	_event_lbl.visible = false
	_inspector_title.text = "♟  Tap any glowing piece to inspect"
	_inspector_title.add_theme_color_override("font_color", ChessTheme.TEXT_MUTED)
	_inspector_body.visible = false
	_refresh_all_ui()
	_maybe_trigger_ai()


func _init_speed_clocks() -> void:
	var sinfo: Dictionary = RoguelikeData.SPEED_INFO[run_state.speed_config]
	var base_s := float(sinfo["base_sec"])
	_clock_inc_sec = float(sinfo["inc_sec"])
	if base_s > 0.0:
		_clocks_enabled = true
		_white_time_sec = base_s
		_black_time_sec = base_s
	else:
		_clocks_enabled = false
		_white_time_sec = 0.0
		_black_time_sec = 0.0


func _configure_battle_chrome() -> void:
	_relic_bar_panel.visible = is_roguelike
	_draw_btn.visible = not is_roguelike
	_undo_btn.visible = not is_roguelike
	_map_hud_btn.visible = is_roguelike
	_top_clock_panel.visible = is_roguelike and _clocks_enabled
	_bot_clock_panel.visible = is_roguelike and _clocks_enabled
	_new_game_btn.text = "New Run" if is_roguelike else "New Game"
	_apply_section_visibility()


# --- Chess Clocks ---

static func _format_clock(sec: float) -> String:
	var s := maxf(0.0, sec)
	if s < 10.0:
		return "0:%04.1f" % s
	var mins := int(s) / 60
	var rem := int(s) % 60
	return "%d:%02d" % [mins, rem]


func _refresh_clock_labels() -> void:
	if not _clocks_enabled:
		return
	var top_col := ChessEngine.WHITE if _board_view.flipped else ChessEngine.BLACK
	var top_t := _white_time_sec if top_col == ChessEngine.WHITE else _black_time_sec
	var bot_t := _black_time_sec if top_col == ChessEngine.WHITE else _white_time_sec

	_top_clock_lbl.text = "⏱ " + _format_clock(top_t)
	_bot_clock_lbl.text = "⏱ " + _format_clock(bot_t)
	_top_clock_lbl.add_theme_color_override("font_color", ChessTheme.CRIMSON_BRIGHT if top_t < 15.0 else ChessTheme.TEXT_CREAM)
	_bot_clock_lbl.add_theme_color_override("font_color", ChessTheme.CRIMSON_BRIGHT if bot_t < 15.0 else ChessTheme.GOLD_BRIGHT)


func _on_clock_flagged(flagged_color: int) -> void:
	_cancel_ai_and_join()
	engine.flag_timeout(flagged_color)
	sfx.play("gameover")
	_board_view.clear_selection()
	_refresh_all_ui()
	if is_roguelike:
		_handle_roguelike_battle_over()


# --- Turn & Move Loop ---

func _is_ai_turn() -> bool:
	if engine.status != ChessEngine.GameStatus.ONGOING:
		return false
	if is_roguelike:
		return engine.side_to_move == ChessEngine.BLACK
	if classic_mode == ClassicMode.VS_AI_WHITE and engine.side_to_move == ChessEngine.BLACK:
		return true
	if classic_mode == ClassicMode.VS_AI_BLACK and engine.side_to_move == ChessEngine.WHITE:
		return true
	return false


func _on_human_move_chosen(move_code: int) -> void:
	if _is_ai_turn() or _ai_thinking:
		return
	_execute_move(move_code)


func _on_detonate_pressed() -> void:
	if _is_ai_turn() or _ai_thinking:
		return
	var sq := _board_view.get_selected_square()
	if engine.can_detonate_at(sq):
		_board_view.clear_selection()
		_execute_move(ChessEngine.encode_move(sq, sq, 0, ChessEngine.FLAG_DETONATE))


func _on_skip_bonus_pressed() -> void:
	if _is_ai_turn() or _ai_thinking:
		return
	if engine.extra_move_sq != -1:
		_board_view.clear_selection()
		_execute_move(ChessEngine.encode_move(engine.extra_move_sq, engine.extra_move_sq, 0, ChessEngine.FLAG_PASS_BONUS))


func _execute_move(move_code: int) -> void:
	var prev_mover := engine.side_to_move
	var from_sq := ChessEngine.move_from(move_code)
	var moved_piece := engine.board[from_sq]
	var entry := engine.play_move(move_code)
	if entry.is_empty():
		return

	# Add clock increment once the player's full turn completes
	if _clocks_enabled and engine.side_to_move != prev_mover and engine.status == ChessEngine.GameStatus.ONGOING:
		if prev_mover == ChessEngine.WHITE:
			_white_time_sec += _clock_inc_sec
		else:
			_black_time_sec += _clock_inc_sec

	_board_view.animate_move(move_code, moved_piece)
	var boom_sqs: Array[int] = []
	boom_sqs.assign(entry.get("explosion_squares", []))
	if not boom_sqs.is_empty():
		_board_view.flash_explosion(boom_sqs)

	_play_move_sound(move_code, entry)

	var evs: Array = entry.get("events", [])
	if not evs.is_empty():
		_event_lbl.text = "  •  ".join(evs)
		_event_lbl.visible = true
	elif not is_roguelike:
		_event_lbl.visible = false

	if engine.status == ChessEngine.GameStatus.ONGOING and engine.extra_move_sq != -1 and not _is_ai_turn():
		_board_view.select_square_programmatically(engine.extra_move_sq)

	if not is_roguelike and classic_mode == ClassicMode.LOCAL_2P and auto_flip_2p and engine.status == ChessEngine.GameStatus.ONGOING:
		_board_view.set_flipped(engine.side_to_move == ChessEngine.BLACK)

	_refresh_all_ui()

	if engine.status != ChessEngine.GameStatus.ONGOING:
		if is_roguelike:
			_handle_roguelike_battle_over()
	else:
		_maybe_trigger_ai()


func _play_move_sound(m: int, entry: Dictionary) -> void:
	if engine.status != ChessEngine.GameStatus.ONGOING:
		sfx.play("gameover")
		return
	if not entry.get("explosion_squares", []).is_empty():
		sfx.play("explosion")
		return
	if entry.get("shield_blocked", false):
		sfx.play("shield")
		return
	if entry.get("is_check", false):
		sfx.play("check")
		return
	if ChessEngine.move_promo(m) != 0:
		sfx.play("promote")
		return
	var flags := ChessEngine.move_flags(m)
	if (flags & (ChessEngine.FLAG_CASTLE_K | ChessEngine.FLAG_CASTLE_Q)) != 0:
		sfx.play("castle")
	elif (flags & ChessEngine.FLAG_CAPTURE) != 0:
		sfx.play("capture")
	else:
		sfx.play("move")


# --- Roguelike Battle Resolution, Trophy Unlocks & Cashout Scorecard ---

func _handle_roguelike_battle_over() -> void:
	_cancel_ai_and_join()
	if engine.winner == ChessEngine.WHITE:
		var cleared_game := run_state.game_number
		var cas_res := run_state.resolve_battle_casualties(engine)
		var elo_res := run_state.record_battle_elo_result(engine, current_encounter, true)
		var unlocked_trophy := trophy_mgr.record_victory(run_state.army_mode, run_state.speed_config, cleared_game, run_state.peak_player_elo)
		_pending_payout = run_state.calculate_victory_payout(engine, current_encounter)
		_pending_payout["elo_old"] = elo_res["old_elo"]
		_pending_payout["elo_new"] = elo_res["new_elo"]
		_pending_payout["elo_delta"] = elo_res["delta"]
		_pending_payout["elo_notes"] = elo_res["notes"]
		_pending_payout["casualty_notes"] = cas_res["notes"]
		run_state.apply_payout(_pending_payout["total"])
		var won_whole_run := run_state.advance_after_victory()
		sfx.play("cash")
		_show_cashout_modal(_pending_payout, won_whole_run, unlocked_trophy, cleared_game)
	else:
		run_state.record_battle_elo_result(engine, current_encounter, false)
		trophy_mgr.record_elo(run_state.army_mode, run_state.speed_config, run_state.peak_player_elo)
		_show_defeat_modal()


func _show_cashout_modal(payout: Dictionary, won_whole_run: bool, unlocked_trophy: int = 0, cleared_game: int = 1) -> void:
	for c in _modal_box.get_children():
		c.queue_free()

	var hdr := Label.new()
	if won_whole_run:
		hdr.text = "♔  GRAND MASTER!"
	elif current_encounter.get("is_major_boss", false):
		hdr.text = "⚔  BOSS DEFEATED!"
	elif current_encounter.get("is_minor_boss", false):
		hdr.text = "🛡  MINI-BOSS CLEARED!"
	else:
		hdr.text = "♛  VICTORY!"
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hdr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hdr.add_theme_font_size_override("font_size", 22)
	hdr.add_theme_color_override("font_color", ChessTheme.GOLD_BRIGHT)
	_modal_box.add_child(hdr)

	var sub := Label.new()
	sub.text = "Square %d / 64" % cleared_game
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 13)
	sub.add_theme_color_override("font_color", ChessTheme.TEXT_MUTED)
	_modal_box.add_child(sub)

	# Trophy Milestone & Board Reset Banner!
	var display_trophy := unlocked_trophy if unlocked_trophy != TrophyManager.TROPHY_NONE else run_state.last_trophy_earned_in_run
	if display_trophy != TrophyManager.TROPHY_NONE:
		var tinfo: Dictionary = TrophyManager.TROPHY_TIERS[display_trophy]
		var tcard := PanelContainer.new()
		tcard.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tcard.add_theme_stylebox_override("panel", ChessTheme.make_card_style(Color(0.24, 0.18, 0.06), ChessTheme.GOLD_BRIGHT, 12, 2, 6))
		_modal_box.add_child(tcard)
		var tm := MarginContainer.new()
		tm.add_theme_constant_override("margin_left", 12)
		tm.add_theme_constant_override("margin_right", 12)
		tm.add_theme_constant_override("margin_top", 8)
		tm.add_theme_constant_override("margin_bottom", 8)
		tcard.add_child(tm)
		var tvb := VBoxContainer.new()
		tvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tvb.add_theme_constant_override("separation", 4)
		tm.add_child(tvb)

		var thb := HBoxContainer.new()
		thb.alignment = BoxContainer.ALIGNMENT_CENTER
		thb.add_theme_constant_override("separation", 10)
		tvb.add_child(thb)
		var ttex: Texture2D = _trophy_textures.get(display_trophy, null)
		if ttex != null:
			var ttr := TextureRect.new()
			ttr.texture = ttex
			ttr.custom_minimum_size = Vector2(40, 40)
			ttr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ttr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			thb.add_child(ttr)
		var tlbl := Label.new()
		tlbl.text = "🏆  %s Unlocked!" % tinfo["name"]
		tlbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tlbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tlbl.add_theme_font_size_override("font_size", 14)
		tlbl.add_theme_color_override("font_color", ChessTheme.GOLD_BRIGHT)
		thb.add_child(tlbl)

		if run_state.last_trophy_reset_triggered:
			var reset_lbl := Label.new()
			reset_lbl.text = "♻ Halfway Reset! Rebuild your board in the Shop with $%d." % run_state.money
			reset_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			reset_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			reset_lbl.add_theme_font_size_override("font_size", 12)
			reset_lbl.add_theme_color_override("font_color", Color(1.0, 0.72, 0.58))
			tvb.add_child(reset_lbl)

	# Side-by-side Gold + ELO Summary Pills!
	var summary_row := HBoxContainer.new()
	summary_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	summary_row.add_theme_constant_override("separation", 8)
	_modal_box.add_child(summary_row)

	var gold_card := PanelContainer.new()
	gold_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gold_card.add_theme_stylebox_override("panel", ChessTheme.make_card_style(Color(0.11, 0.22, 0.15), ChessTheme.EMERALD_BRIGHT, 10, 1, 0))
	summary_row.add_child(gold_card)
	var gm := MarginContainer.new()
	gm.add_theme_constant_override("margin_left", 10)
	gm.add_theme_constant_override("margin_right", 10)
	gm.add_theme_constant_override("margin_top", 8)
	gm.add_theme_constant_override("margin_bottom", 8)
	gold_card.add_child(gm)
	var gvb := VBoxContainer.new()
	gvb.add_theme_constant_override("separation", 2)
	gm.add_child(gvb)
	var g_big := Label.new()
	g_big.text = "+$%d Gold" % int(payout.get("total", 0))
	g_big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	g_big.add_theme_font_size_override("font_size", 18)
	g_big.add_theme_color_override("font_color", ChessTheme.EMERALD_BRIGHT)
	gvb.add_child(g_big)
	var g_sub := Label.new()
	g_sub.text = "Bank: $%d" % run_state.money
	g_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	g_sub.add_theme_font_size_override("font_size", 11)
	g_sub.add_theme_color_override("font_color", ChessTheme.TEXT_CREAM)
	gvb.add_child(g_sub)

	var elo_new: int = int(payout.get("elo_new", run_state.player_elo))
	var elo_delta: int = int(payout.get("elo_delta", 0))
	var elo_card := PanelContainer.new()
	elo_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	elo_card.add_theme_stylebox_override("panel", ChessTheme.make_card_style(Color(0.10, 0.16, 0.22), Color(0.38, 0.78, 0.98), 10, 1, 0))
	summary_row.add_child(elo_card)
	var em := MarginContainer.new()
	em.add_theme_constant_override("margin_left", 10)
	em.add_theme_constant_override("margin_right", 10)
	em.add_theme_constant_override("margin_top", 8)
	em.add_theme_constant_override("margin_bottom", 8)
	elo_card.add_child(em)
	var evb := VBoxContainer.new()
	evb.add_theme_constant_override("separation", 2)
	em.add_child(evb)
	var e_big := Label.new()
	e_big.text = "⭐ %d" % elo_new
	e_big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	e_big.add_theme_font_size_override("font_size", 18)
	e_big.add_theme_color_override("font_color", Color(0.56, 0.90, 1.0))
	evb.add_child(e_big)
	var e_sub := Label.new()
	e_sub.text = "%+d ELO" % elo_delta
	e_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	e_sub.add_theme_font_size_override("font_size", 11)
	e_sub.add_theme_color_override("font_color", ChessTheme.TEXT_MUTED)
	evb.add_child(e_sub)

	# Compact Casualty Alert (only when pieces fell or auto-recovered!)
	var cas_notes: Array = payout.get("casualty_notes", [])
	var buyback_pending := run_state.get_unreclaimed_fallen_count()
	if buyback_pending > 0 or not cas_notes.is_empty():
		var ccard := PanelContainer.new()
		ccard.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var cborder := ChessTheme.CRIMSON_BRIGHT if buyback_pending > 0 else ChessTheme.EMERALD_BRIGHT
		var cbg := Color(0.24, 0.09, 0.11) if buyback_pending > 0 else Color(0.09, 0.22, 0.15)
		ccard.add_theme_stylebox_override("panel", ChessTheme.make_card_style(cbg, cborder, 10, 1, 0))
		_modal_box.add_child(ccard)
		var cm := MarginContainer.new()
		cm.add_theme_constant_override("margin_left", 10)
		cm.add_theme_constant_override("margin_right", 10)
		cm.add_theme_constant_override("margin_top", 6)
		cm.add_theme_constant_override("margin_bottom", 6)
		ccard.add_child(cm)
		var clbl := Label.new()
		if buyback_pending > 0:
			clbl.text = "⚠ %d upgraded piece%s lost — rescue in Shop!" % [buyback_pending, "" if buyback_pending == 1 else "s"]
		else:
			clbl.text = "✚ Relic saved your lost piece!"
		clbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		clbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		clbl.add_theme_font_size_override("font_size", 12)
		clbl.add_theme_color_override("font_color", ChessTheme.TEXT_CREAM)
		cm.add_child(clbl)

	# Optional collapsible Gold Breakdown (hidden by default so there's zero receipt clutter!)
	var lines_arr: Array = payout.get("lines", [])
	if lines_arr.size() > 1:
		var receipt := PanelContainer.new()
		receipt.visible = false
		receipt.add_theme_stylebox_override("panel", ChessTheme.make_card_style(ChessTheme.BG_INSET, ChessTheme.BORDER_SUBTLE, 10, 1, 0))
		var rm := MarginContainer.new()
		rm.add_theme_constant_override("margin_left", 12)
		rm.add_theme_constant_override("margin_right", 12)
		rm.add_theme_constant_override("margin_top", 8)
		rm.add_theme_constant_override("margin_bottom", 8)
		receipt.add_child(rm)
		var rvb := VBoxContainer.new()
		rvb.add_theme_constant_override("separation", 4)
		rm.add_child(rvb)

		for line in lines_arr:
			var row := HBoxContainer.new()
			rvb.add_child(row)
			var l := Label.new()
			l.text = line["label"]
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.add_theme_font_size_override("font_size", 12)
			l.add_theme_color_override("font_color", line["color"])
			row.add_child(l)
			var a := Label.new()
			a.text = "+$%d" % line["amount"]
			a.add_theme_font_size_override("font_size", 12)
			a.add_theme_color_override("font_color", ChessTheme.GOLD_BRIGHT if int(line["amount"]) > 0 else ChessTheme.TEXT_MUTED)
			row.add_child(a)

		var details_btn := Button.new()
		details_btn.text = "▾  View Gold Breakdown"
		details_btn.custom_minimum_size = Vector2(0, 32)
		details_btn.add_theme_font_size_override("font_size", 11)
		details_btn.pressed.connect(func():
			receipt.visible = not receipt.visible
			details_btn.text = "▴  Hide Breakdown" if receipt.visible else "▾  View Gold Breakdown"
		)
		_modal_box.add_child(details_btn)
		_modal_box.add_child(receipt)

	if won_whole_run:
		var cab_btn := Button.new()
		cab_btn.text = "🏆  Trophy Cabinet"
		cab_btn.custom_minimum_size = Vector2(0, 48)
		ChessTheme.style_gold_button(cab_btn, 10)
		cab_btn.pressed.connect(_open_trophy_cabinet)
		_modal_box.add_child(cab_btn)

		var mm_btn := Button.new()
		mm_btn.text = "Main Menu"
		mm_btn.custom_minimum_size = Vector2(0, 42)
		mm_btn.pressed.connect(func():
			_modal_layer.visible = false
			_show_screen(AppScreen.TITLE)
		)
		_modal_box.add_child(mm_btn)
	else:
		var btn_row := HBoxContainer.new()
		btn_row.add_theme_constant_override("separation", 8)
		_modal_box.add_child(btn_row)

		var map_btn := Button.new()
		map_btn.text = "🗺  Map"
		map_btn.custom_minimum_size = Vector2(96, 48)
		ChessTheme.style_gold_button(map_btn, 10)
		map_btn.pressed.connect(func():
			_modal_layer.visible = false
			run_state.open_shop()
			_open_campaign_map()
		)
		btn_row.add_child(map_btn)

		var shop_btn := Button.new()
		shop_btn.text = "♛  Continue to Shop  →"
		shop_btn.clip_text = true
		shop_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		shop_btn.custom_minimum_size = Vector2(0, 48)
		ChessTheme.style_primary_button(shop_btn, 10)
		shop_btn.pressed.connect(func():
			_modal_layer.visible = false
			run_state.open_shop()
			_shop_view.open_for_run(run_state)
			_show_screen(AppScreen.SHOP)
		)
		btn_row.add_child(shop_btn)

	_apply_responsive_layout()
	_modal_layer.visible = true


func _show_defeat_modal() -> void:
	for c in _modal_box.get_children():
		c.queue_free()

	var hdr := Label.new()
	hdr.text = "♚  DEFEATED"
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hdr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hdr.add_theme_font_size_override("font_size", 22)
	hdr.add_theme_color_override("font_color", ChessTheme.CRIMSON_BRIGHT)
	_modal_box.add_child(hdr)

	var stats := Label.new()
	stats.text = "Square %d / 64   •   ⭐ %d Peak ELO" % [
		run_state.game_number, run_state.peak_player_elo
	]
	stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stats.add_theme_font_size_override("font_size", 14)
	stats.add_theme_color_override("font_color", ChessTheme.TEXT_CREAM)
	_modal_box.add_child(stats)

	var retry_btn := Button.new()
	retry_btn.text = "▶  Try Again"
	retry_btn.custom_minimum_size = Vector2(0, 48)
	retry_btn.add_theme_font_size_override("font_size", 16)
	ChessTheme.style_primary_button(retry_btn, 10)
	retry_btn.pressed.connect(func(): _start_roguelike_run(run_state.army_mode, run_state.speed_config))
	_modal_box.add_child(retry_btn)

	var cab_btn := Button.new()
	cab_btn.text = "🏆  Trophies"
	cab_btn.custom_minimum_size = Vector2(0, 42)
	ChessTheme.style_gold_button(cab_btn, 10)
	cab_btn.pressed.connect(_open_trophy_cabinet)
	_modal_box.add_child(cab_btn)

	var mm_btn := Button.new()
	mm_btn.text = "Main Menu"
	mm_btn.custom_minimum_size = Vector2(0, 40)
	mm_btn.pressed.connect(func():
		_modal_layer.visible = false
		_show_screen(AppScreen.TITLE)
	)
	_modal_box.add_child(mm_btn)

	_apply_responsive_layout()
	_modal_layer.visible = true


# --- Background AI Thread ---

func _maybe_trigger_ai() -> void:
	if not _is_ai_turn():
		_board_view.interaction_enabled = (engine.status == ChessEngine.GameStatus.ONGOING)
		return

	_board_view.interaction_enabled = false
	_ai_thinking = true
	_ai_request_id += 1
	var req_id := _ai_request_id
	var snapshot := engine.clone()

	var ai_lvl := 5
	var campaign_g := 0
	var fast_clk := false
	if is_roguelike:
		ai_lvl = int(current_encounter.get("ai_level", 1))
		campaign_g = run_state.game_number
		fast_clk = (run_state.speed_config == RoguelikeData.SpeedConfig.BLITZ or run_state.speed_config == RoguelikeData.SpeedConfig.BULLET)
	else:
		match classic_ai_diff:
			ChessAI.Difficulty.EASY: ai_lvl = 2
			ChessAI.Difficulty.MEDIUM: ai_lvl = 5
			_: ai_lvl = 8

	_refresh_status_and_bars()

	# Single-threaded WebAssembly export runs on GitHub Pages without SharedArrayBuffer pthreads
	if OS.has_feature("web"):
		get_tree().create_timer(0.14).timeout.connect(func():
			if req_id != _ai_request_id:
				return
			var web_move: int
			if campaign_g > 0:
				web_move = ai.choose_best_move_for_campaign(snapshot, campaign_g, true)
			else:
				web_move = ai.choose_best_move_for_level(snapshot, ai_lvl, true)
			_on_ai_finished(web_move, req_id)
		)
		return

	if _ai_thread != null and _ai_thread.is_started():
		_ai_thread.wait_to_finish()
	_ai_thread = Thread.new()
	_ai_thread.start(_ai_worker.bind(snapshot, ai_lvl, campaign_g, fast_clk, req_id))


func _ai_worker(snapshot: ChessEngine, ai_lvl: int, campaign_g: int, fast_clk: bool, req_id: int) -> void:
	var t0 := Time.get_ticks_msec()
	var best_move: int
	if campaign_g > 0:
		best_move = ai.choose_best_move_for_campaign(snapshot, campaign_g, fast_clk)
	else:
		best_move = ai.choose_best_move_for_level(snapshot, ai_lvl, fast_clk)
	var min_beat := 55 if fast_clk else 160
	var elapsed := Time.get_ticks_msec() - t0
	if elapsed < min_beat:
		OS.delay_msec(min_beat - elapsed)
	call_deferred("_on_ai_finished", best_move, req_id)


func _on_ai_finished(best_move: int, req_id: int) -> void:
	if _ai_thread != null and _ai_thread.is_started():
		_ai_thread.wait_to_finish()
	if req_id != _ai_request_id:
		return
	_ai_thinking = false
	if best_move != 0 and _is_ai_turn():
		_execute_move(best_move)
	else:
		_board_view.interaction_enabled = (engine.status == ChessEngine.GameStatus.ONGOING)
		_refresh_status_and_bars()


func _cancel_ai_and_join() -> void:
	_ai_request_id += 1
	_ai_thinking = false
	if _ai_thread != null and _ai_thread.is_started():
		_ai_thread.wait_to_finish()


# --- UI Refresh ---

func _refresh_all_ui() -> void:
	_refresh_relic_bar()
	_refresh_encounter_banner()
	_refresh_status_and_bars()
	_refresh_clock_labels()
	_refresh_move_history()
	_update_contextual_buttons()

	_undo_btn.disabled = engine.history.is_empty() or is_roguelike
	var ongoing := engine.status == ChessEngine.GameStatus.ONGOING
	_draw_btn.disabled = not ongoing
	_resign_btn.disabled = not ongoing
	_board_view.interaction_enabled = ongoing and not _is_ai_turn() and not _ai_thinking


func _refresh_relic_bar() -> void:
	if not is_roguelike:
		return
	for c in _relic_bar_hbox.get_children():
		c.queue_free()

	var bank_box := HBoxContainer.new()
	bank_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bank_box.add_theme_constant_override("separation", 6)
	_relic_bar_hbox.add_child(bank_box)
	if _coin_tex != null:
		var ctr := TextureRect.new()
		ctr.texture = _coin_tex
		ctr.custom_minimum_size = Vector2(20, 20)
		ctr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ctr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		bank_box.add_child(ctr)
	var bank_lbl := Label.new()
	bank_lbl.text = "$%d   •   Sq %d/64" % [run_state.money, run_state.game_number]
	bank_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bank_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bank_lbl.add_theme_font_size_override("font_size", 13)
	bank_lbl.add_theme_color_override("font_color", ChessTheme.GOLD_BRIGHT)
	bank_box.add_child(bank_lbl)

	if run_state.passives.is_empty():
		return

	for pid in run_state.passives:
		var pdata: Dictionary = RoguelikeData.PASSIVES[pid]
		var rinfo: Dictionary = RoguelikeData.RARITY_INFO[pdata["rarity"]]
		var pill_btn := Button.new()
		pill_btn.text = "◈ %s" % pdata["name"]
		pill_btn.clip_text = true
		pill_btn.custom_minimum_size = Vector2(0, 26)
		pill_btn.add_theme_font_size_override("font_size", 11)
		pill_btn.add_theme_stylebox_override("normal", ChessTheme.make_button_style(rinfo["bg"], rinfo["color"], 8, 1, 8, 3))
		pill_btn.add_theme_stylebox_override("hover", ChessTheme.make_button_style(rinfo["bg"].lightened(0.12), ChessTheme.GOLD_BRIGHT, 8, 1, 8, 3))
		pill_btn.add_theme_color_override("font_color", rinfo["color"])
		var pcopy := pdata.duplicate()
		var rcol: Color = rinfo["color"]
		pill_btn.pressed.connect(func(): _inspect_relic(pcopy, rcol))
		_relic_bar_hbox.add_child(pill_btn)


func _inspect_relic(pdata: Dictionary, col: Color) -> void:
	_inspector_title.text = "◈  %s" % pdata["name"]
	_inspector_title.add_theme_color_override("font_color", col)
	_inspector_body.text = pdata["desc"]
	_inspector_body.visible = true
	if ChessTheme.is_portrait_or_compact(size):
		_mobile_tab = MobileTab.INFO
		_apply_section_visibility()


func _refresh_encounter_banner() -> void:
	if not is_roguelike or current_encounter.is_empty():
		return
	if current_encounter.get("is_major_boss", false):
		_encounter_banner.add_theme_stylebox_override("panel", ChessTheme.make_card_style(Color(0.28, 0.09, 0.12), ChessTheme.CRIMSON_BRIGHT, 10, 2, 0))
		_encounter_title_lbl.text = "⚔  Boss: %s" % current_encounter["title"]
		_encounter_title_lbl.add_theme_color_override("font_color", Color(1.0, 0.60, 0.56))
	elif current_encounter.get("is_minor_boss", false):
		_encounter_banner.add_theme_stylebox_override("panel", ChessTheme.make_card_style(Color(0.11, 0.20, 0.30), Color(0.42, 0.78, 1.0), 10, 2, 0))
		_encounter_title_lbl.text = "🛡  Mini-Boss: %s" % current_encounter["title"]
		_encounter_title_lbl.add_theme_color_override("font_color", Color(0.58, 0.88, 1.0))
	else:
		_encounter_banner.add_theme_stylebox_override("panel", ChessTheme.make_card_style(Color(0.18, 0.15, 0.09), ChessTheme.GOLD, 10, 2, 0))
		_encounter_title_lbl.text = "Sq %d/64  •  %s" % [current_encounter["game_number"], current_encounter["title"]]
		_encounter_title_lbl.add_theme_color_override("font_color", ChessTheme.GOLD_BRIGHT)

	_encounter_sub_lbl.text = current_encounter["subtitle"]
	var turns := int(engine.match_stats.get("white_turns", 0))
	var par := int(current_encounter["par_turns"])
	var under := maxi(0, par - maxi(1, turns))
	var half_steps := int(ceil(float(under) * 0.5))
	var sp_rate := 2 if run_state.has_passive("blitz_clock") else 1
	var fast_bonus := half_steps * sp_rate
	var base_rew := int(current_encounter.get("base_reward", 5))
	if fast_bonus > 0:
		_run_stats_lbl.text = "Win +$%d   •   Fast Bonus +$%d" % [base_rew, fast_bonus]
	else:
		_run_stats_lbl.text = "Win +$%d" % base_rew


func _update_contextual_buttons() -> void:
	var can_act := engine.status == ChessEngine.GameStatus.ONGOING and not _is_ai_turn() and not _ai_thinking
	var sel_sq := _board_view.get_selected_square()
	_detonate_btn.visible = is_roguelike and can_act and sel_sq != -1 and engine.can_detonate_at(sel_sq)
	_skip_bonus_btn.visible = is_roguelike and can_act and engine.extra_move_sq != -1


func _on_selection_changed(_sel_sq: int) -> void:
	_update_contextual_buttons()


func _on_square_inspected(sq: int) -> void:
	if not is_roguelike or sq < 0 or sq >= 64:
		return
	var p := engine.board[sq]
	if p == ChessEngine.EMPTY:
		return
	var side_str := "Your" if ChessEngine.piece_color(p) == ChessEngine.WHITE else "Enemy"
	var pt := ChessEngine.piece_type(p)
	var ab := engine.ability_masks[sq]
	var st := engine.piece_state[sq]
	var rar := engine.piece_rarity[sq]
	var rinfo: Dictionary = RoguelikeData.RARITY_INFO[rar]
	var sq_alg := ChessEngine.sq_to_algebraic(sq).to_upper()

	var bits := RoguelikeData.get_ability_list(ab)
	if bits.is_empty():
		_inspector_title.text = "♟  %s %s [%s]" % [side_str, ChessEngine.piece_name(pt), sq_alg]
		_inspector_title.add_theme_color_override("font_color", ChessTheme.TEXT_MUTED)
		_inspector_body.visible = false
	else:
		_inspector_title.text = "♟  %s %s [%s]" % [side_str, RoguelikeData.get_piece_display_name(pt, ab), sq_alg]
		_inspector_title.add_theme_color_override("font_color", rinfo["color"])
		var lines: PackedStringArray = []
		for b in bits:
			var info: Dictionary = RoguelikeData.ABILITIES[b]
			var note := ""
			if b == ChessEngine.AB_SHIELDED:
				note = " (Active)" if (st & ChessEngine.STATE_SHIELD) != 0 else " (Broken)"
			elif b == ChessEngine.AB_PHOENIX:
				note = " (Ready)" if (st & ChessEngine.STATE_PHOENIX) != 0 else " (Used)"
			lines.append("• %s%s: %s" % [info["name"], note, info["desc"]])
		_inspector_body.text = "\n".join(lines)
		_inspector_body.visible = true


func _refresh_status_and_bars() -> void:
	if _ai_thinking:
		_status_lbl.text = "♚  Opponent thinking..."
		_status_panel.add_theme_stylebox_override("panel", ChessTheme.make_card_style(Color(0.18, 0.21, 0.29), Color(0.42, 0.54, 0.76), 10, 1, 0))
	else:
		var st_text := engine.get_status_text()
		if is_roguelike and engine.status == ChessEngine.GameStatus.ONGOING:
			if engine.extra_move_sq != -1:
				st_text = "⚡  Bonus Move! Move again or End"
			elif engine.side_to_move == ChessEngine.WHITE and not engine.is_in_check(ChessEngine.WHITE):
				st_text = "Your Turn"
		_status_lbl.text = st_text
		if engine.status == ChessEngine.GameStatus.ONGOING:
			if engine.extra_move_sq != -1:
				_status_panel.add_theme_stylebox_override("panel", ChessTheme.make_card_style(Color(0.32, 0.25, 0.08), ChessTheme.GOLD_BRIGHT, 10, 2, 0))
			elif engine.is_in_check(engine.side_to_move):
				_status_panel.add_theme_stylebox_override("panel", ChessTheme.make_card_style(Color(0.40, 0.12, 0.14), ChessTheme.CRIMSON_BRIGHT, 10, 2, 0))
			else:
				_status_panel.add_theme_stylebox_override("panel", ChessTheme.make_card_style(ChessTheme.BG_SURFACE_ELEVATED, ChessTheme.BORDER_STRONG, 10, 1, 0))
		elif engine.winner == ChessEngine.WHITE:
			_status_panel.add_theme_stylebox_override("panel", ChessTheme.make_card_style(Color(0.13, 0.34, 0.23), ChessTheme.EMERALD_BRIGHT, 10, 2, 0))
		else:
			_status_panel.add_theme_stylebox_override("panel", ChessTheme.make_card_style(Color(0.36, 0.12, 0.16), ChessTheme.CRIMSON_BRIGHT, 10, 2, 0))

	var top_color := ChessEngine.WHITE if _board_view.flipped else ChessEngine.BLACK
	var bot_color := ChessEngine.BLACK if _board_view.flipped else ChessEngine.WHITE

	_top_icon_tr.texture = _avatar_for_color(top_color)
	_bot_icon_tr.texture = _avatar_for_color(bot_color)
	_top_name_lbl.text = _player_label(top_color)
	_bot_name_lbl.text = _player_label(bot_color)

	var bal := engine.get_material_balance()
	_update_captured_bar(_top_cap_box, _top_adv_lbl, top_color, bal)
	_update_captured_bar(_bot_cap_box, _bot_adv_lbl, bot_color, bal)


func _avatar_for_color(color: int) -> Texture2D:
	if color == ChessEngine.WHITE:
		return _w_king_tex
	if is_roguelike and current_encounter.get("is_major_boss", false) and _boss_crown_tex != null:
		return _boss_crown_tex
	if is_roguelike and current_encounter.get("is_minor_boss", false) and _minor_boss_tex != null:
		return _minor_boss_tex
	return _b_king_tex


func _player_label(color: int) -> String:
	var turn_dot := " ●" if (engine.status == ChessEngine.GameStatus.ONGOING and engine.side_to_move == color) else ""
	if is_roguelike:
		if color == ChessEngine.WHITE:
			return "You  ·  %d%s" % [run_state.player_elo, turn_dot]
		var opp_name: String = current_encounter.get("title", "Opponent") if current_encounter.get("is_boss", false) else current_encounter.get("ai_title", "Opponent")
		return "%s  ·  %d%s" % [opp_name, int(current_encounter.get("enemy_elo", 800)), turn_dot]
	var side_str := "White" if color == ChessEngine.WHITE else "Black"
	var role := "Player"
	if classic_mode == ClassicMode.VS_AI_WHITE and color == ChessEngine.BLACK:
		role = "AI (%s)" % _diff_opt.get_item_text(_diff_opt.selected)
	elif classic_mode == ClassicMode.VS_AI_BLACK and color == ChessEngine.WHITE:
		role = "AI (%s)" % _diff_opt.get_item_text(_diff_opt.selected)
	return "%s — %s%s" % [side_str, role, turn_dot]


func _update_captured_bar(box: HBoxContainer, adv_lbl: Label, owner_color: int, balance: int) -> void:
	for child in box.get_children():
		child.queue_free()

	var captured_list: Array[int] = []
	if owner_color == ChessEngine.WHITE:
		captured_list.assign(engine.captured_by_white)
	else:
		captured_list.assign(engine.captured_by_black)
	var victim_color := ChessEngine.opponent(owner_color)
	captured_list.sort_custom(func(a, b): return ChessEngine.piece_value(a) > ChessEngine.piece_value(b))

	var phone_bar := size.x > 0.0 and size.x < 560.0
	var max_icons := 5 if phone_bar else 16
	var icon_dim := 16.0 if phone_bar else 20.0
	var shown := 0
	for pt in captured_list:
		if shown >= max_icons:
			break
		var tex: Texture2D = _board_view.piece_textures.get(victim_color | pt, null)
		if tex != null:
			var tr := TextureRect.new()
			tr.texture = tex
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			tr.custom_minimum_size = Vector2(icon_dim, icon_dim)
			box.add_child(tr)
			shown += 1
	if captured_list.size() > max_icons:
		var more_lbl := Label.new()
		more_lbl.text = "+%d" % (captured_list.size() - max_icons)
		more_lbl.add_theme_font_size_override("font_size", 11)
		more_lbl.add_theme_color_override("font_color", ChessTheme.TEXT_MUTED)
		box.add_child(more_lbl)

	var adv := balance if owner_color == ChessEngine.WHITE else -balance
	adv_lbl.text = ("+%d" % adv) if adv > 0 else ""


func _refresh_move_history() -> void:
	if engine.history.is_empty():
		_move_list.text = "[color=#7b8494]No moves played yet.[/color]"
		return

	var lines: PackedStringArray = []
	var i := 0
	while i < engine.history.size():
		var e1: Dictionary = engine.history[i]
		var move_num: int = e1["move_number"]
		var san1: String = e1["san"]
		if e1["mover"] == ChessEngine.WHITE:
			var san2 := ""
			if i + 1 < engine.history.size() and engine.history[i + 1]["mover"] == ChessEngine.BLACK:
				san2 = engine.history[i + 1]["san"]
				i += 2
			else:
				i += 1
			lines.append("[code][color=#8892a4]%3d.[/color] [color=#f5ecd9]%-10s[/color] [color=#c8d0dc]%-10s[/color][/code]" % [move_num, san1, san2])
		else:
			lines.append("[code][color=#8892a4]%3d.[/color] [color=#8892a4]%-10s[/color] [color=#c8d0dc]%-10s[/color][/code]" % [move_num, "...", san1])
			i += 1
	_move_list.text = "\n".join(lines)


# --- Control Callbacks ---

func _on_classic_mode_changed(index: int) -> void:
	classic_mode = _mode_opt.get_item_id(index) as ClassicMode
	var is_ai := classic_mode != ClassicMode.LOCAL_2P
	_diff_opt.disabled = not is_ai
	_autoflip_chk.visible = not is_ai
	_start_classic_chess()


func _on_restart_pressed() -> void:
	if is_roguelike:
		_start_roguelike_run(run_state.army_mode, run_state.speed_config)
	else:
		_start_classic_chess()


func _on_undo_pressed() -> void:
	if is_roguelike or engine.history.is_empty():
		return
	var was_thinking := _ai_thinking
	_cancel_ai_and_join()
	_board_view.clear_selection()
	if classic_mode == ClassicMode.LOCAL_2P or was_thinking:
		engine.undo_last_move()
	else:
		engine.undo_last_move()
		if _is_ai_turn() and not engine.history.is_empty():
			engine.undo_last_move()
	if engine.history.is_empty():
		_board_view.set_last_move(-1, -1)
	else:
		var prev_m: int = engine.history[-1]["move"]
		_board_view.set_last_move(ChessEngine.move_from(prev_m), ChessEngine.move_to(prev_m))
	_refresh_all_ui()
	_maybe_trigger_ai()


func _on_flip_pressed() -> void:
	_board_view.set_flipped(not _board_view.flipped)
	_refresh_status_and_bars()
	_refresh_clock_labels()


func _on_draw_pressed() -> void:
	if is_roguelike or engine.status != ChessEngine.GameStatus.ONGOING:
		return
	_cancel_ai_and_join()
	engine.agree_draw()
	sfx.play("gameover")
	_board_view.clear_selection()
	_refresh_all_ui()


func _on_resign_pressed() -> void:
	if engine.status != ChessEngine.GameStatus.ONGOING:
		return
	_cancel_ai_and_join()
	var resign_side := ChessEngine.WHITE if is_roguelike else engine.side_to_move
	if not is_roguelike:
		if classic_mode == ClassicMode.VS_AI_WHITE: resign_side = ChessEngine.WHITE
		elif classic_mode == ClassicMode.VS_AI_BLACK: resign_side = ChessEngine.BLACK
	engine.resign(resign_side)
	sfx.play("gameover")
	_board_view.clear_selection()
	_refresh_all_ui()
	if is_roguelike:
		_handle_roguelike_battle_over()


func _on_mute_pressed() -> void:
	sfx.muted = not sfx.muted
	_mute_btn.text = "Sound: Off" if sfx.muted else "Sound: On"
