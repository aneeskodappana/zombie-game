class_name JournalOverlay
extends Control
## PC-first Investigation Journal, Evidence Board (connect clues to deduce),
## Sanctuary Companion Care panel, and Photo Journal. Opened with [J].

signal closed

const ROSTER_SCRIPT := preload("res://core/companion_roster.gd")
const INVESTIGATION_SCRIPT := preload("res://core/investigation_manager.gd")

const BG := Color(0.055, 0.062, 0.048, 0.94)
const CARD := Color(0.09, 0.10, 0.08, 0.96)
const CARD_SEL := Color(0.16, 0.19, 0.13, 0.98)
const BORDER := Color("#5c5140")
const INK := Color("#ede7d7")
const MUTED := Color("#bcbaa7")
const AMBER := Color("#e9b677")
const TEAL := Color("#7dd1c4")
const GREEN := Color("#83c987")

var session
var _tab := 0
var _selected_clue_a := ""
var _selected_clue_b := ""
var _feedback_text := ""
var _feedback_color := AMBER

var _tab_buttons: Array[Button] = []
var _body_box: VBoxContainer
var _feedback_label: Label
var _header_sub: Label

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.025, 0.02, 0.76)
	add_child(dim)

	var frame := PanelContainer.new()
	frame.anchor_left = 0.08
	frame.anchor_right = 0.92
	frame.anchor_top = 0.08
	frame.anchor_bottom = 0.92
	_style_panel(frame, BG, BORDER, 2)
	add_child(frame)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 12)
	frame.add_child(root)

	# Header
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 14)
	root.add_child(header)

	var title_col := VBoxContainer.new()
	title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title_col)

	var title := Label.new()
	title.text = "INVESTIGATION JOURNAL & SANCTUARY LOG"
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", AMBER)
	title_col.add_child(title)

	_header_sub = Label.new()
	_header_sub.add_theme_font_size_override("font_size", 13)
	_header_sub.add_theme_color_override("font_color", MUTED)
	title_col.add_child(_header_sub)

	for i in range(3):
		var names := ["Evidence Board", "Sanctuary & Companions", "Photo Journal"]
		var btn := Button.new()
		btn.text = names[i]
		btn.custom_minimum_size = Vector2(165, 36)
		btn.pressed.connect(func() -> void:
			_tab = i
			_refresh()
		)
		header.add_child(btn)
		_tab_buttons.append(btn)

	var close_btn := Button.new()
	close_btn.text = "Close [J]"
	close_btn.custom_minimum_size = Vector2(96, 36)
	close_btn.pressed.connect(func() -> void: closed.emit())
	header.add_child(close_btn)

	_feedback_label = Label.new()
	_feedback_label.add_theme_font_size_override("font_size", 14)
	_feedback_label.add_theme_color_override("font_color", AMBER)
	_feedback_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(_feedback_label)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(scroll)

	_body_box = VBoxContainer.new()
	_body_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_box.add_theme_constant_override("separation", 10)
	scroll.add_child(_body_box)

func open_board(tab_index := -1) -> void:
	if tab_index >= 0:
		_tab = tab_index
	_feedback_text = ""
	visible = true
	_refresh()

func _refresh() -> void:
	if session == null or session.investigation == null or session.roster == null:
		return
	var inv = session.investigation
	var roster = session.roster
	_header_sub.text = "Clues %d/%d   ·   Deductions %d/%d   ·   Companions %d/%d   ·   Salvage %d   ·   Photos %d" % [
		inv.found_count(), inv.clues.size(),
		inv.solved_count(), inv.deductions.size(),
		roster.rescued_count(), roster.total_count(),
		inv.salvage, inv.photos.size()
	]
	for i in range(_tab_buttons.size()):
		_tab_buttons[i].modulate = AMBER if i == _tab else Color.WHITE

	var active_lead: String = inv.active_lead_text()
	if session.shelter_mission_active():
		active_lead = session.shelter_objective_text()
	_feedback_label.text = _feedback_text if not _feedback_text.is_empty() else ("Active Lead: " + active_lead)
	_feedback_label.add_theme_color_override("font_color", _feedback_color if not _feedback_text.is_empty() else TEAL)

	for child in _body_box.get_children():
		child.queue_free()

	if _tab == 0:
		_build_evidence_tab(inv)
	elif _tab == 1:
		_build_companions_tab(roster)
	else:
		_build_photos_tab(inv)

func _build_evidence_tab(inv: RefCounted) -> void:
	var intro := Label.new()
	intro.text = "Click two discovered clues below to link them on the Evidence Board and deduce the truth."
	intro.add_theme_font_size_override("font_size", 13)
	intro.add_theme_color_override("font_color", MUTED)
	_body_box.add_child(intro)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_box.add_child(grid)

	for cid: String in INVESTIGATION_SCRIPT.CLUE_ORDER:
		var c: Dictionary = inv.clues[cid]
		var found := bool(c.found)
		var selected: bool = (cid == _selected_clue_a or cid == _selected_clue_b)
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_style_panel(card, CARD_SEL if selected else CARD, AMBER if selected else (TEAL if found else BORDER), 2 if selected else 1)
		grid.add_child(card)

		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 4)
		card.add_child(v)

		var top := HBoxContainer.new()
		v.add_child(top)
		var title := Label.new()
		title.text = ("[%s] %s" % [c.tag, c.title]) if found else ("[UNEXPLORED] " + c.location)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title.add_theme_font_size_override("font_size", 15)
		title.add_theme_color_override("font_color", AMBER if found else MUTED)
		top.add_child(title)

		if found:
			var sel_btn := Button.new()
			sel_btn.text = "Selected" if selected else "Pin to Link"
			sel_btn.pressed.connect(func() -> void: _toggle_clue_select(cid))
			top.add_child(sel_btn)

		var loc := Label.new()
		loc.text = "Location: " + c.location
		loc.add_theme_font_size_override("font_size", 12)
		loc.add_theme_color_override("font_color", TEAL if found else MUTED)
		v.add_child(loc)

		var desc := Label.new()
		desc.text = c.summary if found else ("Hint: " + c.hint)
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.add_theme_font_size_override("font_size", 13)
		desc.add_theme_color_override("font_color", INK if found else MUTED)
		v.add_child(desc)

	var action_row := HBoxContainer.new()
	action_row.add_theme_constant_override("separation", 10)
	_body_box.add_child(action_row)

	var a_name := str(inv.clues.get(_selected_clue_a, {}).get("title", "None"))
	var b_name := str(inv.clues.get(_selected_clue_b, {}).get("title", "None"))
	var pair_lbl := Label.new()
	pair_lbl.text = "Link Slot A: %s   +   Slot B: %s" % [a_name, b_name]
	pair_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pair_lbl.add_theme_font_size_override("font_size", 14)
	pair_lbl.add_theme_color_override("font_color", INK)
	action_row.add_child(pair_lbl)

	var deduce_btn := Button.new()
	deduce_btn.text = "Connect & Deduce"
	deduce_btn.custom_minimum_size = Vector2(160, 36)
	deduce_btn.disabled = _selected_clue_a.is_empty() or _selected_clue_b.is_empty()
	deduce_btn.pressed.connect(func() -> void:
		var res: Dictionary = inv.try_deduce(_selected_clue_a, _selected_clue_b)
		if res.ok:
			_feedback_text = "DEDUCTION SOLVED — %s: %s (+%d Salvage)" % [res.title, res.outcome, int(res.salvage)]
			_feedback_color = GREEN
			_selected_clue_a = ""
			_selected_clue_b = ""
			session.rules.say("Deduction solved: %s (+%d Salvage)" % [res.title, int(res.salvage)])
		else:
			_feedback_text = res.msg
			_feedback_color = AMBER
		_refresh()
	)
	action_row.add_child(deduce_btn)

	var clear_btn := Button.new()
	clear_btn.text = "Clear"
	clear_btn.pressed.connect(func() -> void:
		_selected_clue_a = ""
		_selected_clue_b = ""
		_refresh()
	)
	action_row.add_child(clear_btn)

	var solved_hdr := Label.new()
	solved_hdr.text = "SOLVED CASE DEDUCTIONS"
	solved_hdr.add_theme_font_size_override("font_size", 14)
	solved_hdr.add_theme_color_override("font_color", AMBER)
	_body_box.add_child(solved_hdr)

	for d in inv.deductions:
		var box := PanelContainer.new()
		_style_panel(box, CARD, GREEN if d.solved else BORDER, 1)
		_body_box.add_child(box)
		var lbl := Label.new()
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.add_theme_font_size_override("font_size", 13)
		if d.solved:
			lbl.text = "[SOLVED] %s — %s" % [d.title, d.outcome]
			lbl.add_theme_color_override("font_color", GREEN)
		else:
			lbl.text = "[UNSOLVED CASE THREAD] Combine related clues above to uncover this link."
			lbl.add_theme_color_override("font_color", MUTED)
		box.add_child(lbl)

func _toggle_clue_select(cid: String) -> void:
	if _selected_clue_a == cid:
		_selected_clue_a = ""
	elif _selected_clue_b == cid:
		_selected_clue_b = ""
	elif _selected_clue_a.is_empty():
		_selected_clue_a = cid
	elif _selected_clue_b.is_empty():
		_selected_clue_b = cid
	else:
		_selected_clue_a = _selected_clue_b
		_selected_clue_b = cid
	_refresh()

func _build_companions_tab(roster: RefCounted) -> void:
	var ally_card := PanelContainer.new()
	_style_panel(ally_card, CARD, TEAL if roster.ally_contacted else BORDER, 1)
	_body_box.add_child(ally_card)
	var ally_lbl := Label.new()
	ally_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ally_lbl.add_theme_font_size_override("font_size", 14)
	if roster.ally_contacted:
		ally_lbl.text = "RADIO ALLY: %s (%s) — %s" % [roster.ally_name, roster.ally_gender, roster.ally_perk_summary()]
		ally_lbl.add_theme_color_override("font_color", TEAL)
	else:
		ally_lbl.text = "RADIO ALLY: Transmit from Shelter 07 Shortwave Radio or solve Convoy 4 to link with a surviving partner."
		ally_lbl.add_theme_color_override("font_color", MUTED)
	ally_card.add_child(ally_lbl)

	for cid in ROSTER_SCRIPT.COMPANION_ORDER:
		var a: Dictionary = roster.animals[cid]
		var rescued := bool(a.rescued)
		var card := PanelContainer.new()
		_style_panel(card, CARD, GREEN if rescued else BORDER, 1)
		_body_box.add_child(card)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		card.add_child(row)

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info)

		var t := Label.new()
		t.text = "%s — %s  [%s]" % [a.name, a.species, "RESCUED" if rescued else "NEEDS RESCUE: " + a.location]
		t.add_theme_font_size_override("font_size", 15)
		t.add_theme_color_override("font_color", AMBER if rescued else MUTED)
		info.add_child(t)

		var ab := Label.new()
		ab.text = "Ability: %s — %s" % [a.ability, a.desc]
		ab.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ab.add_theme_font_size_override("font_size", 13)
		ab.add_theme_color_override("font_color", INK if rescued else MUTED)
		info.add_child(ab)

		if rescued:
			var stats := Label.new()
			stats.text = "Trust %d%%   ·   Hunger %d%%   ·   Happiness %d%%   ·   Energy %d%%" % [
				int(a.trust), int(a.hunger), int(a.happiness), int(a.energy)
			]
			stats.add_theme_font_size_override("font_size", 13)
			stats.add_theme_color_override("font_color", TEAL)
			info.add_child(stats)

			var btns := VBoxContainer.new()
			row.add_child(btns)
			var pet_btn := Button.new()
			pet_btn.text = "Comfort"
			pet_btn.pressed.connect(func() -> void:
				_feedback_text = roster.comfort(cid)
				_feedback_color = GREEN
				_refresh()
			)
			btns.add_child(pet_btn)

			var feed_btn := Button.new()
			feed_btn.text = "Feed (1 Feed)"
			feed_btn.disabled = session.rules.feed <= 0
			feed_btn.pressed.connect(func() -> void:
				if session.rules.feed > 0:
					session.rules.feed -= 1
					_feedback_text = roster.feed(cid)
					_feedback_color = GREEN
					_refresh()
			)
			btns.add_child(feed_btn)

func _build_photos_tab(inv: RefCounted) -> void:
	var note := Label.new()
	note.text = "Press [P] outdoors or inside the shelter to photograph clues, rescued animals, or wildlife into your Photo Journal (+5 Salvage per new subject)."
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_font_size_override("font_size", 13)
	note.add_theme_color_override("font_color", MUTED)
	_body_box.add_child(note)

	if inv.photos.is_empty():
		var empty := Label.new()
		empty.text = "No field photographs captured yet."
		empty.add_theme_font_size_override("font_size", 14)
		empty.add_theme_color_override("font_color", INK)
		_body_box.add_child(empty)
		return

	for p in inv.photos:
		var card := PanelContainer.new()
		_style_panel(card, CARD, TEAL, 1)
		_body_box.add_child(card)
		var lbl := Label.new()
		lbl.text = "%s  (%s)\n%s" % [p.title, p.time, p.note]
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.add_theme_font_size_override("font_size", 13)
		lbl.add_theme_color_override("font_color", INK)
		card.add_child(lbl)

func _style_panel(panel: PanelContainer, bg: Color, border: Color, bw := 1) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_content_margin_all(12)
	panel.add_theme_stylebox_override("panel", sb)
