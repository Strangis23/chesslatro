class_name TrophyCabinetView
extends Control

## Velvet-lined Grandmaster Trophy Cabinet displaying your earned Ranked Trophies
## (Beginner, Intermediate, Advanced, Master, Grand Master) across all 12 combinations
## of Game Mode (Normal, Unrestricted, Restricted) x Speed (Normal, Rapid, Blitz, Bullet).
## Uses Mode Tabs on mobile (and optional All/Mode filter on desktop) so cards fit cleanly without long pages!

signal back_requested()
signal start_challenge_requested(mode: int, speed: int)

enum CabinetTab {
	NORMAL = 0,
	UNRESTRICTED = 1,
	RESTRICTED = 2,
	RANKS_INFO = 3,
	ALL_MODES = 4,
}

var trophy_mgr: TrophyManager
var _trophy_textures: Dictionary = {}
var _ui_built: bool = false
var _active_tab: int = CabinetTab.NORMAL
var _tab_initialized_for_width: bool = false

var _outer_margin: MarginContainer
var _header_box: BoxContainer
var _title_lbl: Label
var _summary_lbl: Label
var _tab_bar: HFlowContainer
var _tab_buttons: Dictionary = {}
var _legend_card: PanelContainer
var _cases_scroll: ChessTheme.TouchScrollContainer
var _cases_grid: GridContainer


func _ready() -> void:
	_ensure_ui_built()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _ui_built:
		_apply_responsive_metrics()
		if trophy_mgr != null:
			_rebuild_cases()


func _ensure_ui_built() -> void:
	if _ui_built:
		return
	_ui_built = true
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for r in TrophyManager.ORDERED_RANKS:
		var ttex := BoardView.load_texture_safe(TrophyManager.TROPHY_TIERS[r]["icon"])
		if ttex != null:
			_trophy_textures[r] = ttex
	_build_ui()
	_apply_responsive_metrics()


func open_cabinet(tm: TrophyManager) -> void:
	_ensure_ui_built()
	trophy_mgr = tm
	var w := size.x if size.x > 0.0 else 1360.0
	if not _tab_initialized_for_width:
		_tab_initialized_for_width = true
		_active_tab = CabinetTab.NORMAL if w < 880.0 else CabinetTab.ALL_MODES
	elif w < 880.0 and _active_tab == CabinetTab.ALL_MODES:
		_active_tab = CabinetTab.NORMAL
	refresh()


func set_active_tab(tab_id: int) -> void:
	_active_tab = tab_id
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
	root.add_theme_constant_override("separation", 10)
	_outer_margin.add_child(root)

	# --- 1. Pinned Trophy Hall Header ---
	var hdr := PanelContainer.new()
	hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_theme_stylebox_override("panel", ChessTheme.make_card_style(ChessTheme.BG_SURFACE, ChessTheme.GOLD, 14, 2, 8))
	root.add_child(hdr)
	var hm := MarginContainer.new()
	hm.add_theme_constant_override("margin_left", 14)
	hm.add_theme_constant_override("margin_right", 14)
	hm.add_theme_constant_override("margin_top", 10)
	hm.add_theme_constant_override("margin_bottom", 10)
	hdr.add_child(hm)

	_header_box = BoxContainer.new()
	_header_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_header_box.add_theme_constant_override("separation", 8)
	hm.add_child(_header_box)

	var tbox := VBoxContainer.new()
	tbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tbox.add_theme_constant_override("separation", 2)
	_header_box.add_child(tbox)

	_title_lbl = Label.new()
	_title_lbl.text = "🏆  TROPHY CABINET"
	_title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title_lbl.add_theme_font_size_override("font_size", 20)
	_title_lbl.add_theme_color_override("font_color", ChessTheme.GOLD_BRIGHT)
	tbox.add_child(_title_lbl)

	_summary_lbl = Label.new()
	_summary_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_summary_lbl.add_theme_font_size_override("font_size", 12)
	_summary_lbl.add_theme_color_override("font_color", ChessTheme.TEXT_CREAM)
	tbox.add_child(_summary_lbl)

	var back_btn := Button.new()
	back_btn.text = "←  Main Menu"
	back_btn.clip_text = true
	back_btn.custom_minimum_size = Vector2(130, 40)
	ChessTheme.style_gold_button(back_btn, 10)
	back_btn.pressed.connect(func(): back_requested.emit())
	_header_box.add_child(back_btn)

	# --- 2. Mode Tabs Bar ---
	_tab_bar = HFlowContainer.new()
	_tab_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_bar.alignment = FlowContainer.ALIGNMENT_CENTER
	_tab_bar.add_theme_constant_override("h_separation", 6)
	_tab_bar.add_theme_constant_override("v_separation", 6)
	root.add_child(_tab_bar)

	_add_tab_btn(CabinetTab.ALL_MODES, "All (12)")
	_add_tab_btn(CabinetTab.NORMAL, "♟ Normal")
	_add_tab_btn(CabinetTab.UNRESTRICTED, "♛ Unrestricted")
	_add_tab_btn(CabinetTab.RESTRICTED, "♜ Restricted")
	_add_tab_btn(CabinetTab.RANKS_INFO, "ℹ Ranks")

	# --- 3. Trophy Tier Legend Panel (Shown on Ranks tab on mobile, or inline on desktop) ---
	_legend_card = PanelContainer.new()
	_legend_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_legend_card.add_theme_stylebox_override("panel", ChessTheme.make_card_style(ChessTheme.BG_INSET, ChessTheme.BORDER_SUBTLE, 12, 1, 0))
	root.add_child(_legend_card)
	var lm := MarginContainer.new()
	lm.add_theme_constant_override("margin_left", 12)
	lm.add_theme_constant_override("margin_right", 12)
	lm.add_theme_constant_override("margin_top", 10)
	lm.add_theme_constant_override("margin_bottom", 10)
	_legend_card.add_child(lm)

	var leg_flow := HFlowContainer.new()
	leg_flow.alignment = FlowContainer.ALIGNMENT_CENTER
	leg_flow.add_theme_constant_override("h_separation", 16)
	leg_flow.add_theme_constant_override("v_separation", 8)
	lm.add_child(leg_flow)

	for r in TrophyManager.ORDERED_RANKS:
		var tinfo: Dictionary = TrophyManager.TROPHY_TIERS[r]
		var item := HBoxContainer.new()
		item.add_theme_constant_override("separation", 6)
		leg_flow.add_child(item)
		var ttex: Texture2D = _trophy_textures.get(r, null)
		if ttex != null:
			var tr := TextureRect.new()
			tr.texture = ttex
			tr.custom_minimum_size = Vector2(28, 28)
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			item.add_child(tr)
		var lbl := Label.new()
		lbl.text = "%s (Boss %d • Sq %d)" % [tinfo["short"], tinfo["req_bosses"], tinfo["req_square"]]
		lbl.add_theme_font_size_override("font_size", 12)
		lbl.add_theme_color_override("font_color", tinfo["color"])
		item.add_child(lbl)

	# --- 4. Touch-Scrollable Display Cases Grid ---
	_cases_scroll = ChessTheme.TouchScrollContainer.new()
	_cases_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cases_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(_cases_scroll)

	_cases_grid = GridContainer.new()
	_cases_grid.columns = 4
	_cases_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cases_grid.add_theme_constant_override("h_separation", 10)
	_cases_grid.add_theme_constant_override("v_separation", 10)
	_cases_scroll.add_child(_cases_grid)


func _add_tab_btn(tab_id: int, label: String) -> void:
	var btn := Button.new()
	btn.text = label
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(76, 38)
	btn.add_theme_font_size_override("font_size", 12)
	btn.pressed.connect(func():
		_active_tab = tab_id
		refresh()
	)
	_tab_bar.add_child(btn)
	_tab_buttons[tab_id] = btn


func _apply_responsive_metrics() -> void:
	if _outer_margin == null:
		return
	var w := size.x if size.x > 0.0 else 1360.0
	var phone := w < 560.0
	var compact := w < 880.0
	var pad := 10 if phone else (14 if compact else 24)

	_outer_margin.add_theme_constant_override("margin_left", pad)
	_outer_margin.add_theme_constant_override("margin_right", pad)
	_outer_margin.add_theme_constant_override("margin_top", 8 if phone else 14)
	_outer_margin.add_theme_constant_override("margin_bottom", 10 if phone else 18)

	_header_box.vertical = phone
	_title_lbl.text = "🏆  TROPHY CABINET" if phone else "🏆  GRANDMASTER TROPHY CABINET"
	_title_lbl.add_theme_font_size_override("font_size", 18 if phone else 23)
	_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if phone else HORIZONTAL_ALIGNMENT_LEFT
	_summary_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if phone else HORIZONTAL_ALIGNMENT_LEFT

	var all_btn: Button = _tab_buttons.get(CabinetTab.ALL_MODES, null)
	if all_btn != null:
		all_btn.visible = not compact
	if compact and _active_tab == CabinetTab.ALL_MODES:
		_active_tab = CabinetTab.NORMAL

	if phone:
		_cases_grid.columns = 1 if w < 340.0 else 2
	elif compact:
		_cases_grid.columns = 2
	else:
		_cases_grid.columns = 4

	for tid in _tab_buttons.keys():
		var b: Button = _tab_buttons[tid]
		ChessTheme.style_tab_button(b, tid == _active_tab, 9)

	_legend_card.visible = (not compact) or (_active_tab == CabinetTab.RANKS_INFO)
	_cases_scroll.visible = (_active_tab != CabinetTab.RANKS_INFO)


func refresh() -> void:
	if trophy_mgr == null:
		return
	_apply_responsive_metrics()

	var gm_cnt := trophy_mgr.get_grandmaster_count()
	var tot_cnt := trophy_mgr.get_total_trophies_unlocked()
	_summary_lbl.text = "Grand Master: %d / 12 Modes   •   Trophies Earned: %d / 60" % [gm_cnt, tot_cnt]

	_rebuild_cases()


func _rebuild_cases() -> void:
	for c in _cases_grid.get_children():
		c.queue_free()

	if _active_tab == CabinetTab.RANKS_INFO:
		return

	var w := size.x if size.x > 0.0 else 1360.0
	var phone := w < 560.0

	var modes_to_show: Array[int] = []
	if _active_tab == CabinetTab.ALL_MODES:
		modes_to_show = [RoguelikeData.ArmyMode.NORMAL, RoguelikeData.ArmyMode.UNRESTRICTED, RoguelikeData.ArmyMode.RESTRICTED]
	elif _active_tab == CabinetTab.UNRESTRICTED:
		modes_to_show = [RoguelikeData.ArmyMode.UNRESTRICTED]
	elif _active_tab == CabinetTab.RESTRICTED:
		modes_to_show = [RoguelikeData.ArmyMode.RESTRICTED]
	else:
		modes_to_show = [RoguelikeData.ArmyMode.NORMAL]

	for mode_id in modes_to_show:
		var minfo: Dictionary = RoguelikeData.MODE_INFO[mode_id]
		for speed_id in [RoguelikeData.SpeedConfig.NORMAL, RoguelikeData.SpeedConfig.RAPID, RoguelikeData.SpeedConfig.BLITZ, RoguelikeData.SpeedConfig.BULLET]:
			var sinfo: Dictionary = RoguelikeData.SPEED_INFO[speed_id]
			var rec := trophy_mgr.get_slot_record(mode_id, speed_id)
			var highest: int = int(rec["highest_trophy"])
			var bosses: int = int(rec["bosses_beaten"])
			var best_g: int = int(rec["best_game"])
			var tinfo: Dictionary = TrophyManager.TROPHY_TIERS[highest]

			var is_gm := (highest >= TrophyManager.TROPHY_GRANDMASTER)
			var bd_col: Color = ChessTheme.GOLD_BRIGHT if is_gm else (tinfo["color"] if highest > 0 else ChessTheme.BORDER_SUBTLE)
			var bg_col: Color = Color(0.20, 0.16, 0.08) if is_gm else ChessTheme.BG_SURFACE

			var card := PanelContainer.new()
			card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			card.add_theme_stylebox_override("panel", ChessTheme.make_card_style(bg_col, bd_col, 12, 2 if highest > 0 else 1, 6))
			_cases_grid.add_child(card)

			var m := MarginContainer.new()
			var cpad := 8 if phone else 12
			m.add_theme_constant_override("margin_left", cpad)
			m.add_theme_constant_override("margin_right", cpad)
			m.add_theme_constant_override("margin_top", cpad)
			m.add_theme_constant_override("margin_bottom", cpad)
			card.add_child(m)

			var vb := VBoxContainer.new()
			vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			vb.add_theme_constant_override("separation", 4 if phone else 6)
			m.add_child(vb)

			var hdr := Label.new()
			hdr.text = sinfo["name"] if (_active_tab != CabinetTab.ALL_MODES and phone) else ("%s • %s" % [minfo["short"], sinfo["short"]])
			hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			hdr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			hdr.add_theme_font_size_override("font_size", 12 if phone else 13)
			hdr.add_theme_color_override("font_color", ChessTheme.TEXT_PRIMARY)
			vb.add_child(hdr)

			# Centerpiece 3D Trophy Pedestal
			var ped_tex: Texture2D = _trophy_textures.get(highest if highest > 0 else TrophyManager.TROPHY_BEGINNER, null)
			if ped_tex != null:
				var tr := TextureRect.new()
				tr.texture = ped_tex
				var pdim := 52.0 if phone else 68.0
				tr.custom_minimum_size = Vector2(pdim, pdim)
				tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				tr.modulate = Color.WHITE if highest > 0 else Color(0.08, 0.09, 0.12, 0.55)
				vb.add_child(tr)

			var rlbl := Label.new()
			rlbl.text = tinfo["short"] if phone else tinfo["name"]
			rlbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			rlbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			rlbl.add_theme_font_size_override("font_size", 13 if phone else 14)
			rlbl.add_theme_color_override("font_color", tinfo["color"])
			vb.add_child(rlbl)

			# 5-pip mini trophy row showing unlocked tiers for this slot
			var pip_row := HBoxContainer.new()
			pip_row.alignment = BoxContainer.ALIGNMENT_CENTER
			pip_row.add_theme_constant_override("separation", 2 if phone else 4)
			vb.add_child(pip_row)
			var pip_sz := 16.0 if phone else 21.0
			for r in TrophyManager.ORDERED_RANKS:
				var req_b: int = int(TrophyManager.TROPHY_TIERS[r]["req_bosses"])
				var owned := bosses >= req_b
				var ptex: Texture2D = _trophy_textures.get(r, null)
				if ptex != null:
					var ptr := TextureRect.new()
					ptr.texture = ptex
					ptr.custom_minimum_size = Vector2(pip_sz, pip_sz)
					ptr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
					ptr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
					ptr.modulate = Color.WHITE if owned else Color(0.15, 0.17, 0.22, 0.45)
					ptr.tooltip_text = "%s (Boss %d)" % [TrophyManager.TROPHY_TIERS[r]["name"], req_b]
					pip_row.add_child(ptr)

			var best_elo: int = int(rec.get("best_elo", 0))
			var prog := Label.new()
			if best_elo > 0:
				prog.text = "Sq %d/64 • %d ELO" % [best_g, best_elo]
			else:
				prog.text = "Sq %d/64 • %d/8 Bosses" % [best_g, bosses]
			prog.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			prog.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			prog.add_theme_font_size_override("font_size", 10 if phone else 11)
			prog.add_theme_color_override("font_color", ChessTheme.TEXT_MUTED)
			vb.add_child(prog)

			var play_btn := Button.new()
			play_btn.text = "Play →" if phone else ("Play Again →" if is_gm else "Play Challenge →")
			play_btn.clip_text = true
			play_btn.custom_minimum_size = Vector2(0, 36 if phone else 38)
			if is_gm:
				ChessTheme.style_gold_button(play_btn, 8)
			else:
				ChessTheme.style_primary_button(play_btn, 8)
			var m_copy: int = mode_id
			var s_copy: int = speed_id
			play_btn.pressed.connect(func(): start_challenge_requested.emit(m_copy, s_copy))
			vb.add_child(play_btn)
