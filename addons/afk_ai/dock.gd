@tool
extends ScrollContainer
## The "AFK AI" dock: sign in, pick the options, rig the model selected in the FileSystem dock, and bring the rigged
## model back into the project next to it. The talking to AFK AI is all in afk_client.gd; this file is the panel and
## the editor's side of things (selection, import).

const Client := preload("afk_client.gd")

## The client, public so the editor self-test can point it at the stand-in server.
var client: Client
var selected_path := ""
var busy := false
var last_saved := ""

var _scale := 1.0
var _signed_out_box: VBoxContainer
var _signed_in_box: VBoxContainer
var _email_label: Label
var _rigs_label: Label
var _sign_in_button: Button
var _waiting_box: HBoxContainer
var _code_edit: LineEdit
var _model_label: Label
var _type_option: OptionButton
var _anims_option: OptionButton
var _facing_option: OptionButton
var _rig_button: Button
var _progress_box: HBoxContainer
var _progress_label: Label
var _cancel_rig_button: Button
var _result_label: Label
var _show_button: Button
var _plans_link: LinkButton
var _import_timer: Timer


func _ready() -> void:
	_scale = EditorInterface.get_editor_scale()
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	custom_minimum_size = Vector2(220, 0) * _scale
	client = Client.new()
	client.name = "Client"
	# The editor's own per-user settings folder, so the sign-in follows the person, never the project.
	client.store_path = EditorInterface.get_editor_paths().get_config_dir().path_join("afk_ai.json")
	add_child(client)
	client.session_changed.connect(_on_session_changed)
	client.sign_in_finished.connect(_on_sign_in_finished)
	client.progress.connect(func(text: String) -> void: _progress_label.text = text)
	_build()
	client.load_session()
	_update()
	if client.is_signed_in():
		_refresh_account()
	# The FileSystem dock has no "selection changed" signal, so look at what's selected a few times a second.
	var t := Timer.new()
	t.wait_time = 0.4
	t.timeout.connect(_check_selection)
	add_child(t)
	t.start()
	_check_selection()
	_import_timer = Timer.new()
	_import_timer.one_shot = true
	add_child(_import_timer)


# ------------------------------------------------------------------ building the panel

func _build() -> void:
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", int(6 * _scale))
	add_child(box)

	var header := HBoxContainer.new()
	var icon := TextureRect.new()
	icon.texture = _icon(20)
	icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	header.add_child(icon)
	var title := Label.new()
	title.text = "AFK AI"
	title.add_theme_font_override("font", get_theme_font("bold", "EditorFonts"))
	header.add_child(title)
	box.add_child(header)

	# Signed out: the browser sign-in, and the code for when the browser can't come back here.
	_signed_out_box = VBoxContainer.new()
	box.add_child(_signed_out_box)
	_sign_in_button = _button("Sign in", _on_sign_in_pressed)
	_sign_in_button.tooltip_text = "Opens afk.ai in your browser to sign in with Google."
	_signed_out_box.add_child(_sign_in_button)
	_waiting_box = HBoxContainer.new()
	_waiting_box.add_child(_label("Finish signing in in your browser."))
	_waiting_box.add_child(_button("Cancel", _on_cancel_sign_in_pressed))
	_signed_out_box.add_child(_waiting_box)
	_signed_out_box.add_child(_label("I have a sign-in code:"))
	var code_row := HBoxContainer.new()
	_code_edit = LineEdit.new()
	_code_edit.placeholder_text = "Paste the code from afk.ai"
	_code_edit.secret = true
	_code_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_code_edit.text_submitted.connect(func(_t: String) -> void: _on_code_pressed())
	code_row.add_child(_code_edit)
	code_row.add_child(_button("Use", _on_code_pressed))
	_signed_out_box.add_child(code_row)

	# Signed in: who, and how many rigs are left.
	_signed_in_box = VBoxContainer.new()
	box.add_child(_signed_in_box)
	var who := HBoxContainer.new()
	_email_label = _label("")
	_email_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	who.add_child(_email_label)
	who.add_child(_button("Sign out", _on_sign_out_pressed))
	_signed_in_box.add_child(who)
	_rigs_label = _label("")
	_signed_in_box.add_child(_rigs_label)

	box.add_child(HSeparator.new())
	_model_label = _label("")
	box.add_child(_model_label)

	var grid := GridContainer.new()
	grid.columns = 2
	box.add_child(grid)
	_type_option = OptionButton.new()
	for t in Client.BODY_TYPES:
		_type_option.add_item(t.capitalize())
	_type_option.tooltip_text = "What kind of body the model has. Pick Object for things that aren't creatures."
	_add_row(grid, "Body type", _type_option)
	_anims_option = OptionButton.new()
	_anims_option.add_item("All animations")
	_anims_option.add_item("Rig only")
	_add_row(grid, "Animations", _anims_option)
	_facing_option = OptionButton.new()
	for f in Client.FACINGS:
		_facing_option.add_item("Auto" if f == "auto" else f + "°")
	_facing_option.tooltip_text = ("Which way the model faces. Auto works it out; turn it if the rig comes back "
		+ "facing the wrong way.")
	_add_row(grid, "Facing", _facing_option)

	_rig_button = _button("Rig", _on_rig_pressed)
	_rig_button.tooltip_text = "Sends the selected model file to AFK AI and saves the rigged model next to it."
	box.add_child(_rig_button)

	_progress_box = HBoxContainer.new()
	_progress_label = _label("")
	_progress_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_progress_box.add_child(_progress_label)
	_cancel_rig_button = _button("Cancel", _on_cancel_rig_pressed)
	_cancel_rig_button.tooltip_text = "Stops waiting. The rig carries on at AFK AI and still counts."
	_progress_box.add_child(_cancel_rig_button)
	box.add_child(_progress_box)

	_result_label = _label("")
	box.add_child(_result_label)
	_show_button = _button("Show in FileSystem", func() -> void: EditorInterface.select_file(last_saved))
	box.add_child(_show_button)
	_plans_link = LinkButton.new()
	_plans_link.text = "See plans"
	_plans_link.pressed.connect(func() -> void: OS.shell_open(client.plans_url()))
	box.add_child(_plans_link)


func _label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


func _button(text: String, on_pressed: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(on_pressed)
	return b


func _add_row(grid: GridContainer, text: String, control: Control) -> void:
	grid.add_child(_label(text))
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(control)


## The add-on's icon drawn from its SVG at the editor's scale, so it stays sharp on any screen.
func _icon(size: float) -> Texture2D:
	var svg := FileAccess.get_file_as_bytes(get_script().resource_path.get_base_dir().path_join("icon.svg"))
	var img := Image.new()
	if svg.is_empty() or img.load_svg_from_buffer(svg, size * _scale / 128.0) != OK:
		return null
	return ImageTexture.create_from_image(img)


## Shows the parts that fit the moment: signed in or not, waiting or not, busy or not.
func _update() -> void:
	var signed_in := client.is_signed_in()
	_signed_out_box.visible = not signed_in
	_signed_in_box.visible = signed_in
	_sign_in_button.visible = not client.is_waiting_for_browser()
	_waiting_box.visible = client.is_waiting_for_browser()
	_email_label.text = "Signed in as %s" % client.email if client.email != "" else "Signed in"
	if selected_path != "":
		_model_label.text = "Model: %s" % selected_path.get_file()
	else:
		_model_label.text = "Select a .glb, .gltf or .fbx model in the FileSystem dock."
	_rig_button.disabled = busy or not signed_in or selected_path == ""
	_progress_box.visible = busy
	_show_button.visible = not busy and last_saved != "" and _result_label.text != ""


func _check_selection() -> void:
	var found := ""
	for p in EditorInterface.get_selected_paths():
		if p.get_extension().to_lower() in Client.MODEL_EXTENSIONS:
			found = p
			break
	if found != selected_path:
		selected_path = found
		_update()


# ------------------------------------------------------------------ sign-in

func _on_sign_in_pressed() -> void:
	_show_result("")
	var r := client.start_sign_in()
	if not r.ok:
		_show_result(r)
	_update()


func _on_cancel_sign_in_pressed() -> void:
	client.stop_sign_in()
	_update()


func _on_code_pressed() -> void:
	_show_result("")
	var r := await client.sign_in_with_code(_code_edit.text)
	_code_edit.text = ""
	_on_sign_in_finished(r)


func _on_sign_in_finished(r: Dictionary) -> void:
	if r.ok:
		_show_result("")
		_refresh_account()
	else:
		_show_result(r)
	_update()


func _on_sign_out_pressed() -> void:
	client.sign_out()
	_rigs_label.text = ""
	_update()


func _on_session_changed(_email: String) -> void:
	if not client.is_signed_in():
		_rigs_label.text = ""
	_update()


func _refresh_account() -> void:
	var a := await client.get_account()
	if not a.ok:
		if a.code == "signed_out":
			_show_result(a)
		_update()
		return
	var rigs = a.get("rigs")
	if rigs is Dictionary and rigs.get("remaining") is float:
		var text := "%d of %d rigs left this month" % [int(rigs.remaining), int(rigs.get("per_month", rigs.remaining))]
		var resets := str(rigs.get("resets_at", ""))
		if resets.length() >= 10:
			text += " (more on %s)" % resets.substr(0, 10)
		_rigs_label.text = text + "."
	else:
		_rigs_label.text = ""
	_update()


# ------------------------------------------------------------------ rigging

func _on_rig_pressed() -> void:
	if busy or selected_path == "":
		return
	var source := selected_path
	busy = true
	last_saved = ""
	_show_result("")
	_progress_label.text = "Starting..."
	_update()
	var r := await client.rig_file(source, {
		"type": Client.BODY_TYPES[_type_option.selected],
		"animations": "all" if _anims_option.selected == 0 else "none",
		"facing": Client.FACINGS[_facing_option.selected],
	})
	if r.ok:
		var saved := client.save_result(r.glb, source)
		if saved == "":
			_show_result({"ok": false, "message": "Couldn't save the rigged model next to %s." % source.get_file()})
		else:
			_progress_label.text = "Importing %s..." % saved.get_file()
			await _import_and_select(saved)
			last_saved = saved
			var n := Client.glb_animation_names(r.glb).size()
			_show_result("Rigged. Saved %s%s." % [saved.get_file(), " with %d animations" % n if n > 0 else ""])
	elif r.code == "cancelled":
		_show_result(r.message)  # not an error: the person asked for it
	else:
		_show_result(r)
	busy = false
	_update()
	if client.is_signed_in():
		_refresh_account()


func _on_cancel_rig_pressed() -> void:
	client.cancel_rig()


## Has the editor import the new file (its loop settings are already beside it), then selects it.
func _import_and_select(path: String) -> void:
	var efs := EditorInterface.get_resource_filesystem()
	# Let a scan that's already running finish first, so the two don't trip over each other.
	var give_up := Time.get_ticks_msec() + 60000
	while efs.is_scanning() and Time.get_ticks_msec() < give_up:
		await client.sleep(0.2)
	# Start the import from a timer that stays alive. Godot 4.2's import progress dialog runs frames of its own while
	# it works, which goes wrong if the import starts inside the message queue (where the download's answer arrives,
	# handed over from HTTPRequest's thread), inside process_frame (resumed twice), or inside a timer that's freed
	# meanwhile (the client's waits free theirs).
	_import_timer.start(0.05)
	await _import_timer.timeout
	# Tell the editor about this one file and import it now. A full scan() would also find it, but Godot 4.2 can
	# skip a scan asked for while it's busy, and this way the file is ready the moment it's selected.
	efs.update_file(path)
	efs.reimport_files(PackedStringArray([path]))
	await client.sleep(0.1)
	EditorInterface.select_file(path)


func _show_result(r) -> void:
	_plans_link.visible = false
	if r is Dictionary:
		_result_label.text = str(r.get("message", ""))
		_result_label.add_theme_color_override("font_color", get_theme_color("error_color", "Editor"))
		_plans_link.visible = r.has("plans_url")
	else:
		_result_label.text = str(r)
		_result_label.remove_theme_color_override("font_color")
	_result_label.visible = _result_label.text != ""
	_update()
