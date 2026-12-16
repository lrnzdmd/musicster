extends Node

## Contract of `EosService`.
##
## 1. A test run never starts EOS: service is off and every call is safe.
## 2. Credentials parser loads dictionary and validates placeholders.
## 3. The EOSG GDExtension is present and EOSGMultiplayerPeer can be instantiated.
## 4. The Device ID login reuses the machine's ID instead of failing on DuplicateNotAllowed.
## 5. The game copies its shipped credentials to `user://` when that file is missing or keyless.

const GDEXTENSION: String = "res://addons/epic-online-services-godot/eosg.gdextension"

var failures: int = 0


func check(cond: bool, label: String) -> void:
	if cond:
		print("[ok]   ", label)
	else:
		failures += 1
		print("[FAIL] ", label)


func _ready() -> void:
	_check_off_in_tests()
	_check_credentials_parsing()
	_check_credentials_validation()
	_check_extension()
	_check_device_id()
	_check_user_config_template()
	print("EOS SERVICE RESULT: ", "OK" if failures == 0 else "FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


func _check_off_in_tests() -> void:
	print("\n[GROUP] a test run never starts EOS")
	check(not EosService.is_available, "EosService is off")
	check(not EosService.unavailable_reason.is_empty(), "and says why (%s)" % EosService.unavailable_reason)
	check(EosService.product_user_id.is_empty(), "no product user id")
	check(EosService.persona_name.is_empty(), "no persona name")


func _check_credentials_parsing() -> void:
	print("\n[GROUP] credentials parsing")
	var sample := {
		"product_name": "TestGame",
		"product_version": "1.2.3",
		"product_id": " prod123 ",
		"sandbox_id": " sand456 ",
		"deployment_id": " dep789 ",
		"client_id": " clientABC ",
		"client_secret": " secXYZ ",
		"encryption_key": " key000 "
	}
	var creds := EosService.load_credentials_from_dict(sample)
	check(creds != null, "credentials object created")
	check(creds.product_name == "TestGame", "product_name mapped")
	check(creds.product_version == "1.2.3", "product_version mapped")
	check(creds.product_id == "prod123", "product_id trimmed")
	check(creds.sandbox_id == "sand456", "sandbox_id trimmed")
	check(creds.deployment_id == "dep789", "deployment_id trimmed")
	check(creds.client_id == "clientABC", "client_id trimmed")
	check(creds.client_secret == "secXYZ", "client_secret trimmed")
	check(creds.encryption_key == "key000", "encryption_key trimmed")


func _check_credentials_validation() -> void:
	print("\n[GROUP] credentials validation")
	check(not EosService.is_credentials_valid(null), "null credentials rejected")
	
	var incomplete := HCredentials.new()
	incomplete.product_id = "abc"
	check(not EosService.is_credentials_valid(incomplete), "incomplete credentials rejected")
	
	var placeholder := HCredentials.new()
	placeholder.product_id = "YOUR_PRODUCT_ID"
	placeholder.sandbox_id = "YOUR_SANDBOX_ID"
	placeholder.deployment_id = "YOUR_DEPLOYMENT_ID"
	placeholder.client_id = "YOUR_CLIENT_ID"
	placeholder.client_secret = "YOUR_CLIENT_SECRET"
	check(not EosService.is_credentials_valid(placeholder), "placeholder credentials rejected")
	
	var valid := HCredentials.new()
	valid.product_id = "prod_12345"
	valid.sandbox_id = "sand_12345"
	valid.deployment_id = "dep_12345"
	valid.client_id = "xyza123"
	valid.client_secret = "secret123456"
	check(EosService.is_credentials_valid(valid), "valid complete credentials accepted")


func _check_extension() -> void:
	print("\n[GROUP] EOSG extension present and instantiable")
	check(FileAccess.file_exists(GDEXTENSION), "eosg.gdextension file exists")
	check(ClassDB.class_exists("EOSGMultiplayerPeer"), "EOSGMultiplayerPeer registered in ClassDB")
	var peer = ClassDB.instantiate("EOSGMultiplayerPeer")
	check(peer != null, "EOSGMultiplayerPeer instantiates successfully")
	check(peer.has_method("create_server"), "peer has create_server")
	check(peer.has_method("create_client"), "peer has create_client")


func _check_device_id() -> void:
	print("\n[GROUP] the machine keeps its Device ID")
	check(EosService.device_id_ready(EOS.Result.Success), "a new Device ID is used")
	check(EosService.device_id_ready(EOS.Result.DuplicateNotAllowed), "the machine's existing Device ID is reused")
	check(not EosService.device_id_ready(EOS.Result.InvalidParameters), "a real error stops the login")
	check(not OS.get_cmdline_user_args().has(EosService.NEW_ID_ARG), "a test run never replaces the Device ID")


func _write_json(path: String, d: Dictionary) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(d))
	file.close()


func _check_user_config_template() -> void:
	print("\n[GROUP] the game writes its own credentials file")
	var path: String = "user://test_eos_user_config.json"
	var shipped: String = "user://test_eos_shipped_config.json"
	var keys := {"product_id": "p1", "sandbox_id": "s1", "deployment_id": "d1",
		"client_id": "c1", "client_secret": "x1"}
	_write_json(shipped, keys)
	DirAccess.remove_absolute(path)
	check(EosService.ensure_user_config(path, shipped), "a missing file is written")
	check(EosService.is_credentials_valid(EosService.load_credentials_from_file(path)), "with the shipped keys")
	_write_json(path, {"product_id": ""})
	check(EosService.ensure_user_config(path, shipped), "a file with no keys is rewritten")
	check(EosService.load_credentials_from_file(path).product_id == "p1", "and gets the shipped keys")
	var own := keys.duplicate()
	own["product_id"] = "mine"
	_write_json(path, own)
	check(not EosService.ensure_user_config(path, shipped), "a file with valid keys is left alone")
	check(EosService.load_credentials_from_file(path).product_id == "mine", "and keeps its keys")
	DirAccess.remove_absolute(path)
	_write_json(shipped, {"product_id": ""})
	check(not EosService.ensure_user_config(path, shipped), "nothing is written without shipped keys")
	check(not FileAccess.file_exists(path), "so no empty file appears")
	DirAccess.remove_absolute(shipped)
