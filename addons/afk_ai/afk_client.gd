@tool
extends Node
## Everything that talks to AFK AI, following plugins/PROTOCOL.md: the browser sign-in, the Firebase session, the
## rigging API, the upload and the download. It uses no editor APIs so the tests can run it headless
## (`godot --headless --script`); the dock (dock.gd) owns one and shows what it does.
##
## Every call that waits on the network is a coroutine (`await client.rig_file(...)`): HTTPRequest does the work off
## the editor's main thread, so the editor never freezes while a model uploads or a rig runs.
## Calls that can fail return a Dictionary: {"ok": true, ...} or {"ok": false, "code", "message", "plans_url"?}.
## `message` is written for people and can be shown as it is.

## The signed-in email changed. "" means signed out (by the person, or because the server ended the session).
signal session_changed(email: String)
## The browser sign-in finished, for better or worse: the same Dictionary shape as the other calls.
signal sign_in_finished(result: Dictionary)
## Something to show while a rig runs ("Uploading...", "Rigging...").
signal progress(text: String)

const APP := "godot"
const VERSION := "0.1.0"
const CLIENT_HEADER := "X-AFK-Client: godot/0.1.0"
## Firebase's public web API key. It's in afk.ai's own pages too; it identifies the project, it isn't a secret.
const FIREBASE_KEY := "AIzaSyAGux3FD2AMEAEWCgWysOd9gEaxebfJZ_Y"
const MAX_UPLOAD_BYTES := 50 * 1024 * 1024
const MODEL_EXTENSIONS: Array[String] = ["glb", "gltf", "fbx"]
const BODY_TYPES: Array[String] = ["human", "fox", "horse", "bird", "dragon", "kaiju", "spider", "insect", "snake",
	"fish", "kangaroo", "frog", "turtle", "ghost", "object"]
const FACINGS: Array[String] = ["auto", "0", "90", "180", "270"]

const UNREACHABLE := "Couldn't reach AFK AI. Check your connection and try again."
const SIGNED_OUT := "You're signed out of AFK AI. Sign in again to rig."
const BAD_CODE := "That sign-in code didn't work. Sign in again to get a new one."

## Our own result code for a request we stopped. HTTPRequest's codes are all >= 0.
const _RESULT_CANCELLED := -1

## Where each part of AFK AI lives. Env vars override them for testing against plugins/dev/fake_server.py; a person
## using the plugin never sets them, so they get the real addresses.
var site_url := _address("AFK_SITE_URL", "https://afk.ai")
var api_url := _address("AFK_API_URL", "https://burtndylan--afk-cloud-rigger-api.modal.run")
var identity_url := _address("AFK_IDENTITY_URL", "https://identitytoolkit.googleapis.com")
var securetoken_url := _address("AFK_SECURETOKEN_URL", "https://securetoken.googleapis.com")

## The file that keeps the refresh token and email between editor sessions. The dock points it at the editor's
## per-user config folder, never at the project: res:// gets shared and committed.
var store_path := ""
## Opens the sign-in page. The tests swap this for a fake browser.
var open_url: Callable = func(url: String) -> void: OS.shell_open(url)
## How long the browser sign-in waits before giving up.
var sign_in_timeout_sec := 600.0
## The wait before the one retry after a 5xx or a dropped connection, and between polls of a rig.
var retry_delay_sec := 3.0
var poll_every_sec := 3.0

var email := ""
var _refresh_token := ""
## The Firebase ID token lives in memory only, and is never printed.
var _id_token := ""
var _id_expires_at := 0.0
var _refreshing := false
signal _refresh_done

# The browser sign-in's listener: one TCPServer on 127.0.0.1, polled from _process.
var _server: TCPServer
var _state := ""
var _listen_until := 0.0
var _conns: Array[Dictionary] = []
var _closing: Array[Dictionary] = []

# Requests and waits a rig is making, so "Cancel" can stop them at once.
var _rig_requests: Array[HTTPRequest] = []
var _rig_timers: Array[Timer] = []
var _rig_cancelled := false


func _ready() -> void:
	set_process(false)
	# No cleanup on leaving the tree: moving the dock to another slot takes it out and puts it back, and that mustn't
	# stop a sign-in or a rig. When the dock is freed, the listener and the requests go with it.


static func _address(env: String, fallback: String) -> String:
	var v := OS.get_environment(env).strip_edges()
	return (v if v != "" else fallback).trim_suffix("/")


# ------------------------------------------------------------------ the session

func is_signed_in() -> bool:
	return _refresh_token != ""


## Reads the stored session, if there is one. The ID token isn't stored, so the first call refreshes it.
func load_session() -> void:
	_refresh_token = ""
	email = ""
	if store_path == "" or not FileAccess.file_exists(store_path):
		return
	var data = _json(FileAccess.get_file_as_bytes(store_path))
	if data is Dictionary and str(data.get("refresh_token", "")) != "":
		_refresh_token = str(data["refresh_token"])
		email = str(data.get("email", ""))


func sign_out() -> void:
	_forget_session()


func _forget_session() -> void:
	var was := is_signed_in()
	_refresh_token = ""
	_id_token = ""
	_id_expires_at = 0.0
	email = ""
	if store_path != "" and FileAccess.file_exists(store_path):
		DirAccess.remove_absolute(store_path)
	if was:
		session_changed.emit("")


func _save_session() -> void:
	if store_path == "":
		return
	DirAccess.make_dir_recursive_absolute(store_path.get_base_dir())
	# Make the file empty and private (0600) first, then write the token into it, so it's never readable by others
	# even for a moment. Windows has no such modes and keeps per-user folders private already.
	var f := FileAccess.open(store_path, FileAccess.WRITE)
	if f == null:
		push_warning("AFK AI: couldn't save the sign-in (%s); you'll need to sign in again next time." % store_path)
		return
	f.close()
	if OS.get_name() != "Windows":
		FileAccess.set_unix_permissions(store_path, FileAccess.UNIX_READ_OWNER | FileAccess.UNIX_WRITE_OWNER)
	f = FileAccess.open(store_path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"refresh_token": _refresh_token, "email": email}))
		f.close()


# ------------------------------------------------------------------ browser sign-in

## Starts the browser sign-in: listens on 127.0.0.1 for the browser to come back, and opens afk.ai's sign-in page.
## `sign_in_finished` fires once it's over (signed in, timed out, or failed). stop_sign_in() cancels it.
func start_sign_in() -> Dictionary:
	stop_sign_in()
	_server = TCPServer.new()
	# Port 0: the OS picks a free one. 127.0.0.1 only, so nothing else on the network can reach it.
	if _server.listen(0, "127.0.0.1") != OK:
		_server = null
		return _fail("listen_failed", "Couldn't start the sign-in on this computer. Use \"I have a sign-in code\" instead.")
	_state = _random_token(32)
	_listen_until = _now() + sign_in_timeout_sec
	var url := "%s/desktop/signin?port=%d&state=%s&app=%s&version=%s&platform=%s" % [
		site_url, _server.get_local_port(), _state, APP, VERSION, _platform()]
	set_process(true)
	open_url.call(url)
	return {"ok": true, "url": url}


func is_waiting_for_browser() -> bool:
	return _server != null


func stop_sign_in() -> void:
	if _server:
		_server.stop()
		_server = null
	_state = ""
	for c in _conns:
		c.peer.disconnect_from_host()
	_conns.clear()


## The person pasted the code the sign-in page showed (it's the Google ID token).
func sign_in_with_code(code: String) -> Dictionary:
	stop_sign_in()
	code = code.strip_edges()
	if code == "":
		return _fail("bad_code", "Paste the sign-in code from the AFK AI page first.")
	return await _exchange_google_token(code)


func _process(_delta: float) -> void:
	_poll_closing()
	if _server == null:
		if _closing.is_empty():
			set_process(false)
		return
	if _now() > _listen_until:
		stop_sign_in()
		sign_in_finished.emit(_fail("timed_out", "Sign-in timed out. Click Sign in to try again."))
		return
	while _server and _server.is_connection_available():
		var peer := _server.take_connection()
		# Browsers open spare connections they may never use; keep a few, each with its own deadline, so an idle one
		# can't block the real request or pile up.
		if _conns.size() >= 8:
			peer.disconnect_from_host()
			continue
		_conns.append({"peer": peer, "buf": PackedByteArray(), "since": _now()})
	for c in _conns.duplicate():
		if _server == null:
			break
		_read_request(c)


## Reads what a browser connection has sent so far, and answers once the request's headers are complete.
func _read_request(c: Dictionary) -> void:
	var peer: StreamPeerTCP = c.peer
	peer.poll()
	if peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		_conns.erase(c)
		return
	var buf: PackedByteArray = c.buf
	var n := mini(peer.get_available_bytes(), 8192 - buf.size())
	if n > 0:
		var got := peer.get_partial_data(n)
		if got[0] == OK:
			buf.append_array(got[1])
			c.buf = buf
	var text := buf.get_string_from_ascii()
	var end := text.find("\r\n\r\n")
	if end < 0:
		end = text.find("\n\n")
	if end >= 0:
		_conns.erase(c)
		_answer(peer, text.substr(0, end))
	elif buf.size() >= 8192 or _now() - c.since > 15.0:
		_conns.erase(c)
		peer.disconnect_from_host()


## Answers one request. Only `GET /desktop/signed-in?state=<ours>&google=<token>` signs in; anything else gets an
## error page and the listener keeps waiting for the real one.
func _answer(peer: StreamPeerTCP, head: String) -> void:
	var parts := head.split("\n")[0].strip_edges().split(" ")
	if parts.size() != 3 or parts[0] != "GET" or not parts[2].begins_with("HTTP/1."):
		_reply(peer, 400, "Bad request", "This isn't a sign-in link.")
		return
	var target := parts[1]
	var q_at := target.find("?")
	var path := target if q_at < 0 else target.substr(0, q_at)
	if path != "/desktop/signed-in":
		_reply(peer, 404, "Not found", "Nothing here.")
		return
	var query := _parse_query(target.substr(q_at + 1) if q_at >= 0 else "")
	var google: String = query.get("google", "")
	if not _same_secret(query.get("state", ""), _state) or google == "":
		_reply(peer, 400, "Bad request", "This sign-in link doesn't match the one Godot opened. Start again from Godot.")
		return
	_reply(peer, 200, "OK", "You're signed in. You can close this tab and go back to Godot.")
	stop_sign_in()
	_finish_browser_sign_in(google)


func _finish_browser_sign_in(google: String) -> void:
	sign_in_finished.emit(await _exchange_google_token(google))


func _reply(peer: StreamPeerTCP, status: int, reason: String, text: String) -> void:
	var html := ("<!doctype html><html><head><meta charset=\"utf-8\"><title>AFK AI</title></head>"
		+ "<body style=\"font:16px system-ui,sans-serif;max-width:32em;margin:4em auto;padding:0 1em\">"
		+ "<h1 style=\"font-size:1.4em\">AFK AI</h1><p>%s</p></body></html>") % text
	var body := html.to_utf8_buffer()
	# no-store and no-referrer: the URL that reached us carries the sign-in token; nothing should keep or pass it on.
	var head := ("HTTP/1.1 %d %s\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: %d\r\n"
		+ "Cache-Control: no-store\r\nReferrer-Policy: no-referrer\r\nConnection: close\r\n\r\n") % [
		status, reason, body.size()]
	var out := head.to_utf8_buffer()
	out.append_array(body)
	peer.put_data(out)
	# Close a moment later, not right away: closing a socket with unread bytes resets it, and the browser could show
	# an error instead of the page.
	_closing.append({"peer": peer, "at": _now() + 0.5})


func _poll_closing() -> void:
	for c in _closing.duplicate():
		if _now() >= c.at:
			c.peer.disconnect_from_host()
			_closing.erase(c)


## Trades the Google ID token for a Firebase session (refresh token + ID token), and keeps the refresh token.
func _exchange_google_token(google: String) -> Dictionary:
	var body := JSON.stringify({
		"postBody": "id_token=%s&providerId=google.com" % google.uri_encode(),
		"requestUri": "http://localhost",
		"returnSecureToken": true,
	}).to_utf8_buffer()
	var url := "%s/v1/accounts:signInWithIdp?key=%s" % [identity_url, FIREBASE_KEY]
	var r := await _http_retrying(HTTPClient.METHOD_POST, url, PackedStringArray(["Content-Type: application/json"]), body)
	if r.status == 0 or r.status >= 500:
		return _fail("unreachable", UNREACHABLE)
	var data = _json(r.body)
	if r.status != 200 or not data is Dictionary or str(data.get("refreshToken", "")) == "":
		# Firebase's own error text can quote the start of the token, so it isn't shown.
		return _fail("bad_code", BAD_CODE)
	_refresh_token = str(data["refreshToken"])
	_id_token = str(data.get("idToken", ""))
	_id_expires_at = _now() + float(str(data.get("expiresIn", "3600")))
	email = str(data.get("email", ""))
	_save_session()
	session_changed.emit(email)
	return {"ok": true, "email": email}


## A Firebase ID token with at least 5 minutes left, refreshing it when needed. Several callers at once share one
## refresh. A refresh token Firebase turns down (revoked, expired, account disabled) means signed out.
func _ensure_id_token() -> Dictionary:
	while _refreshing:
		await _refresh_done
	if _refresh_token == "":
		return _fail("signed_out", SIGNED_OUT)
	if _id_token != "" and _id_expires_at - _now() > 300.0:
		return {"ok": true}
	_refreshing = true
	var r := await _http_retrying(HTTPClient.METHOD_POST, "%s/v1/token?key=%s" % [securetoken_url, FIREBASE_KEY],
		PackedStringArray(["Content-Type: application/x-www-form-urlencoded"]),
		("grant_type=refresh_token&refresh_token=" + _refresh_token.uri_encode()).to_utf8_buffer())
	var out := {"ok": true}
	var data = _json(r.body)
	if r.status == 200 and data is Dictionary and str(data.get("id_token", "")) != "":
		_id_token = str(data["id_token"])
		_id_expires_at = _now() + float(str(data.get("expires_in", "3600")))
		if str(data.get("refresh_token", "")) not in ["", _refresh_token]:
			_refresh_token = str(data["refresh_token"])
			_save_session()
	elif r.status == 400:
		_forget_session()
		out = _fail("signed_out", SIGNED_OUT)
	else:
		out = _fail("unreachable", UNREACHABLE)
	_refreshing = false
	_refresh_done.emit()
	return out


# ------------------------------------------------------------------ the rigging API

## Rigs left this month and the plan: {"ok", "email", "plan", "rigs": {...}, "gold"}.
func get_account() -> Dictionary:
	var r := await _api(HTTPClient.METHOD_GET, "/plugin/account")
	if r.ok:
		var data: Dictionary = r.data
		if str(data.get("email", "")) != "" and data.email != email:
			email = str(data.email)
			_save_session()
		data["ok"] = true
		return data
	return r


## Checks a model file before anything is sent: a type the rigger takes, at most 50 MB, a .gltf with nothing in
## separate files. The server checks all this again; this only saves the person a wasted upload.
func check_model(path: String) -> Dictionary:
	var ext := path.get_extension().to_lower()
	if ext not in MODEL_EXTENSIONS:
		return _fail("unsupported_format",
			"AFK AI rigs .glb, .gltf and .fbx files. Pick one of those in the FileSystem dock.")
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return _fail("unreadable", "Couldn't read %s." % path.get_file())
	var size := f.get_length()
	if size > MAX_UPLOAD_BYTES:
		return _fail("too_large", "%s is %.1f MB. AFK AI takes models up to 50 MB." % [path.get_file(), size / 1048576.0])
	if size == 0:
		return _fail("empty", "%s is empty." % path.get_file())
	if ext == "gltf":
		var gltf = _json(f.get_buffer(size))
		if not gltf is Dictionary:
			return _fail("unsupported_format", "%s isn't a readable .gltf file." % path.get_file())
		for key in ["buffers", "images"]:
			for item in gltf.get(key, []):
				if item is Dictionary and item.has("uri") and not str(item.uri).begins_with("data:"):
					return _fail("gltf_not_embedded", ("%s keeps its data in separate files, and only the .gltf would be "
						+ "sent. Export it as .glb (or .gltf with everything embedded) and rig that.") % path.get_file())
	return {"ok": true, "bytes": size}


## Uploads a model file as it is, waits for the rig, and downloads the rigged GLB.
## options: {"type": "human", "animations": "all" | "none", "facing": "auto"}.
## Returns {"ok", "glb": PackedByteArray, "job": Dictionary} or a failure. Emits `progress` along the way.
func rig_file(path: String, options: Dictionary = {}) -> Dictionary:
	_rig_cancelled = false
	var checked := check_model(path)
	if not checked.ok:
		return checked
	var data := FileAccess.get_file_as_bytes(path)
	var query := "filename=%s&type=%s&animations=%s&facing=%s" % [path.get_file().uri_encode(),
		str(options.get("type", "human")).uri_encode(), str(options.get("animations", "all")).uri_encode(),
		str(options.get("facing", "auto")).uri_encode()]
	# One key per rig attempt. The automatic retry below reuses it, so the server sees one rig, never two.
	var headers := PackedStringArray(["Content-Type: application/octet-stream", "Idempotency-Key: " + _random_token(32)])
	progress.emit("Uploading %s (%.1f MB)..." % [path.get_file(), data.size() / 1048576.0])
	var r := await _api(HTTPClient.METHOD_POST, "/plugin/rigs?" + query, data, headers, true)
	if not r.ok:
		return r
	var job: Dictionary = r.data
	if str(job.get("id", "")) == "":
		return _fail("bad_answer", "AFK AI sent an answer this add-on doesn't understand. Update the add-on and try again.")
	var started := _now()
	while str(job.get("status", "")) not in ["succeeded", "failed"]:
		progress.emit(_job_text(job))
		await sleep(_retry_after(r.headers, poll_every_sec), true)
		if _rig_cancelled:
			return _cancelled()
		# A rig takes about a minute; something stuck for half an hour isn't coming back.
		if _now() - started > 1800.0:
			return _fail("too_slow", "This rig is taking far longer than it should. Try again later.")
		r = await _api(HTTPClient.METHOD_GET, "/plugin/rigs/" + str(job.get("id", "")).uri_encode(), PackedByteArray(),
			PackedStringArray(), true)
		if not r.ok:
			return r
		job = r.data
	if job.status == "failed":
		var err = job.get("error")
		var msg := str(err.get("message", "")) if err is Dictionary else ""
		return _fail(str(err.get("code", "rig_failed")) if err is Dictionary else "rig_failed",
			msg if msg != "" else "The rig didn't work. Try again, or try another body type.")
	progress.emit("Downloading the rigged model...")
	# Always from our API with the job's id (not a URL from the response), so the sign-in token only ever goes to us.
	r = await _api(HTTPClient.METHOD_GET, "/plugin/rigs/%s/model.glb" % str(job.id).uri_encode(), PackedByteArray(),
		PackedStringArray(["Accept: model/gltf-binary"]), true)
	if not r.ok:
		return r
	var glb: PackedByteArray = r.body
	if glb.size() < 20 or glb.slice(0, 4).get_string_from_ascii() != "glTF":
		return _fail("bad_download", "The rigged model didn't download properly. Try again.")
	return {"ok": true, "glb": glb, "job": job}


## Stops waiting on the rig in progress. The rig itself carries on on the server and still counts.
func cancel_rig() -> void:
	_rig_cancelled = true
	for req in _rig_requests.duplicate():
		if is_instance_valid(req):
			req.cancel_request()
			req.request_completed.emit(_RESULT_CANCELLED, 0, PackedStringArray(), PackedByteArray())
	for t in _rig_timers.duplicate():
		if is_instance_valid(t):
			t.stop()
			t.timeout.emit()


func plans_url() -> String:
	return site_url + "/lifetime"


static func _job_text(job: Dictionary) -> String:
	var status := str(job.get("status", "queued"))
	var words: String = {"queued": "Waiting for a free rigger", "rigging": "Rigging",
		"exporting": "Adding the animations"}.get(status, status.capitalize())
	var stage = job.get("stage")
	return "%s...%s" % [words, " (%s)" % stage if stage is String and stage != "" else ""]


# ------------------------------------------------------------------ saving the result

## Saves the rigged GLB next to the model it came from as <name>_rigged.glb (<name>_rigged_2.glb and so on if that's
## taken, so an earlier result is never overwritten), with import settings that make the looping animations loop.
## Returns the saved path, or "" if it couldn't be written.
func save_result(glb: PackedByteArray, source_path: String) -> String:
	var base := source_path.get_base_dir().path_join(source_path.get_file().get_basename() + "_rigged")
	var path := base + ".glb"
	var n := 2
	while FileAccess.file_exists(path) or FileAccess.file_exists(path + ".import"):
		path = "%s_%d.glb" % [base, n]
		n += 1
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return ""
	f.store_buffer(glb)
	f.close()
	write_loop_import_settings(path, glb_animation_names(glb))
	return path


## Writes <file>.import before Godot first imports the file, so its import starts with the looping animations
## (Idle, Walk, Run...) set to loop. Godot fills in every other setting with its defaults and keeps ours.
static func write_loop_import_settings(glb_path: String, animation_names: PackedStringArray) -> void:
	var anims := {}
	for name in animation_names:
		if looks_like_a_loop(name):
			# Godot's glTF importer cleans animation names the same way before it looks them up.
			anims[name.validate_node_name().replace(",", "").replace("[", "")] = {"settings/loop_mode": Animation.LOOP_LINEAR}
	if anims.is_empty():
		return
	var cfg := ConfigFile.new()
	cfg.set_value("remap", "importer", "scene")
	cfg.set_value("remap", "type", "PackedScene")
	cfg.set_value("params", "_subresources", {"animations": anims})
	cfg.save(glb_path + ".import")


## The animation names in a GLB, read straight from its JSON chunk.
static func glb_animation_names(glb: PackedByteArray) -> PackedStringArray:
	var names := PackedStringArray()
	if glb.size() < 20 or glb.slice(0, 4).get_string_from_ascii() != "glTF" \
			or glb.slice(16, 20).get_string_from_ascii() != "JSON":
		return names
	var json_len := glb.decode_u32(12)
	var gltf = _json(glb.slice(20, 20 + json_len))
	if gltf is Dictionary:
		for a in gltf.get("animations", []):
			if a is Dictionary and str(a.get("name", "")) != "":
				names.append(str(a.name))
	return names


## Whether an animation's name says it's a cycle: Idle, Walk, Run, Gallop, Swim, Fly... ("Idle_A", "walkCycle",
## "RUNNING" all count). Jumps, attacks and deaths play once.
static func looks_like_a_loop(anim_name: String) -> bool:
	const LOOP_WORDS := ["idl", "walk", "run", "jog", "sprint", "trot", "canter", "gallop", "fly", "flying", "flap",
		"hover", "glide", "swim", "crawl", "slither", "breath", "loop", "cycle", "strafe", "sneak", "march", "danc"]
	var words := RegEx.create_from_string("[A-Z]+(?![a-z])|[A-Z]?[a-z]+")
	for m in words.search_all(anim_name):
		var w := m.get_string().to_lower()
		for stem in LOOP_WORDS:
			if w.begins_with(stem):
				return true
	return false


# ------------------------------------------------------------------ HTTP

## One call to the rigging API, with the protocol's rules: a fresh ID token first; on 401, refresh and retry once
## (still 401: signed out); on a 5xx or no connection, one retry after 3 seconds with the same headers (and so the
## same Idempotency-Key).
func _api(method: int, path: String, body := PackedByteArray(), headers := PackedStringArray(),
		for_rig := false) -> Dictionary:
	var refreshed := false
	var retried := false
	while true:
		var tok := await _ensure_id_token()
		if not tok.ok:
			return tok
		if for_rig and _rig_cancelled:
			return _cancelled()
		var all := PackedStringArray([CLIENT_HEADER, "Accept: application/json", "Authorization: Bearer " + _id_token])
		all.append_array(headers)
		var r := await _http(method, api_url + path, all, body, for_rig)
		if r.result == _RESULT_CANCELLED:
			return _cancelled()
		if r.status == 401:
			if not refreshed:
				refreshed = true
				_id_token = ""
				continue
			_forget_session()
			return _fail("signed_out", SIGNED_OUT)
		if r.status == 0 or r.status >= 500:
			if not retried:
				retried = true
				await sleep(retry_delay_sec, for_rig)
				if for_rig and _rig_cancelled:
					return _cancelled()
				continue
			return _fail("unreachable", UNREACHABLE)
		if r.status >= 300:
			return _api_error(r)
		var data = _json(r.body)
		return {"ok": true, "status": r.status, "data": data if data is Dictionary else {}, "body": r.body,
			"headers": r.headers}
	return _fail("unreachable", UNREACHABLE)


## Firebase calls get the same single retry on a 5xx or no connection.
func _http_retrying(method: int, url: String, headers: PackedStringArray, body: PackedByteArray) -> Dictionary:
	var r := await _http(method, url, headers, body)
	if r.status == 0 or r.status >= 500:
		await sleep(retry_delay_sec)
		r = await _http(method, url, headers, body)
	return r


func _http(method: int, url: String, headers: PackedStringArray, body := PackedByteArray(),
		for_rig := false) -> Dictionary:
	var res: Array = [HTTPRequest.RESULT_CANT_CONNECT, 0, PackedStringArray(), PackedByteArray()]
	if not is_inside_tree():  # the dock is closing; nothing more to send
		return {"result": res[0], "status": 0, "headers": res[2], "body": res[3]}
	var req := HTTPRequest.new()
	# Its own thread: a 50 MB upload or a big download never stalls the editor.
	req.use_threads = true
	# Never follow a redirect: it would carry the sign-in token to wherever it points.
	req.max_redirects = 0
	# Long enough for a 50 MB upload on a slow connection; small calls finish in a second either way.
	req.timeout = 600.0 if body.size() > 0 or for_rig else 60.0
	add_child(req)
	if for_rig:
		_rig_requests.append(req)
	if req.request_raw(url, headers, method, body) == OK:
		res = await req.request_completed
	_rig_requests.erase(req)
	req.queue_free()
	# A status only counts when the whole response arrived; anything else is "no connection".
	var ok: bool = res[0] == HTTPRequest.RESULT_SUCCESS
	return {"result": res[0], "status": res[1] if ok else 0, "headers": res[2], "body": res[3]}


func _api_error(r: Dictionary) -> Dictionary:
	var data = _json(r.body)
	var err = data.get("error") if data is Dictionary else null
	var code := str(err.get("code", "")) if err is Dictionary else ""
	var message := str(err.get("message", "")) if err is Dictionary else ""
	if message == "":
		message = "AFK AI said no (HTTP %d). Try again in a moment." % r.status
	var out := _fail(code if code != "" else "http_%d" % r.status, message)
	out["status"] = r.status
	if code in ["no_rigs_left", "rate_limited"] or r.status == 402:
		out["plans_url"] = plans_url()
	return out


static func _retry_after(headers: PackedStringArray, fallback: float) -> float:
	for h in headers:
		if h.to_lower().begins_with("retry-after:"):
			var v := h.substr(12).strip_edges()
			if v.is_valid_float():
				return clampf(v.to_float(), 1.0, 30.0)
	return fallback


## Waits without blocking the editor.
func sleep(seconds: float, for_rig := false) -> void:
	# A Timer child, not SceneTree.create_timer: if the dock is freed mid-wait, the wait goes with it.
	var t := Timer.new()
	t.one_shot = true
	t.wait_time = maxf(seconds, 0.05)
	add_child(t)
	if for_rig:
		_rig_timers.append(t)
	t.start()
	await t.timeout
	_rig_timers.erase(t)
	t.queue_free()


# ------------------------------------------------------------------ small helpers

static func _fail(code: String, message: String) -> Dictionary:
	return {"ok": false, "code": code, "message": message}


func _cancelled() -> Dictionary:
	return _fail("cancelled", "Stopped waiting. The rig carries on at AFK AI and still counts toward this month.")


## The parsed JSON in a response body, or null. Bodies that can't be JSON (a downloaded GLB) aren't even tried, and a
## bad one fails quietly instead of printing parser errors.
static func _json(body: PackedByteArray):
	var start := 0
	while start < body.size() and body[start] in [0x20, 0x09, 0x0A, 0x0D]:
		start += 1
	if start >= body.size() or body[start] not in [0x7B, 0x5B]:  # { or [
		return null
	var parser := JSON.new()
	return parser.data if parser.parse(body.get_string_from_utf8()) == OK else null


static func _now() -> float:
	return Time.get_unix_time_from_system()


static func _platform() -> String:
	match OS.get_name():
		"macOS":
			return "mac"
		"Windows":
			return "windows"
	return "linux"


## `length` random characters from [A-Za-z0-9_-], from the OS's cryptographic random source.
static func _random_token(length: int) -> String:
	var bytes := Crypto.new().generate_random_bytes(int(ceil(length * 3 / 4.0)) + 3)
	return Marshalls.raw_to_base64(bytes).replace("+", "-").replace("/", "_").replace("=", "").substr(0, length)


## Compares a secret without leaking, through timing, how much of it matched.
static func _same_secret(got: String, want: String) -> bool:
	if want == "" or got.length() != want.length():
		return false
	return Crypto.new().constant_time_compare(want.to_utf8_buffer(), got.to_utf8_buffer())


static func _parse_query(q: String) -> Dictionary:
	var out := {}
	for pair in q.split("&", false):
		var eq := pair.find("=")
		var k := pair if eq < 0 else pair.substr(0, eq)
		var v := "" if eq < 0 else pair.substr(eq + 1)
		out[k.uri_decode()] = v.uri_decode()
	return out
