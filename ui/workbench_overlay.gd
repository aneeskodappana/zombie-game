class_name WorkbenchOverlay
extends Control
## PC modal for Shelter 07 Workbench (crafting, vehicle repair, sanctuary upgrades)
## and Shortwave Radio Ally customization (choose teammate gender, name, and role).

signal closed

const BG := Color(0.055, 0.062, 0.048, 0.95)
const CARD := Color(0.09, 0.10, 0.08, 0.96)
const BORDER := Color("#5c5140")
const INK := Color("#ede7d7")
const MUTED := Color("#bcbaa7")
const AMBER := Color("#e9b677")
const TEAL := Color("#7dd1c4")
const GREEN := Color("#83c987")

var session
var mode := "workbench"  # "workbench" or "radio_ally"
var _title_lbl: Label
var _sub_lbl: Label
var _msg_lbl: Label
var _body: VBoxContainer

var _ally_gender := "Girl"
var _ally_role := "Navigator"
var _ally_name_input: LineEdit

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.025, 0.02, 0.76)
	add_child(dim)

	var frame := PanelContainer.new()
	frame.anchor_left = 0.20
	frame.anchor_right = 0.80
	frame.anchor_top = 0.12
	frame.anchor_bottom = 0.88
	_style_panel(frame, BG, BORDER, 2)
	add_child(frame)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	frame.add_child(root)

	var hdr := HBoxContainer.new()
	root.add_child(hdr)

	var tcol := VBoxContainer.new()
	tcol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(tcol)

	_title_lbl = Label.new()
	_title_lbl.add_theme_font_size_override("font_size", 20)
	_title_lbl.add_theme_color_override("font_color", AMBER)
	tcol.add_child(_title_lbl)

	_sub_lbl = Label.new()
	_sub_lbl.add_theme_font_size_override("font_size", 13)
	_sub_lbl.add_theme_color_override("font_color", MUTED)
	tcol.add_child(_sub_lbl)

	var close_btn := Button.new()
	close_btn.text = "Close [Esc]"
	close_btn.custom_minimum_size = Vector2(100, 34)
	close_btn.pressed.connect(func() -> void: closed.emit())
	hdr.add_child(close_btn)

	_msg_lbl = Label.new()
	_msg_lbl.add_theme_font_size_override("font_size", 14)
	_msg_lbl.add_theme_color_override("font_color", TEAL)
	_msg_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(_msg_lbl)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(scroll)

	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 8)
	scroll.add_child(_body)

func open_workbench(msg := "") -> void:
	mode = "workbench"
	visible = true
	_msg_lbl.text = msg
	_refresh()

func open_radio_ally(msg := "") -> void:
	mode = "radio_ally"
	if session != null and session.roster != null:
		_ally_gender = session.roster.ally_gender
		_ally_role = session.roster.ally_role
	visible = true
	_msg_lbl.text = msg
	_refresh()

func _refresh() -> void:
	if session == null:
		return
	for child in _body.get_children():
		child.queue_free()
	if mode == "workbench":
		_build_workbench()
	else:
		_build_radio_ally()

func _build_workbench() -> void:
	var inv = session.investigation
	_title_lbl.text = "SHELTER 07 WORKBENCH & UPGRADES"
	_sub_lbl.text = "Salvage: %d   ·   Decoys: %d   ·   Bolts: %d   ·   Fuel: %d   ·   Feed: %d   ·   Meals: %d" % [
		inv.salvage, session.decoys, session.weapon_reserve(3), session.weapon_reserve(4), session.rules.feed, session.rules.meals
	]
	var crafter_bonus: bool = session.roster.ally_contacted and session.roster.ally_role == "Crafter"

	_add_action_row(
		"Craft Thrown Decoys (+%d)" % (3 if crafter_bonus else 2),
		"Creates acoustic distraction flares (Q) to lure hearing-sensitive infected away.",
		"6 Salvage",
		inv.salvage < 6,
		func() -> void:
			inv.salvage -= 6
			var gained := 3 if crafter_bonus else 2
			session.decoys += gained
			_msg_lbl.text = "Crafted %d Thrown Decoys." % gained
			_refresh()
	)

	_add_action_row(
		"Fletch Crossbow Bolts (+%d)" % (8 if crafter_bonus else 6),
		"Silent bolts for the Hunting Crossbow (Slot 4).",
		"6 Salvage",
		inv.salvage < 6,
		func() -> void:
			inv.salvage -= 6
			var gained := 8 if crafter_bonus else 6
			session.add_weapon_reserve(3, gained)
			_msg_lbl.text = "Fletched %d Crossbow Bolts." % gained
			_refresh()
	)

	_add_action_row(
		"Refine Flamethrower Fuel (+%d)" % (140 if crafter_bonus else 100),
		"Pressurized fuel canisters for the Flamethrower (Slot 5).",
		"6 Salvage",
		inv.salvage < 6,
		func() -> void:
			inv.salvage -= 6
			var gained := 140 if crafter_bonus else 100
			session.add_weapon_reserve(4, gained)
			_msg_lbl.text = "Refined +%d Flamethrower Fuel." % gained
			_refresh()
	)

	_add_action_row(
		"Prepare Animal Feed (+2) & Field Ration (+1)",
		"Nourishes rescued companions at the Sanctuary and restores your food supply.",
		"5 Salvage",
		inv.salvage < 5,
		func() -> void:
			inv.salvage -= 5
			session.rules.feed += 2
			session.rules.meals += 1
			_msg_lbl.text = "Prepared +2 Animal Feed and +1 Ration."
			_refresh()
	)

	if is_instance_valid(session.cruiser) and not session.cruiser.destroyed and session.cruiser.hull_health < 99.0:
		_add_action_row(
			"Patch Cruiser Hull (+50% Integrity)",
			"Reinforces chassis and repairs engine wear (Currently %d%%)." % int(session.cruiser.hull_health),
			"8 Salvage",
			inv.salvage < 8,
			func() -> void:
				inv.salvage -= 8
				session.cruiser.hull_health = minf(100.0, session.cruiser.hull_health + 50.0)
				_msg_lbl.text = "Cruiser hull repaired to %d%%." % int(session.cruiser.hull_health)
				_refresh()
		)

	if inv.clues["relay_sample"].found and not inv.sample_analyzed:
		_add_action_row(
			"Analyze Chrysalis Bio-Sample",
			"Run field microscope test on Strain 04 sample recovered from North Relay.",
			"Free",
			false,
			func() -> void:
				inv.sample_analyzed = true
				inv.salvage += 12
				_msg_lbl.text = "Sample analyzed! Strain 04 weakens in clean mountain air (+12 Salvage)."
				session.rules.say("Sample analysis complete (+12 Salvage).")
				_refresh()
		)

	_add_action_row(
		"Upgrade: Solar Capacitor" + (" [INSTALLED]" if session.solar_upgraded else ""),
		"Cuts flashlight/UV drain by 35% and boosts battery reserve by +25%.",
		"Installed" if session.solar_upgraded else "18 Salvage",
		session.solar_upgraded or inv.salvage < 18,
		func() -> void:
			inv.salvage -= 18
			session.solar_upgraded = true
			session.rules.power = minf(100.0, session.rules.power + 25.0)
			_msg_lbl.text = "Solar Capacitor installed! Torch efficiency improved."
			_refresh()
	)

	_add_action_row(
		"Upgrade: Sanctuary Animal Haven" + (" [INSTALLED]" if session.sanctuary_upgraded else ""),
		"Improves companion shelter bedding, feeding trough, and boosts trust across all rescued animals.",
		"Installed" if session.sanctuary_upgraded else "18 Salvage",
		session.sanctuary_upgraded or inv.salvage < 18,
		func() -> void:
			inv.salvage -= 18
			session.sanctuary_upgraded = true
			session.roster.feed_sanctuary()
			_msg_lbl.text = "Sanctuary Animal Haven built! Rescued companions are thriving."
			_refresh()
	)

func _build_radio_ally() -> void:
	_title_lbl.text = "SHORTWAVE CONTACT — CHOOSE YOUR PARTNER"
	_sub_lbl.text = "A surviving responder answered Shelter 07 on 142.8 MHz. Choose who guides and supports you ahead."

	var card := PanelContainer.new()
	_style_panel(card, CARD, TEAL, 1)
	_body.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	card.add_child(v)

	var g_row := HBoxContainer.new()
	g_row.add_theme_constant_override("separation", 8)
	v.add_child(g_row)
	var g_lbl := Label.new()
	g_lbl.text = "Partner Identity:"
	g_lbl.custom_minimum_size = Vector2(140, 0)
	g_lbl.add_theme_color_override("font_color", INK)
	g_row.add_child(g_lbl)
	for g in ["Girl", "Boy"]:
		var btn := Button.new()
		btn.text = g
		btn.modulate = AMBER if _ally_gender == g else Color.WHITE
		btn.pressed.connect(func() -> void:
			_ally_gender = g
			if _ally_name_input != null and (_ally_name_input.text == "Maya" or _ally_name_input.text == "Liam"):
				_ally_name_input.text = "Maya" if g == "Girl" else "Liam"
			_refresh()
		)
		g_row.add_child(btn)

	var n_row := HBoxContainer.new()
	n_row.add_theme_constant_override("separation", 8)
	v.add_child(n_row)
	var n_lbl := Label.new()
	n_lbl.text = "Partner Name:"
	n_lbl.custom_minimum_size = Vector2(140, 0)
	n_lbl.add_theme_color_override("font_color", INK)
	n_row.add_child(n_lbl)
	_ally_name_input = LineEdit.new()
	_ally_name_input.custom_minimum_size = Vector2(220, 32)
	_ally_name_input.text = session.roster.ally_name if session.roster.ally_contacted else ("Maya" if _ally_gender == "Girl" else "Liam")
	n_row.add_child(_ally_name_input)

	var r_hdr := Label.new()
	r_hdr.text = "Specialty Role (equal story importance, distinct survival perk):"
	r_hdr.add_theme_color_override("font_color", AMBER)
	v.add_child(r_hdr)

	var roles := {
		"Medic": "Boosts meal and sleep healing by +25%.",
		"Navigator": "Extends Owl/Scent recon & reduces outdoor zombie sight by 10%.",
		"Crafter": "Grants bonus decoys and bolts whenever crafting at the workbench.",
		"Mechanic": "Automatically patches Cruiser hull integrity when parked at Shelter 07.",
	}
	for role in roles:
		var r_btn := Button.new()
		r_btn.text = "%s — %s" % [role, roles[role]]
		r_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		r_btn.modulate = GREEN if _ally_role == role else Color.WHITE
		r_btn.pressed.connect(func() -> void:
			_ally_role = role
			_refresh()
		)
		v.add_child(r_btn)

	var confirm := Button.new()
	confirm.text = "Confirm Shortwave Link"
	confirm.custom_minimum_size = Vector2(220, 40)
	confirm.pressed.connect(func() -> void:
		var chosen := _ally_name_input.text.strip_edges()
		if chosen.is_empty():
			chosen = "Maya" if _ally_gender == "Girl" else "Liam"
		session.roster.set_radio_ally(chosen, _ally_gender, _ally_role)
		if session.has_method("sync_human_ally"):
			session.sync_human_ally()
		session.rules.say("%s (%s) linked on shortwave — now active in the field!" % [chosen, _ally_role])
		closed.emit()
	)
	_body.add_child(confirm)

func _add_action_row(title: String, desc: String, cost: String, is_disabled: bool, on_press: Callable) -> void:
	var card := PanelContainer.new()
	_style_panel(card, CARD, BORDER, 1)
	_body.add_child(card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	card.add_child(row)

	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(col)
	var t := Label.new()
	t.text = title
	t.add_theme_font_size_override("font_size", 15)
	t.add_theme_color_override("font_color", INK)
	col.add_child(t)
	var d := Label.new()
	d.text = desc
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.add_theme_font_size_override("font_size", 12)
	d.add_theme_color_override("font_color", MUTED)
	col.add_child(d)

	var btn := Button.new()
	btn.text = cost
	btn.custom_minimum_size = Vector2(120, 38)
	btn.disabled = is_disabled
	btn.pressed.connect(on_press)
	row.add_child(btn)

func _style_panel(panel: PanelContainer, bg: Color, border: Color, bw := 1) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", sb)
