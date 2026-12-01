class_name ChessTheme
extends RefCounted

## Modern Chess-Themed UI Design System ("Grandmaster Club x Balatro"):
## Warm obsidian-mahogany surfaces, burnished brass & championship gold accents,
## tournament emerald CTAs, soft elevation shadows, and thumb-friendly touch metrics.

# Core Palette
const BG_DEEP := Color(0.067, 0.075, 0.098, 1.0)
const BG_SURFACE := Color(0.114, 0.129, 0.165, 1.0)
const BG_SURFACE_ELEVATED := Color(0.149, 0.169, 0.216, 1.0)
const BG_INSET := Color(0.078, 0.088, 0.114, 1.0)

const GOLD := Color(0.94, 0.76, 0.34, 1.0)
const GOLD_BRIGHT := Color(1.0, 0.87, 0.48, 1.0)
const GOLD_DIM := Color(0.56, 0.45, 0.22, 1.0)

const EMERALD := Color(0.18, 0.58, 0.40, 1.0)
const EMERALD_BRIGHT := Color(0.28, 0.78, 0.54, 1.0)

const CRIMSON := Color(0.72, 0.20, 0.24, 1.0)
const CRIMSON_BRIGHT := Color(0.95, 0.36, 0.40, 1.0)

const BORDER_SUBTLE := Color(0.22, 0.25, 0.32, 1.0)
const BORDER_STRONG := Color(0.32, 0.36, 0.45, 1.0)

const TEXT_PRIMARY := Color(0.95, 0.94, 0.91, 1.0)
const TEXT_MUTED := Color(0.68, 0.73, 0.81, 1.0)
const TEXT_CREAM := Color(0.96, 0.90, 0.78, 1.0)

# Board Square Palette (used on both main chessboard & Shop 2x8 army board)
const SQ_LIGHT := Color(0.93, 0.87, 0.76, 1.0)
const SQ_DARK := Color(0.51, 0.36, 0.25, 1.0)


class ChessBackdrop extends Control:
	## Draws a subtle, modern geometric chessboard pattern + warm spotlight vignette
	## so every screen immediately feels chess-themed without visual clutter.
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESIZED:
			queue_redraw()

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), BG_DEEP, true)

		# Subtle oversized chessboard tile motif
		var tile := clampf(maxf(size.x, size.y) / 14.0, 56.0, 110.0)
		var cols := int(ceil(size.x / tile)) + 1
		var rows := int(ceil(size.y / tile)) + 1
		var checker_col := Color(0.105, 0.118, 0.152, 0.36)

		for r in range(rows):
			for c in range(cols):
				if ((r + c) & 1) == 0:
					draw_rect(Rect2(Vector2(c * tile, r * tile), Vector2(tile, tile)), checker_col, true)

		# Subtle warm gold top accent hairline
		draw_line(Vector2(0, 1), Vector2(size.x, 1), Color(GOLD.r, GOLD.g, GOLD.b, 0.22), 2.0)


class TouchScrollContainer extends ScrollContainer:
	## Mobile-first ScrollContainer that allows touch-dragging from ANYWHERE inside
	## its bounds — even when the user's finger starts directly on a Button, OptionButton,
	## or card PanelContainer — without firing accidental button presses on release.
	var _touch_down: bool = false
	var _dragging: bool = false
	var _muted_buttons: Array[BaseButton] = []
	var _start_pos: Vector2 = Vector2.ZERO
	var _start_v_scroll: float = 0.0
	const DRAG_DEADZONE := 10.0

	func _init() -> void:
		horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		follow_focus = false
		scroll_deadzone = int(DRAG_DEADZONE)

	func _ready() -> void:
		set_process_input(true)

	func _can_scroll_vertically() -> bool:
		var vbar := get_v_scroll_bar()
		return vbar != null and vbar.max_value > size.y + 1.0

	func _event_pos(ev: InputEvent) -> Vector2:
		if ev is InputEventMouse:
			return (ev as InputEventMouse).position
		if ev is InputEventScreenTouch:
			return (ev as InputEventScreenTouch).position
		if ev is InputEventScreenDrag:
			return (ev as InputEventScreenDrag).position
		return Vector2.ZERO

	func _input(event: InputEvent) -> void:
		if not is_visible_in_tree():
			_touch_down = false
			_dragging = false
			return

		if event is InputEventScreenTouch:
			var st := event as InputEventScreenTouch
			if not st.pressed and _dragging:
				_mute_buttons_for_release()
				call_deferred("_restore_muted_buttons")
			return

		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT:
				var p := _event_pos(mb)
				if mb.pressed:
					if get_global_rect().has_point(p) and _can_scroll_vertically():
						_touch_down = true
						_dragging = false
						_start_pos = p
						_start_v_scroll = float(scroll_vertical)
					else:
						_touch_down = false
						_dragging = false
				else:
					var was_dragging := _dragging
					_touch_down = false
					_dragging = false
					if was_dragging:
						_mute_buttons_for_release()
						call_deferred("_restore_muted_buttons")
		elif event is InputEventScreenDrag and _touch_down:
			var sd := event as InputEventScreenDrag
			var dy_t := sd.position.y - _start_pos.y
			if not _dragging and absf(dy_t) > DRAG_DEADZONE:
				_dragging = true
			if _dragging:
				var max_sc_t := maxi(0, int(get_v_scroll_bar().max_value - size.y))
				var target_vt := clampi(int(roundf(_start_v_scroll - dy_t)), 0, max_sc_t)
				get_v_scroll_bar().value = float(target_vt)
				scroll_vertical = target_vt
				var vp_t := get_viewport()
				if vp_t != null:
					vp_t.set_input_as_handled()
		elif event is InputEventMouseMotion and _touch_down:
			var mm := event as InputEventMouseMotion
			var p2 := _event_pos(mm)
			var dy := p2.y - _start_pos.y
			if not _dragging and absf(dy) > DRAG_DEADZONE:
				_dragging = true
			if _dragging:
				var max_sc := maxi(0, int(get_v_scroll_bar().max_value - size.y))
				var target_v := clampi(int(roundf(_start_v_scroll - dy)), 0, max_sc)
				get_v_scroll_bar().value = float(target_v)
				scroll_vertical = target_v
				var vp := get_viewport()
				if vp != null:
					vp.set_input_as_handled()

	func _mute_buttons_for_release() -> void:
		_collect_active_buttons(self)
		for b in _muted_buttons:
			if is_instance_valid(b):
				b.disabled = true

	func _collect_active_buttons(n: Node) -> void:
		if n is BaseButton:
			var bb := n as BaseButton
			if not bb.disabled:
				_muted_buttons.append(bb)
		for ch in n.get_children():
			_collect_active_buttons(ch)

	func _restore_muted_buttons() -> void:
		for b in _muted_buttons:
			if is_instance_valid(b):
				b.disabled = false
		_muted_buttons.clear()


static func build_global_theme() -> Theme:
	var t := Theme.new()

	# Default sleek button styling (replaces raw Godot grey buttons everywhere)
	var btn_normal := make_button_style(Color(0.165, 0.188, 0.242), BORDER_STRONG, 10)
	var btn_hover := make_button_style(Color(0.215, 0.245, 0.312), GOLD_DIM.lightened(0.25), 10)
	var btn_pressed := make_button_style(Color(0.125, 0.145, 0.188), GOLD, 10)
	var btn_disabled := make_button_style(Color(0.11, 0.12, 0.15, 0.75), Color(0.18, 0.20, 0.25, 0.6), 10)
	var btn_focus := make_card_style(Color(0, 0, 0, 0), GOLD, 10, 2, 0)

	t.set_stylebox("normal", "Button", btn_normal)
	t.set_stylebox("hover", "Button", btn_hover)
	t.set_stylebox("pressed", "Button", btn_pressed)
	t.set_stylebox("disabled", "Button", btn_disabled)
	t.set_stylebox("focus", "Button", btn_focus)
	t.set_color("font_color", "Button", TEXT_PRIMARY)
	t.set_color("font_hover_color", "Button", GOLD_BRIGHT)
	t.set_color("font_pressed_color", "Button", Color.WHITE)
	t.set_color("font_disabled_color", "Button", Color(0.45, 0.48, 0.55))
	t.set_font_size("font_size", "Button", 14)

	# OptionButton & PopupMenu styling (thumb-friendly mobile dropdown rows)
	t.set_stylebox("normal", "OptionButton", btn_normal)
	t.set_stylebox("hover", "OptionButton", btn_hover)
	t.set_stylebox("pressed", "OptionButton", btn_pressed)
	t.set_stylebox("disabled", "OptionButton", btn_disabled)
	t.set_color("font_color", "OptionButton", TEXT_PRIMARY)

	var pm_panel := make_card_style(Color(0.10, 0.115, 0.15, 0.98), GOLD, 10, 2, 12)
	pm_panel.content_margin_left = 10
	pm_panel.content_margin_right = 10
	pm_panel.content_margin_top = 8
	pm_panel.content_margin_bottom = 8
	var pm_hover := make_card_style(Color(0.22, 0.25, 0.33), GOLD_DIM, 6, 1, 0)
	t.set_stylebox("panel", "PopupMenu", pm_panel)
	t.set_stylebox("hover", "PopupMenu", pm_hover)
	t.set_color("font_color", "PopupMenu", TEXT_PRIMARY)
	t.set_color("font_hover_color", "PopupMenu", GOLD_BRIGHT)
	t.set_font_size("font_size", "PopupMenu", 15)
	t.set_constant("v_separation", "PopupMenu", 12)

	# Sleek slim scrollbars for mobile & desktop
	var sb_grab := StyleBoxFlat.new()
	sb_grab.bg_color = Color(0.32, 0.36, 0.46, 0.75)
	sb_grab.set_corner_radius_all(4)
	sb_grab.content_margin_left = 4
	sb_grab.content_margin_right = 4
	var sb_grab_hl := sb_grab.duplicate() as StyleBoxFlat
	sb_grab_hl.bg_color = GOLD
	var sb_bg := StyleBoxFlat.new()
	sb_bg.bg_color = Color(0.06, 0.07, 0.09, 0.45)
	sb_bg.set_corner_radius_all(4)
	sb_bg.content_margin_left = 4
	sb_bg.content_margin_right = 4
	t.set_stylebox("grabber", "VScrollBar", sb_grab)
	t.set_stylebox("grabber_highlight", "VScrollBar", sb_grab_hl)
	t.set_stylebox("grabber_pressed", "VScrollBar", sb_grab_hl)
	t.set_stylebox("scroll", "VScrollBar", sb_bg)

	# Tooltip panel styling
	var tt_sb := make_card_style(Color(0.08, 0.09, 0.12, 0.96), GOLD, 8, 1, 8)
	tt_sb.content_margin_left = 10
	tt_sb.content_margin_right = 10
	tt_sb.content_margin_top = 6
	tt_sb.content_margin_bottom = 6
	t.set_stylebox("panel", "TooltipPanel", tt_sb)
	t.set_color("font_color", "TooltipLabel", TEXT_CREAM)

	return t


static func make_card_style(
	bg: Color,
	border: Color,
	radius: int = 12,
	border_w: int = 1,
	shadow_sz: int = 8
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.anti_aliasing = true
	if shadow_sz > 0:
		sb.shadow_color = Color(0.0, 0.0, 0.0, 0.36)
		sb.shadow_size = shadow_sz
		sb.shadow_offset = Vector2(0, 3)
	return sb


static func make_button_style(
	bg: Color,
	border: Color,
	radius: int = 10,
	border_w: int = 1,
	pad_h: int = 14,
	pad_v: int = 8
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.border_width_bottom = border_w + 1
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	sb.anti_aliasing = true
	return sb


static func style_primary_button(btn: Button, radius: int = 10) -> void:
	btn.add_theme_stylebox_override("normal", make_button_style(EMERALD, EMERALD_BRIGHT, radius, 2, 16, 10))
	btn.add_theme_stylebox_override("hover", make_button_style(EMERALD.lightened(0.10), EMERALD_BRIGHT.lightened(0.15), radius, 2, 16, 10))
	btn.add_theme_stylebox_override("pressed", make_button_style(EMERALD.darkened(0.14), GOLD, radius, 2, 16, 10))
	btn.add_theme_color_override("font_color", Color.WHITE)
	btn.add_theme_color_override("font_hover_color", Color(0.95, 1.0, 0.96))


static func style_gold_button(btn: Button, radius: int = 10) -> void:
	btn.add_theme_stylebox_override("normal", make_button_style(Color(0.32, 0.24, 0.09), GOLD, radius, 2, 16, 10))
	btn.add_theme_stylebox_override("hover", make_button_style(Color(0.42, 0.32, 0.12), GOLD_BRIGHT, radius, 2, 16, 10))
	btn.add_theme_stylebox_override("pressed", make_button_style(Color(0.24, 0.18, 0.07), GOLD_BRIGHT, radius, 2, 16, 10))
	btn.add_theme_color_override("font_color", GOLD_BRIGHT)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)


static func style_danger_button(btn: Button, radius: int = 10) -> void:
	btn.add_theme_stylebox_override("normal", make_button_style(CRIMSON, CRIMSON_BRIGHT, radius, 2, 14, 8))
	btn.add_theme_stylebox_override("hover", make_button_style(CRIMSON.lightened(0.12), Color(1.0, 0.65, 0.55), radius, 2, 14, 8))
	btn.add_theme_stylebox_override("pressed", make_button_style(CRIMSON.darkened(0.15), GOLD, radius, 2, 14, 8))
	btn.add_theme_color_override("font_color", Color.WHITE)


static func style_tab_button(btn: Button, active: bool, radius: int = 9) -> void:
	btn.clip_text = true
	if active:
		btn.add_theme_stylebox_override("normal", make_button_style(Color(0.30, 0.23, 0.08), GOLD_BRIGHT, radius, 2, 8, 7))
		btn.add_theme_stylebox_override("hover", make_button_style(Color(0.36, 0.28, 0.10), GOLD_BRIGHT, radius, 2, 8, 7))
		btn.add_theme_stylebox_override("pressed", make_button_style(Color(0.24, 0.18, 0.07), GOLD_BRIGHT, radius, 2, 8, 7))
		btn.add_theme_color_override("font_color", GOLD_BRIGHT)
		btn.add_theme_color_override("font_hover_color", Color.WHITE)
	else:
		btn.add_theme_stylebox_override("normal", make_button_style(Color(0.13, 0.145, 0.188), BORDER_SUBTLE, radius, 1, 8, 7))
		btn.add_theme_stylebox_override("hover", make_button_style(Color(0.18, 0.20, 0.26), BORDER_STRONG, radius, 1, 8, 7))
		btn.add_theme_stylebox_override("pressed", make_button_style(Color(0.15, 0.17, 0.22), GOLD_DIM, radius, 1, 8, 7))
		btn.add_theme_color_override("font_color", TEXT_MUTED)
		btn.add_theme_color_override("font_hover_color", TEXT_PRIMARY)


static func is_portrait_or_compact(rect_size: Vector2) -> bool:
	if rect_size.x <= 0.0 or rect_size.y <= 0.0:
		return false
	return rect_size.x < 880.0 or rect_size.x < rect_size.y * 0.98
