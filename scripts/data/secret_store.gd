## Encrypted local API key storage and environment variable fallback resolver.
class_name SecretStore
extends RefCounted

## Encrypted ConfigFile path for locally saved provider API keys.
const SECRETS_PATH: String = "user://secrets.cfg"

## Section name inside `user://secrets.cfg`.
const SECTION_KEYS: String = "api_keys"

## Legacy plaintext key names previously written under `[ai]` in `user://settings.cfg`.
const LEGACY_SETTING_KEYS: Array[String] = [
	"gemini_api_key",
	"claude_api_key",
	"openai_api_key",
	"custom_api_key"
]

## Environment variable fallback mapping per provider ID.
const ENV_KEY_MAP: Dictionary = {
	"gemini": "GEMINI_API_KEY",
	"claude": "ANTHROPIC_API_KEY",
	"openai": "OPENAI_API_KEY",
	"custom": "KGB_CUSTOM_API_KEY"
}

## Static app salt mixed with machine identity for local ConfigFile encryption.
const APP_SALT: String = "kgb-narrative-studio-local-secrets-v1"


## Returns a deterministic machine-scoped passphrase for `ConfigFile.save_encrypted_pass`.
static func get_passphrase() -> String:
	var machine_id: String = OS.get_unique_id().strip_edges()
	if machine_id.is_empty():
		machine_id = "%s:%s:%s" % [
			OS.get_environment("USER"),
			OS.get_environment("USERNAME"),
			ProjectSettings.globalize_path("user://")
		]
	return ("%s|%s" % [APP_SALT, machine_id]).sha256_text()


## Loads locally stored API keys from encrypted `secrets_path`.
static func load_secrets(secrets_path: String = SECRETS_PATH) -> Dictionary:
	var result: Dictionary = {
		"gemini": "",
		"claude": "",
		"openai": "",
		"custom": ""
	}
	if not FileAccess.file_exists(secrets_path):
		return result
	var cfg: ConfigFile = ConfigFile.new()
	var err: Error = cfg.load_encrypted_pass(secrets_path, get_passphrase())
	if err != OK:
		return result
	for prov: String in ["gemini", "claude", "openai", "custom"]:
		result[prov] = str(cfg.get_value(SECTION_KEYS, prov, "")).strip_edges()
	return result


## Saves provider API keys into encrypted `secrets_path`.
static func save_secrets(keys: Dictionary, secrets_path: String = SECRETS_PATH) -> Error:
	var cfg: ConfigFile = ConfigFile.new()
	for prov: String in ["gemini", "claude", "openai", "custom"]:
		cfg.set_value(SECTION_KEYS, prov, str(keys.get(prov, "")).strip_edges())
	return cfg.save_encrypted_pass(secrets_path, get_passphrase())


## Returns the trimmed environment variable API key for `provider_id`, or `""`.
static func get_env_key(provider_id: String) -> String:
	var env_name: String = str(ENV_KEY_MAP.get(provider_id, ""))
	if env_name.is_empty():
		return ""
	return OS.get_environment(env_name).strip_edges()


## Returns `local_key` if non-empty, otherwise falls back to the provider environment variable.
static func resolve_key(local_key: String, provider_id: String) -> String:
	var clean_local: String = local_key.strip_edges()
	if not clean_local.is_empty():
		return clean_local
	return get_env_key(provider_id)


## Removes legacy plaintext API keys from an `[ai]` ConfigFile section.
static func erase_legacy_plaintext_keys(cfg: ConfigFile) -> void:
	for k: String in LEGACY_SETTING_KEYS:
		if cfg.has_section_key("ai", k):
			cfg.erase_section_key("ai", k)


## Loads encrypted secrets and migrates any legacy plaintext keys from `cfg`.
## Returns `{"keys": Dictionary, "migrated": bool}`.
static func load_and_migrate_legacy(
	cfg: ConfigFile,
	secrets_path: String = SECRETS_PATH
) -> Dictionary:
	var keys: Dictionary = load_secrets(secrets_path)
	var migrated: bool = false
	var map_pairs: Array[Array] = [
		["gemini", "gemini_api_key"],
		["claude", "claude_api_key"],
		["openai", "openai_api_key"],
		["custom", "custom_api_key"]
	]
	for pair: Array in map_pairs:
		var prov: String = str(pair[0])
		var cfg_key: String = str(pair[1])
		if cfg.has_section_key("ai", cfg_key):
			var legacy_val: String = str(cfg.get_value("ai", cfg_key, "")).strip_edges()
			if str(keys.get(prov, "")).is_empty() and not legacy_val.is_empty():
				keys[prov] = legacy_val
			migrated = true
	return {"keys": keys, "migrated": migrated}


## Copies loaded provider keys onto a DataStore-compatible object.
static func apply_loaded_keys(target: Object, keys: Dictionary) -> void:
	target.set(&"gemini_api_key", str(keys.get("gemini", "")))
	target.set(&"claude_api_key", str(keys.get("claude", "")))
	target.set(&"openai_api_key", str(keys.get("openai", "")))
	target.set(&"custom_api_key", str(keys.get("custom", "")))


## Migrates retired or fictional Gemini model IDs to `"gemini-2.5-flash"`.
static func migrate_legacy_gemini_model(model_id: String) -> String:
	var clean: String = model_id.strip_edges()
	var lower: String = clean.to_lower()
	if (
		clean.is_empty()
		or lower.begins_with("gemini-4-")
		or lower == "gemini-helium"
		or lower == "gemini-3.8-flash"
	):
		return "gemini-2.5-flash"
	return clean
