## Environment-variable API key resolution and disk-persistence filtering helpers.
class_name ApiKeyStore
extends RefCounted

## Mapping from DataStore API key property names to environment variable names.
const ENV_MAP: Dictionary = {
	"gemini_api_key": "GEMINI_API_KEY",
	"claude_api_key": "ANTHROPIC_API_KEY",
	"openai_api_key": "OPENAI_API_KEY",
	"custom_api_key": "CUSTOM_AI_API_KEY"
}

## Mapping from cloud provider IDs to DataStore API key property names.
const PROVIDER_KEY_PROPS: Dictionary = {
	"gemini": "gemini_api_key",
	"claude": "claude_api_key",
	"openai": "openai_api_key",
	"custom": "custom_api_key"
}

## Non-secret AI settings tuples `[property_name, default_value]`.
const AI_SETTING_DEFAULTS: Array[Array] = [
	["provider", "ollama"],
	["ollama_model", "gemma4:e4b"],
	["gemini_model", "gemini-4-neon"],
	["claude_model", "claude-sonnet-4-6"],
	["openai_model", "gpt-4.1"],
	["custom_base_url", "https://openrouter.ai/api/v1"],
	["custom_model", ""],
	["custom_preset_name", "OpenRouter"]
]


## Returns the DataStore API key property name for `provider_id`, or `""`.
static func prop_for_provider(provider_id: String) -> String:
	return str(PROVIDER_KEY_PROPS.get(provider_id, ""))


## Returns the environment variable name for a DataStore API key property, or `""`.
static func get_env_var_name(prop_name: String) -> String:
	return str(ENV_MAP.get(prop_name, ""))


## Returns the trimmed environment variable value for a DataStore API key property, or `""`.
static func get_env_value(prop_name: String) -> String:
	var env_name: String = get_env_var_name(prop_name)
	if env_name.is_empty():
		return ""
	return OS.get_environment(env_name).strip_edges()


## Resolves an API key from environment first, falling back to `saved_value`, and updates tracking.
static func resolve_key(
	prop_name: String,
	saved_value: String,
	env_sources: Dictionary
) -> String:
	var env_name: String = get_env_var_name(prop_name)
	var env_val: String = get_env_value(prop_name)
	if not env_val.is_empty():
		env_sources[prop_name] = env_name
		return env_val
	env_sources.erase(prop_name)
	return saved_value


## Returns `""` when `prop_name` is sourced from an environment variable so it is not written.
static func key_for_disk(
	prop_name: String,
	current_value: String,
	env_sources: Dictionary
) -> String:
	if env_sources.has(prop_name):
		return ""
	return current_value


## Prepares an explicitly saved API key value and updates `env_sources` tracking.
static func prepare_key_for_save(
	prop_name: String,
	raw_value: String,
	env_sources: Dictionary
) -> String:
	var clean_val: String = raw_value.strip_edges()
	var env_name: String = get_env_var_name(prop_name)
	var env_val: String = get_env_value(prop_name)
	if not env_val.is_empty() and (clean_val.is_empty() or clean_val == env_val):
		env_sources[prop_name] = env_name
		return env_val
	env_sources.erase(prop_name)
	return clean_val


## Loads AI settings and cloud API keys into `store`, preferring env vars for API keys.
static func load_ai_settings(
	cfg: ConfigFile,
	store: Object,
	env_sources: Dictionary,
	read_config: bool
) -> void:
	if read_config:
		for pair: Array in AI_SETTING_DEFAULTS:
			store.set(StringName(str(pair[0])), str(cfg.get_value("ai", str(pair[0]), pair[1])))
	for k_var: Variant in ENV_MAP.keys():
		var kp: String = str(k_var)
		var saved_val: String = str(cfg.get_value("ai", kp, "")) if read_config else ""
		store.set(StringName(kp), resolve_key(kp, saved_val, env_sources))


## Writes AI settings and cloud API keys from `store` into `cfg`, blanking out env-sourced keys.
static func write_ai_settings(
	cfg: ConfigFile,
	store: Object,
	env_sources: Dictionary
) -> void:
	for pair: Array in AI_SETTING_DEFAULTS:
		var prop_k: String = str(pair[0])
		cfg.set_value("ai", prop_k, str(store.get(StringName(prop_k))))
	for k_var: Variant in ENV_MAP.keys():
		var kp: String = str(k_var)
		cfg.set_value("ai", kp, key_for_disk(kp, str(store.get(StringName(kp))), env_sources))


## Restricts a saved settings file to POSIX `0600` (owner read/write) on Linux and macOS.
static func restrict_file_permissions(res_or_user_path: String) -> Error:
	if not (OS.has_feature("linux") or OS.has_feature("macos")):
		return OK
	var global_path: String = ProjectSettings.globalize_path(res_or_user_path)
	var perm_err: Error = FileAccess.set_unix_permissions(
		global_path, FileAccess.UNIX_READ_OWNER | FileAccess.UNIX_WRITE_OWNER
	)
	if perm_err != OK:
		push_warning(
			"DataStore: failed to set 0600 permissions on %s (err=%d)" % [global_path, perm_err]
		)
	return perm_err
