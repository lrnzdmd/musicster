extends Node

## The game's connection to Epic Online Services (EOS).
##
## It initialises EOS through the EOSG plugin (3ddelano/epic-online-services-godot),
## manages anonymous Device ID authentication (zero-login for players), and provides
## online room matchmaking / P2P relay connectivity via EosTransport.
##
## EOS is optional. Without credentials configured, in headless mode, in tests, or
## when started with `--no-eos`, `is_available` stays false and the game runs on
## local ENet.

const NO_EOS_ARG: String = "--no-eos"
## `-- --eos-new-id`: testing two copies on one machine. The Device ID lives in the OS user's
## secure storage (not in the EOS cache folder), so both copies would be the same EOS user; this
## copy deletes it and creates a new one. The new ID then becomes this machine's for later runs.
const NEW_ID_ARG: String = "--eos-new-id"
const CONFIG_PATH: String = "res://data/eos/config.json"
const USER_CONFIG_PATH: String = "user://eos_config.json"

signal login_succeeded
signal login_failed(reason: String)

var is_available: bool = false
var unavailable_reason: String = ""
var product_user_id: String = ""
var persona_name: String = ""

var _credentials: HCredentials = null
## Whether the EOS platform exists and must be released before the process ends.
var _platform_created: bool = false


func _ready() -> void:
	unavailable_reason = _skip_reason()
	if not unavailable_reason.is_empty():
		print("EosService: off (%s)" % unavailable_reason)
		return
	
	if ensure_user_config(USER_CONFIG_PATH, CONFIG_PATH):
		print("EosService: wrote the shipped credentials to %s" % ProjectSettings.globalize_path(USER_CONFIG_PATH))
	_credentials = load_credentials()
	if _credentials == null or not is_credentials_valid(_credentials):
		unavailable_reason = "credentials not configured in %s or %s" % [ProjectSettings.globalize_path(USER_CONFIG_PATH), CONFIG_PATH]
		print("EosService: off (%s)" % unavailable_reason)
		return
	
	call_deferred("_setup_eos")


func _skip_reason() -> String:
	if DisplayServer.get_name() == "headless":
		return "headless"
	if OS.get_cmdline_user_args().has(SettingsManager.ISOLATED_ARG):
		return "test run"
	if OS.get_cmdline_user_args().has(NO_EOS_ARG):
		return NO_EOS_ARG
	if not ClassDB.class_exists("EOSGMultiplayerPeer"):
		return "EOSG extension not loaded"
	return ""


func _setup_eos() -> void:
	var hplatform = get_node_or_null("/root/HPlatform")
	var hauth = get_node_or_null("/root/HAuth")
	if hplatform == null or hauth == null:
		unavailable_reason = "HPlatform or HAuth autoload missing"
		push_warning("EosService: %s" % unavailable_reason)
		return
	
	var success: bool = await hplatform.setup_eos_async(_credentials)
	_platform_created = success
	if not success:
		unavailable_reason = "EOS setup failed"
		push_warning("EosService: %s" % unavailable_reason)
		login_failed.emit(unavailable_reason)
		return
	
	var display_name: String = NetworkManager.local_player_name if NetworkManager else "Player"
	if display_name.is_empty():
		display_name = "Player"

	# A lambda captures locals by value: the error code goes through a container.
	var last_error: Dictionary = {"code": ""}
	var err_cb = func(res): last_error["code"] = EOS.result_str(res)
	if hauth.has_signal("login_connect_error"):
		hauth.login_connect_error.connect(err_cb)

	var logged_in: bool = await _login_machine_async(hauth, display_name)
	if hauth.has_signal("login_connect_error") and hauth.login_connect_error.is_connected(err_cb):
		hauth.login_connect_error.disconnect(err_cb)

	if not logged_in:
		unavailable_reason = "EOS anonymous login failed"
		if not String(last_error["code"]).is_empty():
			unavailable_reason += " (%s)" % last_error["code"]
		push_warning("EosService: %s" % unavailable_reason)
		print("EosService: off (%s)" % unavailable_reason)
		login_failed.emit(unavailable_reason)
		return
	
	is_available = true
	product_user_id = String(hauth.product_user_id)
	persona_name = String(hauth.display_name)
	print("EosService: on, logged in as %s (PUID: %s)" % [persona_name, product_user_id])
	login_succeeded.emit()


## Device ID login that keeps this machine's identity: the Device ID is created once and reused,
## so the Product User ID stays the same across runs. EOSG's own `login_anonymous_async` deletes
## the Device ID first, which gave a new PUID (and a new EOS user) on every launch. The first
## login of a new machine answers InvalidUser and `login_game_services_async` creates the user.
func _login_machine_async(hauth: Node, display_name: String) -> bool:
	if OS.get_cmdline_user_args().has(NEW_ID_ARG):
		EOS.Connect.ConnectInterface.delete_device_id(EOS.Connect.DeleteDeviceIdOptions.new())
		await IEOS.connect_interface_delete_device_id_callback
		print("EosService: %s, Device ID replaced" % NEW_ID_ARG)
	var opts := EOS.Connect.CreateDeviceIdOptions.new()
	opts.device_model = " ".join(PackedStringArray([OS.get_name(), OS.get_model_name()]))
	EOS.Connect.ConnectInterface.create_device_id(opts)
	var create_ret: Dictionary = await IEOS.connect_interface_create_device_id_callback
	var create_res: EOS.Result = create_ret.result_code
	if not device_id_ready(create_res):
		push_warning("EosService: could not create the Device ID (%s)" % EOS.result_str(create_res))
		return false

	var login_opts := EOS.Connect.LoginOptions.new()
	login_opts.credentials = EOS.Connect.Credentials.new()
	login_opts.credentials.type = EOS.ExternalCredentialType.DeviceidAccessToken
	login_opts.credentials.token = null
	login_opts.user_login_info = EOS.Connect.UserLoginInfo.new()
	login_opts.user_login_info.display_name = display_name
	hauth.display_name = display_name
	hauth.display_name_changed.emit()
	return await hauth.login_game_services_async(login_opts)


## Whether `create_device_id` left a Device ID to log in with: a new one, or the one this
## machine already had (DuplicateNotAllowed).
static func device_id_ready(result: EOS.Result) -> bool:
	return result == EOS.Result.Success or result == EOS.Result.DuplicateNotAllowed


func _exit_tree() -> void:
	shutdown()


## Closes the room and releases the EOS platform. Called when the game quits: an open lobby or
## P2P socket left to the SDK keeps its threads running, and the process stays in the Task
## Manager after the window closed.
func shutdown() -> void:
	if not _platform_created:
		return
	_platform_created = false
	is_available = false
	if NetworkManager:
		NetworkManager.disconnect_session()
	EOS.Platform.PlatformInterface.release()
	EOS.Platform.PlatformInterface.shutdown()
	print("EosService: platform released")


## The game writes its own credentials: on the first launch (or when the user file has no valid
## keys) the shipped `shipped_path` is copied to `path`, so the player never edits a file. A user
## file with valid keys is left alone. Returns whether the file was written.
static func ensure_user_config(path: String, shipped_path: String) -> bool:
	if is_credentials_valid(load_credentials_from_file(path)):
		return false
	if not is_credentials_valid(load_credentials_from_file(shipped_path)):
		push_warning("EosService: %s has no valid credentials to copy" % shipped_path)
		return false
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_warning("EosService: could not write %s (%s)" % [path, error_string(FileAccess.get_open_error())])
		return false
	file.store_string(FileAccess.get_file_as_string(shipped_path))
	return true


static func load_credentials() -> HCredentials:
	var creds: HCredentials = load_credentials_from_file(USER_CONFIG_PATH)
	if creds != null and is_credentials_valid(creds):
		return creds
	return load_credentials_from_file(CONFIG_PATH)


static func is_credentials_valid(creds: HCredentials) -> bool:
	if creds == null:
		return false
	if creds.product_id.is_empty() or creds.product_id.begins_with("YOUR_"):
		return false
	if creds.sandbox_id.is_empty() or creds.sandbox_id.begins_with("YOUR_"):
		return false
	if creds.deployment_id.is_empty() or creds.deployment_id.begins_with("YOUR_"):
		return false
	if creds.client_id.is_empty() or creds.client_id.begins_with("YOUR_"):
		return false
	if creds.client_secret.is_empty() or creds.client_secret.begins_with("YOUR_"):
		return false
	return true


static func load_credentials_from_dict(d: Dictionary) -> HCredentials:
	var creds := HCredentials.new()
	creds.product_name = String(d.get("product_name", "Musicster"))
	creds.product_version = String(d.get("product_version", "0.5.0"))
	creds.product_id = String(d.get("product_id", "")).strip_edges()
	creds.sandbox_id = String(d.get("sandbox_id", "")).strip_edges()
	creds.deployment_id = String(d.get("deployment_id", "")).strip_edges()
	creds.client_id = String(d.get("client_id", "")).strip_edges()
	creds.client_secret = String(d.get("client_secret", "")).strip_edges()
	creds.encryption_key = String(d.get("encryption_key", "")).strip_edges()
	return creds


static func load_credentials_from_file(path: String) -> HCredentials:
	if not FileAccess.file_exists(path):
		return null
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	var text := file.get_as_text()
	var json = JSON.parse_string(text)
	if not (json is Dictionary):
		return null
	return load_credentials_from_dict(json)
