# gdlint: ignore = max-public-methods
# gdlint: ignore = max-file-lines
## Persistent data store for JSON knowledge bases, user settings, sessions, and exports.
extends Node

## Pure static helpers for beat rolling, Propp formula parsing, and breakdown analytics.
class Tools:
	## Rolls a sequence of 1..55 beats with up to 3 merged beats per row (`0..100`%).
	static func roll_beat_sequence(count: int, merge_pct: float) -> Array[Dictionary]:
		var clamped_merge: float = clampf(merge_pct, 0.0, 100.0)
		var sequence: Array[Dictionary] = []
		for i: int in range(clampi(count, 1, 55)):
			var primary_id: int = randi_range(1, 55)
			var beat_ids: Array[int] = [primary_id]
			var second_id: int = _pick_unique_beat_id(beat_ids) if randf() * 100.0 <= clamped_merge else 0
			if second_id > 0:
				beat_ids.append(second_id)
			var third_id: int = _pick_unique_beat_id(beat_ids) if (
				second_id > 0 and randf() * 100.0 <= clamped_merge * 0.45
			) else 0
			if third_id > 0:
				beat_ids.append(third_id)
			sequence.append({
				"beat_ids": beat_ids, "primary_id": primary_id, "merged_id": second_id,
				"third_id": third_id, "locked": false, "notes": "",
				"has_backtracking": beat_ids.has(31)
			})
		return sequence

	## Returns default OS Downloads folder path for Markdown exports.
	static func get_default_md_export_dir() -> String:
		var dl: String = OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS)
		if dl.is_empty():
			dl = OS.get_environment("HOME").path_join("Downloads")
		return ProjectSettings.globalize_path(EXPORTS_DIR) if dl.is_empty() else dl

	## Picks a random beat ID in `1..55` not already present in `used_ids`.
	static func _pick_unique_beat_id(used_ids: Array[int]) -> int:
		var candidate: int = randi_range(1, 55)
		var tries: int = 0
		while used_ids.has(candidate) and tries < 10:
			candidate = (candidate % 55) + 1
			tries += 1
		return candidate
	## Parses and validates a Propp algebraic formula into tokens, moves, outline, and beat IDs.
	static func parse_propp_formula(formula_str: String, lang: String = "") -> Dictionary:
		var use_lang: String = DataStore.language if lang.is_empty() else lang
		return ProppParserCls.parse(
			formula_str, PROPP_SYMBOL_FALLBACK, DataStore.propp_data, use_lang
		)

	## Computes pacing analytics for a breakdown dictionary.
	static func compute_breakdown_stats(breakdown: Dictionary) -> Dictionary:
		var entries_var: Variant = breakdown.get("entries")
		var entries: Array = entries_var if entries_var is Array else []
		var total_beats: int = 0
		var unique_beats: Dictionary = {}
		var beat_frequency: Dictionary = {}
		var max_end_sec: int = 0
		for item_var: Variant in entries:
			if not (item_var is Dictionary):
				continue
			var entry: Dictionary = item_var
			max_end_sec = maxi(max_end_sec, int(entry.get("time_sec", 0)))
			max_end_sec = maxi(max_end_sec, int(entry.get("end_sec", 0)))
			var beat_ids_var: Variant = entry.get("beat_ids")
			if beat_ids_var is Array:
				var beat_ids_arr: Array = beat_ids_var
				for b_var: Variant in beat_ids_arr:
					var b_id: int = int(b_var)
					total_beats += 1
					unique_beats[b_id] = true
					beat_frequency[b_id] = int(beat_frequency.get(b_id, 0)) + 1
		var duration_sec: int = int(breakdown.get("duration_sec", max_end_sec))
		if duration_sec <= 0:
			duration_sec = max_end_sec
		var avg_spb: float = (
			float(duration_sec) / float(total_beats)
			if total_beats > 0 and duration_sec > 0 else 0.0
		)
		return {
			"total_entries": entries.size(), "total_beats": total_beats,
			"unique_beats_count": unique_beats.size(), "avg_seconds_per_beat": avg_spb,
			"total_duration_sec": duration_sec, "beat_frequency": beat_frequency
		}
	## Formats a timeline breakdown dictionary as a Markdown report string.
	static func format_breakdown_markdown(breakdown: Dictionary) -> String:
		var video_id: String = str(breakdown.get("video_id", "breakdown"))
		var stats: Dictionary = compute_breakdown_stats(breakdown)
		var lines: Array[String] = [
			"# %s" % str(breakdown.get("title", video_id)), "",
			"- **Video ID**: `%s`" % video_id,
			"- **Author**: %s" % str(breakdown.get("author", "Unknown"))
		]
		if not str(breakdown.get("url", "")).is_empty():
			lines.append("- **Source URL**: %s" % str(breakdown.get("url", "")))
		lines.append("- **Total Beats**: %d (%d / 55 unique)" % [
			int(stats.get("total_beats", 0)), int(stats.get("unique_beats_count", 0))
		])
		lines.append("- **Average Pacing**: %.1fs / beat" % float(
			stats.get("avg_seconds_per_beat", 0.0)
		))
		lines.append("")
		lines.append("## Timeline Entries")
		lines.append("")
		var entries_var: Variant = breakdown.get("entries")
		if entries_var is Array:
			var entries_arr: Array = entries_var
			for item_var: Variant in entries_arr:
				if not (item_var is Dictionary):
					continue
				var entry: Dictionary = item_var
				var beat_names: Array[String] = []
				var beats_var: Variant = entry.get("beat_ids")
				if beats_var is Array:
					var beats_arr: Array = beats_var
					for b_var: Variant in beats_arr:
						beat_names.append("#%d %s" % [
							int(b_var), DataStore.get_beat_title(int(b_var), "en")
						])
				lines.append("- **[%s]** %s — `%s`" % [
					str(entry.get("time_str", "0:00")), str(entry.get("label", "")),
					", ".join(beat_names)
				])
				if not str(entry.get("notes", "")).is_empty():
					lines.append("  - %s" % str(entry.get("notes", "")))
		return "\n".join(lines)

	## Formats a V2/V1 project dictionary as a One-Page Game Design Document in Markdown.
	static func format_one_page_gdd_markdown(project: Dictionary, lang: String = "en") -> String:
		return ProjectSchemaCls.format_one_page_gdd_markdown(
			project, lang,
			Callable(DataStore, &"get_beat_title"),
			Callable(DataStore, &"get_framework_name")
		)

	## Maps a flat beat sequence array into `{coord_key: cell_dict}` matrix cells.
	static func sequence_to_cells(
		seq_arr: Array, act_count: int, cols_per_act: int, rows: int
	) -> Dictionary:
		var cells: Dictionary = {}
		var cells_per_act: int = maxi(1, cols_per_act * rows)
		for idx: int in range(seq_arr.size()):
			if not (seq_arr[idx] is Dictionary):
				continue
			var row_d: Dictionary = seq_arr[idx]
			var act_idx: int = clampi(idx / cells_per_act, 0, act_count - 1)
			var rem: int = idx % cells_per_act
			var key: String = "a%d_r%d_c%d" % [act_idx, rem / cols_per_act, rem % cols_per_act]
			var bids: Array[int] = []
			var bv: Variant = row_d.get("beat_ids")
			if bv is Array:
				var b_arr: Array = bv
				for b_var: Variant in b_arr:
					if int(b_var) >= 1 and int(b_var) <= 55 and not bids.has(int(b_var)):
						bids.append(int(b_var))
			elif row_d.has("primary_id"):
				bids.append(clampi(int(row_d.get("primary_id", 1)), 1, 55))
			cells[key] = {
				"custom_title": str(row_d.get("custom_title", "")), "beat_ids": bids,
				"notes": str(row_d.get("notes", "")),
				"locked": bool(row_d.get("locked", false)),
				"is_custom": bool(row_d.get("is_custom", false))
			}
		return cells

const ProppParserCls = preload("res://scripts/ui/propp_formula_parser.gd")
const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")
const ProjectBundleCls = preload("res://scripts/data/project_bundle.gd")
const ProjectMediaInventoryCls = preload("res://scripts/data/project_media_inventory.gd")
const ScriptImporterCls = preload("res://scripts/data/script_importer.gd")
const HistoryManagerCls = preload("res://scripts/data/history_manager.gd")
const ApiKeyStoreCls = preload("res://scripts/data/api_key_store.gd")
const DataPathHelperCls = preload("res://scripts/data/data_path_helper.gd")
const MediaStoreHelperCls = preload("res://scripts/data/media_store_helper.gd")
const StarterProjectLoaderCls = preload("res://scripts/data/starter_project_loader.gd")
const SecretStoreCls = preload("res://scripts/data/secret_store.gd")
const AtomicJsonWriterCls = preload("res://scripts/data/atomic_json_writer.gd")
const ScriptDiffCls = preload("res://scripts/data/script_diff.gd")
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")
const FdxCodecCls = preload("res://scripts/data/fdx_codec.gd")
const NarrativeExporterCls = preload("res://scripts/data/exporters/narrative_exporter.gd")
const NarrativeImporterCls = preload("res://scripts/data/importers/narrative_importer.gd")
const DATA_DIR: String = "res://data/"
const SETTINGS_PATH: String = "user://settings.cfg"
const SESSIONS_DIR: String = "user://sessions"
const PROJECTS_DIR: String = "user://projects"
const HISTORY_DIR: String = "user://history"
const PROJECT_MEDIA_DIR: String = "user://projects_media"
const BREAKDOWNS_DIR: String = "user://breakdowns"
const CUSTOM_CLIPS_DIR: String = "user://custom_clips"
const VIDEOS_DIR: String = "user://videos"
const DATASETS_DIR: String = "user://datasets"
const EXPORTS_DIR: String = "user://exports"

## Canonical fallback mapping from Propp symbol to function name and suggested KGB beat IDs.
const PROPP_SYMBOL_FALLBACK: Dictionary = {
	"α": {"name": "Initial Situation", "beats": [2, 24, 30]},
	"β": {"name": "Absentation", "beats": [2, 5]},
	"γ": {"name": "Interdiction", "beats": [2, 32]}, "δ": {"name": "Violation", "beats": [3, 25, 26]},
	"ε": {"name": "Reconnaissance", "beats": [15, 43]}, "ζ": {"name": "Delivery", "beats": [32, 33]},
	"η": {"name": "Trickery", "beats": [3, 27, 43]}, "θ": {"name": "Complicity", "beats": [3, 11]},
	"A": {"name": "Villainy", "beats": [11, 20, 26]}, "a": {"name": "Lack", "beats": [11, 22, 47]},
	"B": {"name": "Mediation", "beats": [2, 46, 47]},
	"C": {"name": "Beginning Counteraction", "beats": [5, 47]},
	"↑": {"name": "Departure", "beats": [5, 17, 25]},
	"D": {"name": "First Function of the Donor", "beats": [29, 46, 48]},
	"d": {"name": "Preparatory / Unfulfilled Donor Function", "beats": [29, 46, 48]},
	"E": {"name": "Hero's Reaction", "beats": [8, 48]},
	"H": {"name": "Struggle", "beats": [6, 20, 21]},
	"F": {"name": "Receipt of Magical Agent", "beats": [9, 51]},
	"f": {"name": "Partial / Preparatory Magical Agent", "beats": [9, 51]},
	"G": {"name": "Spatial Transference", "beats": [5, 17, 34]},
	"J": {"name": "Branding / Marking", "beats": [11, 12]},
	"I": {"name": "Victory", "beats": [21, 48]}, "N": {"name": "Solution", "beats": [8, 10, 43]},
	"K": {"name": "Liquidation of Lack", "beats": [22, 54]},
	"KF": {"name": "Combined Liquidation & Magical Agent", "beats": [9, 22, 54]},
	"↓": {"name": "Return", "beats": [5, 31]},
	"Pr": {"name": "Pursuit", "beats": [5, 19, 38]}, "Rs": {"name": "Rescue", "beats": [3, 19, 34]},
	"o": {"name": "Unrecognized Arrival", "beats": [30, 42]},
	"L": {"name": "Unfounded Claims", "beats": [3, 41]},
	"U": {"name": "Punishment", "beats": [20, 21]},
	"M": {"name": "Difficult Task", "beats": [8, 28, 48]},
	"Q": {"name": "Recognition", "beats": [2, 33]}, "Ex": {"name": "Exposure", "beats": [2, 55]},
	"T": {"name": "Transfiguration", "beats": [9, 17, 42]},
	"W": {"name": "Wedding / Reward", "beats": [2, 12, 54]},
	"w": {"name": "Reward / Marriage Variant", "beats": [2, 12, 54]},
	"X": {"name": "Bridge / Connective", "beats": [3, 35]},
	"Y": {"name": "Connective Sign / Forking Marker", "beats": [11, 35]},
	"§": {"name": "Connective / Episode Bridge", "beats": [3, 35]},
	"λ": {"name": "Motif / Structural Variant", "beats": [3, 30]}
}

## Ordered built-in timeline breakdown JSON files (`[video_id, filename]`).
const BUILTIN_BREAKDOWN_FILES: Array[Array] = [
	["hl2_ep2", "hl2_ep2_breakdown.json"], ["hl2_ep1", "hl2_ep1_breakdown.json"],
	["hl2", "hl2_breakdown.json"], ["hl2_lost_coast", "hl2_lost_coast_breakdown.json"],
	["hl2_downfall", "hl2_downfall_breakdown.json"], ["hl1", "hl1_breakdown.json"],
	["black_mesa", "black_mesa_breakdown.json"], ["journey", "journey_breakdown.json"]
]

## Allowlisted video file extensions for breakdown `local_filename` entries.
const ALLOWED_VIDEO_EXTENSIONS: Array[String] = ["mp4", "webm", "ogv", "mkv"]
## Fallback canonical IDs for the 14 Beat #31 backtracking modifiers (aligned with kgb_beats.json).
const DEFAULT_BACKTRACKING_OPTION_IDS: Array[String] = [
	"new_enemies",
	"new_obstacles_puzzles",
	"change_of_route",
	"new_bosses",
	"new_items_weapons",
	"new_visual_audio_context",
	"new_plot_cutscenes",
	"optional_content",
	"change_of_context",
	"random_encounters",
	"power_fantasy",
	"traversal_mastery",
	"teleports",
	"competitive_speedrun"
]
const UI_SCALE_MIN: float = 0.85
const UI_SCALE_MAX: float = 1.50
const UI_SCALE_DEFAULT: float = 1.0
const EDITOR_FONT_MIN: int = 12
const EDITOR_FONT_MAX: int = 24
const EDITOR_FONT_DEFAULT: int = 14
const SPLIT_RATIO_MIN: float = 0.25
const SPLIT_RATIO_MAX: float = 0.75
const SPLIT_RATIO_DEFAULT: float = 0.52
const OLLAMA_BASE_URL_DEFAULT: String = "http://127.0.0.1:11434"
const OLLAMA_NUM_CTX_MIN: int = 2048
const OLLAMA_NUM_CTX_MAX: int = 131072
const OLLAMA_NUM_CTX_DEFAULT: int = 8192
const MAX_OUTPUT_TOKENS_MIN: int = 256
const MAX_OUTPUT_TOKENS_MAX: int = 65536
const MAX_OUTPUT_TOKENS_DEFAULT: int = 8192
const TEMPERATURE_MIN: float = 0.0
const TEMPERATURE_MAX: float = 2.0
const TEMPERATURE_DEFAULT: float = 0.7

## Active configuration, loaded JSON datasets, and project state.
var provider: String = "offline"
var ollama_base_url: String = ""
var ollama_model: String = "gemma4:e4b"
var ollama_think: bool = true
var ollama_num_ctx: int = OLLAMA_NUM_CTX_DEFAULT
var max_output_tokens: int = MAX_OUTPUT_TOKENS_DEFAULT
var use_custom_temperature: bool = false
var temperature: float = TEMPERATURE_DEFAULT
var gemini_model: String = "gemini-2.5-flash"
var gemini_api_key: String = ""
var claude_model: String = "claude-sonnet-4-6"
var claude_api_key: String = ""
## Backward-compatible alias for `max_output_tokens` so legacy callers and tests keep working.
var claude_max_tokens: int:
	get:
		return max_output_tokens
	set(value):
		max_output_tokens = clampi(value, MAX_OUTPUT_TOKENS_MIN, MAX_OUTPUT_TOKENS_MAX)
var openai_model: String = "gpt-4.1"
var openai_api_key: String = ""
var custom_base_url: String = "https://openrouter.ai/api/v1"
var custom_api_key: String = ""
var custom_model: String = ""
var custom_preset_name: String = "OpenRouter"
var language: String = "en"
var ui_scale: float = UI_SCALE_DEFAULT
var editor_font_size: int = EDITOR_FONT_DEFAULT
var glass_mode: bool = false
var split_view_enabled: bool = false
var split_view_ratio: float = SPLIT_RATIO_DEFAULT
var md_export_dir: String = ""
var kgb_beats_data: Dictionary = {}
var video_clips_manifest: Dictionary = {}
var hl2_ep1_breakdown: Dictionary = {}
var hl2_ep2_breakdown: Dictionary = {}
var propp_data: Dictionary = {}
var frameworks_data: Dictionary = {}
var formalism_extract: Dictionary = {}
var craft_lessons: Dictionary = {}
var book_boulevard: Dictionary = {}
var video_sources: Dictionary = {}
var one_page_gdd_data: Dictionary = {}
var active_project_id: String = ""
var first_run_seeded: bool = false
var quick_start_dismissed: bool = false
var auto_check_updates: bool = true
var history: HistoryManagerCls = HistoryManagerCls.new()
var _config: ConfigFile = ConfigFile.new()
var _builtin_breakdowns: Dictionary = {}
## In-memory breakdown metadata cache for user files (`safe_id -> {mtime, title, title_ru}`).
var _breakdown_metadata_cache: Dictionary = {}
var _breakdown_load_count: int = 0
var _breakdown_user_disk_read_count: int = 0
var _breakdown_builtin_deepcopy_count: int = 0
var _json_cache: Dictionary = {}
var _v2_migrated: bool = false
var _custom_clips: Dictionary = {}
var _all_beats_cache: Array[Dictionary] = []
var _beats_by_id: Dictionary = {}
var _backtracking_ids_cache: Array[String] = []
var _backtracking_id_to_idx: Dictionary = {}
var _backtracking_text_to_id: Dictionary = {}
## In-memory normalized project cache keyed by sanitized project ID.
var _project_cache: Dictionary = {}
## In-memory flat project metadata summaries keyed by sanitized project ID.
var _project_metadata_index: Dictionary = {}
var _project_index_loaded: bool = false
var _project_dir_scan_count: int = 0
var _project_load_count: int = 0
var _clip_counts_cache: Dictionary = {}
var _custom_clip_exists_cache: Dictionary = {}
var _project_seq_counter: int = 0
var _env_api_keys: Dictionary = {}
var _last_saved_secrets: Dictionary = {}
var _settings_save_count: int = 0
var _secrets_save_count: int = 0
var _bundle_task_ids: Array[int] = []
var _bundle_staging_seq: int = 0
var _project_lifecycle_task_ids: Array[int] = []
var _project_lifecycle_staging_seq: int = 0
var _duplicating_source_ids: Dictionary = {}
var _deleting_project_ids: Dictionary = {}
var _active_dup_staging_ids: Dictionary = {}
var _pdf_export_task_ids: Array[int] = []
var _screenplay_export_task_ids: Array[int] = []
var _screenplay_import_task_ids: Array[int] = []
var _script_preview_tasks: Array[Dictionary] = []
var _project_write_mutex: Mutex = Mutex.new()
var _project_write_states: Dictionary = {}
var _async_write_enqueued_count: int = 0
var _async_write_worker_passes: int = 0
var _async_write_error_count: int = 0

## Initializes user directories, loads settings, parses JSON data, and migrates legacy data.
func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	_ensure_user_dirs()
	_load_settings()
	_reload_all_data()
	_migrate_legacy_sessions_to_projects()
	_migrate_v1_projects_to_v2()
	_seed_starter_project_if_needed()
	if not active_project_id.is_empty():
		if FileAccess.file_exists(_get_project_path(active_project_id)):
			history.load_for_project(active_project_id, load_project(active_project_id))
		else:
			active_project_id = ""

## Flushes pending edits, async project/history/bundle worker tasks before application shutdown.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		Events.flush_pending_edits_requested.emit()
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_PREDELETE:
		wait_for_project_lifecycle_tasks()
		flush_project_writes()
		wait_for_bundle_tasks()
		wait_for_pdf_export_tasks()
		wait_for_screenplay_export_tasks()
		wait_for_screenplay_import_tasks()
		if history != null:
			history.flush()

## Waits for any active background project, history, and bundle tasks before leaving the tree.
func _exit_tree() -> void:
	wait_for_project_lifecycle_tasks()
	flush_project_writes()
	for staging_var: Variant in _active_dup_staging_ids.keys():
		_cleanup_import_staging(str(staging_var))
	_active_dup_staging_ids.clear()
	_duplicating_source_ids.clear()
	_deleting_project_ids.clear()
	wait_for_bundle_tasks()
	wait_for_pdf_export_tasks()
	wait_for_screenplay_export_tasks()
	wait_for_screenplay_import_tasks()
	if history != null:
		history.flush()

## Builds the disk-bound provider API key dictionary, omitting env-sourced keys.
func _build_disk_secrets() -> Dictionary:
	return {
		"gemini": ApiKeyStoreCls.key_for_disk("gemini_api_key", gemini_api_key, _env_api_keys),
		"claude": ApiKeyStoreCls.key_for_disk("claude_api_key", claude_api_key, _env_api_keys),
		"openai": ApiKeyStoreCls.key_for_disk("openai_api_key", openai_api_key, _env_api_keys),
		"custom": ApiKeyStoreCls.key_for_disk("custom_api_key", custom_api_key, _env_api_keys)
	}

## Returns the active Ollama server URL: saved setting -> OLLAMA_HOST env -> default loopback.
func get_effective_ollama_base_url() -> String:
	var saved: String = ollama_base_url.strip_edges()
	if not saved.is_empty():
		return saved
	var env_host: String = OS.get_environment("OLLAMA_HOST").strip_edges()
	if not env_host.is_empty():
		return env_host
	return OLLAMA_BASE_URL_DEFAULT

## Returns true when the effective Ollama URL comes from the `OLLAMA_HOST` environment variable.
func is_ollama_url_from_env() -> bool:
	return (
		ollama_base_url.strip_edges().is_empty()
		and not OS.get_environment("OLLAMA_HOST").strip_edges().is_empty()
	)

## Saves non-secret settings to `user://settings.cfg` and keys to encrypted `user://secrets.cfg`.
func save_settings() -> Error:
	if md_export_dir.strip_edges().is_empty():
		md_export_dir = Tools.get_default_md_export_dir()
	ollama_num_ctx = clampi(ollama_num_ctx, OLLAMA_NUM_CTX_MIN, OLLAMA_NUM_CTX_MAX)
	max_output_tokens = clampi(max_output_tokens, MAX_OUTPUT_TOKENS_MIN, MAX_OUTPUT_TOKENS_MAX)
	temperature = snappedf(clampf(temperature, TEMPERATURE_MIN, TEMPERATURE_MAX), 0.01)
	for entry: Array in [
		["ai", "provider", provider], ["ai", "ollama_base_url", ollama_base_url.strip_edges()],
		["ai", "ollama_model", ollama_model],
		["ai", "ollama_think", ollama_think],
		["ai", "ollama_num_ctx", ollama_num_ctx],
		["ai", "max_output_tokens", max_output_tokens],
		["ai", "use_custom_temperature", use_custom_temperature],
		["ai", "temperature", temperature],
		["ai", "gemini_model", gemini_model], ["ai", "claude_model", claude_model],
		["ai", "claude_max_tokens", max_output_tokens],
		["ai", "openai_model", openai_model], ["ai", "custom_base_url", custom_base_url],
		["ai", "custom_model", custom_model], ["ai", "custom_preset_name", custom_preset_name],
		["ui", "language", language], ["ui", "ui_scale", ui_scale],
		["ui", "editor_font_size", editor_font_size],
		["ui", "glass_mode", glass_mode],
		["ui", "split_view_enabled", split_view_enabled],
		["ui", "split_view_ratio", split_view_ratio],
		["export", "md_export_dir", md_export_dir],
		["project", "last_project_id", active_project_id],
		["migration", "v2_migrated", _v2_migrated],
		["app", "first_run_seeded", first_run_seeded],
		["app", "auto_check_updates", auto_check_updates],
		["ui", "quick_start_dismissed", quick_start_dismissed]
	]:
		_config.set_value(str(entry[0]), str(entry[1]), entry[2])
	SecretStoreCls.erase_legacy_plaintext_keys(_config)
	if _config.has_section("custom_clips"):
		_config.erase_section("custom_clips")
	for key_var: Variant in _custom_clips.keys():
		_config.set_value("custom_clips", str(key_var), str(_custom_clips[key_var]))
	var disk_secrets: Dictionary = _build_disk_secrets()
	var secrets_missing: bool = not FileAccess.file_exists(SecretStoreCls.SECRETS_PATH)
	if secrets_missing or disk_secrets != _last_saved_secrets:
		var sec_err: Error = SecretStoreCls.save_secrets(disk_secrets)
		ApiKeyStoreCls.restrict_file_permissions(SecretStoreCls.SECRETS_PATH)
		if sec_err == OK:
			_last_saved_secrets = disk_secrets.duplicate()
			_secrets_save_count += 1
	var save_err: Error = _config.save(SETTINGS_PATH)
	if save_err != OK:
		return save_err
	_settings_save_count += 1
	ApiKeyStoreCls.restrict_file_permissions(SETTINGS_PATH)
	return OK

## Returns `true` when `prop_name` is currently loaded from an environment variable.
func is_api_key_from_env(prop_name: String) -> bool:
	return _env_api_keys.has(prop_name)

## Prepares and assigns an API key input in memory without saving to disk yet.
func prepare_api_key_for_save(prop_name: String, key_value: String) -> void:
	var val: String = ApiKeyStoreCls.prepare_key_for_save(prop_name, key_value, _env_api_keys)
	set(StringName(prop_name), val)

## Explicitly saves an API key from the UI while avoiding persisting env-sourced secrets.
func save_api_key(prop_name: String, key_value: String) -> Error:
	prepare_api_key_for_save(prop_name, key_value)
	var err: Error = save_settings()
	Events.provider_changed.emit(provider, get_active_model())
	return err

## Returns locally saved API key for `provider_id`, falling back to its environment variable.
func get_effective_api_key(provider_id: String) -> String:
	var keys: Dictionary = {
		"gemini": gemini_api_key, "claude": claude_api_key,
		"openai": openai_api_key, "custom": custom_api_key
	}
	return SecretStoreCls.resolve_key(str(keys.get(provider_id, "")), provider_id)

## Provider, language, and active model helpers.
func set_provider(new_provider: String) -> void:
	if new_provider in ["offline", "ollama", "gemini", "claude", "openai", "custom"]:
		provider = new_provider
		save_settings()
		Events.provider_changed.emit(provider, get_active_model())
func set_language(lang_code: String) -> void:
	var norm: String = "ru" if lang_code.to_lower() == "ru" else "en"
	if norm != language:
		language = norm
		save_settings()
		_refresh_unmodified_starter_for_language()
		Events.language_changed.emit(language)
## Sets user UI scale (`0.85..1.50`), persists settings, and emits [signal Events.ui_scale_changed].
func set_ui_scale(new_scale: float) -> void:
	var clamped: float = snappedf(clampf(new_scale, UI_SCALE_MIN, UI_SCALE_MAX), 0.01)
	if not is_equal_approx(clamped, ui_scale):
		ui_scale = clamped
		save_settings()
		Events.ui_scale_changed.emit(ui_scale)
## Sets script editor font size (`12..24`), persists settings, and emits `ui_scale_changed`.
func set_editor_font_size(new_size: int) -> void:
	var clamped: int = clampi(new_size, EDITOR_FONT_MIN, EDITOR_FONT_MAX)
	if clamped != editor_font_size:
		editor_font_size = clamped
		save_settings()
		Events.ui_scale_changed.emit(ui_scale)
## Sets translucent Glass Mode preference, persists settings, and emits `glass_mode_changed`.
func set_glass_mode(enabled: bool) -> void:
	if glass_mode != enabled:
		glass_mode = enabled
		save_settings()
		Events.glass_mode_changed.emit(glass_mode)
func set_quick_start_dismissed(dismissed: bool) -> void:
	quick_start_dismissed = dismissed
	save_settings()
func set_auto_check_updates(enabled: bool) -> void:
	if auto_check_updates != enabled:
		auto_check_updates = enabled
		save_settings()
		Events.auto_update_setting_changed.emit(auto_check_updates)
## Persists whether the Beat Studio + Script split view is active.
func set_split_view_enabled(enabled: bool) -> void:
	if split_view_enabled != enabled:
		split_view_enabled = enabled
		save_settings()
## Persists the clamped horizontal split-pane divider ratio (`0.25..0.75`).
func set_split_view_ratio(ratio: float) -> void:
	var clamped: float = snappedf(clampf(ratio, SPLIT_RATIO_MIN, SPLIT_RATIO_MAX), 0.01)
	if not is_equal_approx(clamped, split_view_ratio):
		split_view_ratio = clamped
		save_settings()
func open_starter_project() -> String:
	var res: Dictionary = StarterProjectLoaderCls.ensure_starter_file(
		PROJECTS_DIR, language, PROJECT_MEDIA_DIR
	)
	var sid: String = str(res.get("id", ""))
	if sid.is_empty():
		return ""
	var created: bool = bool(res.get("created", false))
	var migrated: bool = bool(res.get("migrated", false))
	if created or migrated:
		var clean_sid: String = _sanitize_filename(sid)
		_project_cache.erase(clean_sid)
		_project_metadata_index.erase(clean_sid)
	var starter_ref: Dictionary = _load_project_cached_ref(sid)
	if not starter_ref.is_empty():
		_upsert_project_summary(sid, starter_ref)
	if created:
		_seed_starter_history(sid, starter_ref, language)
		Events.project_created.emit(sid)
	set_active_project(sid)
	return sid
## Overwrites the starter project in the active language, clears caches/history, and re-seeds.
func reset_starter_project(open_after_reset: bool = false) -> String:
	var target_sid: String = _sanitize_filename(StarterProjectLoaderCls.get_starter_project_id())
	if not target_sid.is_empty():
		flush_project_writes(target_sid)
		ProjectBundleCls.delete_project_media_dir(target_sid, PROJECT_MEDIA_DIR)
	var existed: bool = (
		not target_sid.is_empty() and FileAccess.file_exists(_get_project_path(target_sid))
	)
	var res: Dictionary = StarterProjectLoaderCls.reset_starter_project(
		PROJECTS_DIR, language, PROJECT_MEDIA_DIR
	)
	var sid: String = _sanitize_filename(str(res.get("id", "")))
	var proj_var: Variant = res.get("project")
	if sid.is_empty() or not (proj_var is Dictionary):
		return ""
	var proj: Dictionary = proj_var
	invalidate_project_cache(sid)
	_project_cache[sid] = proj.duplicate(true)
	_upsert_project_summary(sid, proj)
	_seed_starter_history(sid, proj, language)
	if not existed:
		Events.project_created.emit(sid)
	if open_after_reset:
		set_active_project(sid)
		Events.project_saved.emit(sid)
		Events.project_structure_changed.emit(sid, "starter_reset")
	elif active_project_id == sid:
		Events.project_opened.emit(sid)
		Events.project_saved.emit(sid)
		Events.project_structure_changed.emit(sid, "starter_reset")
		Events.history_changed.emit(sid)
	else:
		Events.project_saved.emit(sid)
	return sid
func get_active_model() -> String:
	match provider:
		"offline": return ""
		"gemini": return gemini_model
		"claude": return claude_model
		"openai": return openai_model
		"custom": return custom_model
		_: return ollama_model

## Returns all 55 beat dictionaries ordered by ID from the in-memory cache.
func get_all_beats() -> Array[Dictionary]:
	return _all_beats_cache

## Returns the dictionary for a specific beat ID (1..55) in O(1), or `{}` if missing.
func get_beat(beat_id: int) -> Dictionary:
	var found: Variant = _beats_by_id.get(beat_id)
	return found if found is Dictionary else {}

## Returns the localized title of a beat ID (1..55).
func get_beat_title(beat_id: int, lang: String = "") -> String:
	var use_lang: String = language if lang.is_empty() else lang
	var beat_dict: Dictionary = get_beat(beat_id)
	if beat_dict.is_empty():
		return "Beat #%d" % beat_id
	var out: String = str(beat_dict.get("title_ru", "")) if use_lang == "ru" else ""
	return str(beat_dict.get("title_en", "Beat #%d" % beat_id)) if out.is_empty() else out

## Returns cached total video clip count (custom + manifest) for `beat_id` in O(1).
func get_beat_clip_count(beat_id: int) -> int:
	return int(_clip_counts_cache.get(beat_id, 0))

## Returns the 14 localized backtracking modifier strings from `kgb_beats.json`.
func get_backtracking_options(lang: String = "") -> Array[String]:
	var use_lang: String = language if lang.is_empty() else lang
	var result: Array[String] = []
	var opts_var: Variant = (
		kgb_beats_data.get("backtracking_options_ru") if use_lang == "ru" else null
	)
	if not (opts_var is Array) or (opts_var as Array).is_empty():
		opts_var = kgb_beats_data.get("backtracking_options")
	if opts_var is Array:
		var opts_arr: Array = opts_var
		for item: Variant in opts_arr:
			result.append(str(item))
	return result

## Returns the 14 stable canonical IDs for Beat #31 backtracking modifiers.
func get_backtracking_option_ids() -> Array[String]:
	_ensure_backtracking_caches()
	return _backtracking_ids_cache.duplicate()

## Returns the 14 backtracking modifiers as `{"id": String, "label": String}` entries.
func get_backtracking_option_entries(lang: String = "") -> Array[Dictionary]:
	_ensure_backtracking_caches()
	var labels: Array[String] = get_backtracking_options(lang)
	var out: Array[Dictionary] = []
	for idx: int in range(labels.size()):
		var mod_id: String = (
			_backtracking_ids_cache[idx]
			if idx < _backtracking_ids_cache.size()
			else "bt_mod_%d" % idx
		)
		out.append({"id": mod_id, "label": labels[idx]})
	return out

## Normalizes a canonical ID or legacy EN/RU backtracking string into its canonical ID.
## Unrecognized custom strings pass through trimmed unchanged.
func normalize_backtracking_mod(raw_mod: String) -> String:
	var clean: String = raw_mod.strip_edges()
	if clean.is_empty():
		return ""
	_ensure_backtracking_caches()
	if _backtracking_id_to_idx.has(clean):
		return clean
	var lower_clean: String = clean.to_lower()
	if _backtracking_id_to_idx.has(lower_clean):
		return lower_clean
	var mapped: Variant = _backtracking_text_to_id.get(clean)
	if mapped is String and not (mapped as String).is_empty():
		return mapped as String
	return clean

## Normalizes an array of mixed canonical IDs, legacy EN/RU strings, and custom strings.
func normalize_backtracking_mods(raw_mods: Variant) -> Array[String]:
	var out: Array[String] = []
	if not (raw_mods is Array):
		return out
	var seen: Dictionary = {}
	for item_var: Variant in (raw_mods as Array):
		var norm: String = normalize_backtracking_mod(str(item_var))
		if not norm.is_empty() and not seen.has(norm):
			seen[norm] = true
			out.append(norm)
	return out

## Resolves a canonical ID (or legacy EN/RU string) into localized modifier text for `lang`.
## Unrecognized custom strings pass through trimmed unchanged.
func resolve_backtracking_mod(mod_or_id: String, lang: String = "") -> String:
	var norm: String = normalize_backtracking_mod(mod_or_id)
	if norm.is_empty():
		return ""
	_ensure_backtracking_caches()
	if _backtracking_id_to_idx.has(norm):
		var idx: int = int(_backtracking_id_to_idx[norm])
		var options: Array[String] = get_backtracking_options(lang)
		if idx >= 0 and idx < options.size():
			return options[idx]
	return norm

## Resolves an array of backtracking modifier IDs or strings into localized text for `lang`.
func resolve_backtracking_mods(raw_mods: Variant, lang: String = "") -> Array[String]:
	var out: Array[String] = []
	if not (raw_mods is Array):
		return out
	var seen: Dictionary = {}
	for item_var: Variant in (raw_mods as Array):
		var resolved: String = resolve_backtracking_mod(str(item_var), lang)
		if not resolved.is_empty() and not seen.has(resolved):
			seen[resolved] = true
			out.append(resolved)
	return out

## Ensures backtracking modifier ID and text lookup caches are populated.
func _ensure_backtracking_caches() -> void:
	if _backtracking_ids_cache.is_empty():
		_rebuild_backtracking_caches()

## Rebuilds O(1) lookup tables mapping canonical IDs and EN/RU modifier texts.
func _rebuild_backtracking_caches() -> void:
	_backtracking_ids_cache.clear()
	_backtracking_id_to_idx.clear()
	_backtracking_text_to_id.clear()
	var ids_var: Variant = kgb_beats_data.get("backtracking_option_ids")
	if ids_var is Array and not (ids_var as Array).is_empty():
		for item_var: Variant in (ids_var as Array):
			var clean_id: String = str(item_var).strip_edges()
			if not clean_id.is_empty():
				_backtracking_ids_cache.append(clean_id)
	if _backtracking_ids_cache.is_empty():
		for fallback_id: String in DEFAULT_BACKTRACKING_OPTION_IDS:
			_backtracking_ids_cache.append(fallback_id)
	for idx: int in range(_backtracking_ids_cache.size()):
		var mod_id: String = _backtracking_ids_cache[idx]
		_backtracking_id_to_idx[mod_id] = idx
		_backtracking_text_to_id[mod_id] = mod_id
	for opt_key: String in ["backtracking_options", "backtracking_options_ru"]:
		var opts_var: Variant = kgb_beats_data.get(opt_key)
		if not (opts_var is Array):
			continue
		var opts_arr: Array = opts_var
		var limit: int = mini(opts_arr.size(), _backtracking_ids_cache.size())
		for idx: int in range(limit):
			var txt: String = str(opts_arr[idx]).strip_edges()
			if not txt.is_empty():
				_backtracking_text_to_id[txt] = _backtracking_ids_cache[idx]

## Returns all available video clips for a beat (custom clip + manifest clips).
func get_beat_clips(beat_id: int) -> Array[Dictionary]:
	return MediaStoreHelperCls.get_beat_clips(beat_id, _custom_clips, video_clips_manifest)

## Returns true if inline FFmpeg video playback is supported on this platform.
func is_inline_video_supported() -> bool:
	return MediaStoreHelperCls.is_inline_video_supported()
## Resolves a `res://` or `user://` media path to a filesystem path.
func resolve_media_path(raw_path: String) -> String:
	return MediaStoreHelperCls.resolve_media_path(raw_path)
## Returns true if `clip_path` exists on disk.
func clip_file_exists(clip_path: String) -> bool:
	return MediaStoreHelperCls.clip_file_exists(clip_path)
## Returns true if inline video playback is supported and `clip_path` exists on disk.
func can_play_clip_locally(clip_path: String) -> bool:
	return MediaStoreHelperCls.can_play_clip_locally(clip_path)
## Copies or links a local walkthrough video into `user://videos/` and returns its filename.
func link_breakdown_video(source_path: String, video_id: String) -> String:
	return MediaStoreHelperCls.link_breakdown_video(source_path, video_id, VIDEOS_DIR)

## Validates and prepares source/destination paths for an async breakdown video copy.
func prepare_breakdown_video_copy(source_path: String, video_id: String) -> Dictionary:
	return MediaStoreHelperCls.prepare_breakdown_video_copy(source_path, video_id, VIDEOS_DIR)

## Validates and prepares source/destination paths for an async custom clip copy.
func prepare_custom_clip_copy(source_path: String, beat_id: int) -> Dictionary:
	return MediaStoreHelperCls.prepare_custom_clip_copy(source_path, beat_id, CUSTOM_CLIPS_DIR)

## Returns primary video clip metadata for a beat, preferring any user custom clip if attached.
func get_clip_info(beat_id: int) -> Dictionary:
	var all_clips: Array[Dictionary] = get_beat_clips(beat_id)
	return {} if all_clips.is_empty() else all_clips[0]

## Imports or registers a custom clip for `beat_id` (empty path clears custom override).
func import_custom_clip(source_path: String, beat_id: int) -> String:
	var key_str: String = str(beat_id)
	var trimmed: String = source_path.strip_edges()
	if trimmed.is_empty():
		_custom_clips.erase(key_str)
		_rebuild_clip_caches()
		save_settings()
		Events.custom_clip_attached.emit(beat_id, "")
		return ""
	var saved_path: String = MediaStoreHelperCls.import_custom_clip_file(
		trimmed, beat_id, CUSTOM_CLIPS_DIR
	)
	if not saved_path.is_empty():
		_custom_clips[key_str] = saved_path
		_rebuild_clip_caches()
		save_settings()
		Events.custom_clip_attached.emit(beat_id, saved_path)
	return saved_path

## Session persistence helpers (`save_session`, `load_session`, `list_sessions`).
func save_session(session_name: String, payload: Dictionary) -> String:
	var safe_name: String = _sanitize_filename(session_name)
	if safe_name.is_empty():
		safe_name = "session_%d" % int(Time.get_unix_time_from_system())
	var file_path: String = "%s/%s.json" % [SESSIONS_DIR, safe_name]
	var data_to_save: Dictionary = payload.duplicate(true)
	data_to_save["session_name"] = safe_name
	data_to_save["saved_at"] = Time.get_datetime_string_from_system()
	return file_path if _write_json_file(file_path, data_to_save) == OK else ""
## Loads a saved Beat Studio session from `user://sessions/`.
func load_session(session_name: String) -> Dictionary:
	var safe: String = _sanitize_filename(session_name.strip_edges().trim_suffix(".json"))
	return {} if safe.is_empty() else _load_json_dict("%s/%s.json" % [SESSIONS_DIR, safe])

## Returns sorted list of saved session names (without `.json` extension).
func list_sessions() -> Array[String]:
	return _list_json_basenames(SESSIONS_DIR)
## Exports Markdown text into `md_export_dir` (or explicit path) and returns full saved path.
func export_markdown(filename: String, content: String) -> String:
	return export_text_file(filename, "md", content)

## Creates a new schema v2 game project under `user://projects/` and emits `project_created`.
func create_project(
	title: String, act_count: int = 3, cols_per_act: int = 3, rows: int = 4,
	premise: String = "", first_chapter_title: String = "Chapter 1",
	template_id: String = "blank"
) -> Dictionary:
	var clean_title: String = title.strip_edges()
	if clean_title.is_empty():
		clean_title = "Untitled Project"
	var project_id: String = _make_unique_project_id(clean_title)
	var project: Dictionary = ProjectSchemaCls.create_game_project(
		project_id, clean_title, first_chapter_title, act_count, cols_per_act, rows,
		premise, template_id, language
	)
	if _write_json_file(_get_project_path(project_id), project) != OK:
		return {}
	_project_cache[project_id] = project.duplicate(true)
	_upsert_project_summary(project_id, project)
	Events.project_created.emit(project_id)
	return project

## Saves updated payload for `project_id`, optionally pushing history and broadcasting changes.
func save_project(
	project_id: String, payload: Dictionary,
	history_label: String = "", source_tab: String = ""
) -> String:
	var safe_id: String = _sanitize_filename(project_id)
	if safe_id.is_empty():
		return ""
	var file_path: String = _get_project_path(safe_id)
	var has_cached: bool = _project_cache.has(safe_id)
	var merged: Dictionary
	if has_cached:
		merged = (_project_cache[safe_id] as Dictionary).duplicate(false)
	else:
		flush_project_writes(safe_id)
		merged = ProjectSchemaCls.normalize_project(_load_json_dict(file_path))
	var snapshot: Dictionary
	var is_fast_partial: bool = (
		has_cached
		and not payload.has("chapters")
		and not payload.has("matrix")
		and not payload.has("beat_bank")
		and int(merged.get("schema_version", 0)) >= ProjectSchemaCls.SCHEMA_VERSION
		and merged.get("chapters") is Array
		and not (merged["chapters"] as Array).is_empty()
	)
	var is_fast_ref_board: bool = (
		has_cached
		and source_tab == "ref_board"
		and int(merged.get("schema_version", 0)) >= ProjectSchemaCls.SCHEMA_VERSION
		and merged.get("chapters") is Array
		and not (merged["chapters"] as Array).is_empty()
	)
	if is_fast_partial:
		_merge_partial_project_payload(merged, payload, true)
		if payload.has("script"):
			merged["script"] = ProjectSchemaCls._normalize_script(
				merged.get("script"), str(merged.get("title", ""))
			)
		if payload.has("bible") or payload.has("lore"):
			merged["bible"] = ProjectSchemaCls._normalize_bible(merged.get("bible"), merged)
		if payload.has("active_chapter_id"):
			var act_id: String = str(merged.get("active_chapter_id", "")).strip_edges()
			if ProjectSchemaCls.find_chapter_index(merged, act_id) < 0:
				var first_ch: Dictionary = (merged["chapters"] as Array)[0] as Dictionary
				merged["active_chapter_id"] = str(first_ch.get("id", "ch_1"))
		snapshot = merged
	elif is_fast_ref_board:
		_merge_ref_board_full_payload(merged, payload)
		snapshot = merged
	else:
		if payload.has("chapters"):
			_merge_full_project_payload(merged, payload, source_tab)
		else:
			_merge_partial_project_payload(merged, payload)
		snapshot = ProjectSchemaCls.normalize_project(merged)
	if not is_fast_partial and not is_fast_ref_board:
		NarrativeExporterCls.NarrativeExportModelCls.reconcile_project_line_registry(
			snapshot, language
		)
	snapshot["id"] = safe_id
	if str(snapshot.get("created_at", "")).is_empty():
		snapshot["created_at"] = Time.get_datetime_string_from_system()
	snapshot["updated_at"] = Time.get_datetime_string_from_system()
	snapshot["updated_ts"] = Time.get_unix_time_from_system()
	_project_cache[safe_id] = snapshot
	_upsert_project_summary(safe_id, snapshot)
	_enqueue_project_write(safe_id, file_path, snapshot)
	Events.project_saved.emit(safe_id)
	if not history_label.is_empty() and safe_id == active_project_id:
		history.push_snapshot(history_label, snapshot, true)
		Events.history_changed.emit(safe_id)
	if not source_tab.is_empty():
		Events.project_structure_changed.emit(safe_id, source_tab)
	return file_path

## Coordinates cross-pane chapter switches with synchronous flush and partial save.
func set_active_chapter(
	project_id: String, chapter_id: String, _source_tab: String = ""
) -> bool:
	var safe_id: String = _sanitize_filename(project_id)
	var clean_chapter_id: String = chapter_id.strip_edges()
	if safe_id.is_empty() or clean_chapter_id.is_empty():
		return false
	Events.flush_pending_edits_requested.emit()
	var saved_path: String = save_project(
		safe_id, {"active_chapter_id": clean_chapter_id}, "", ""
	)
	if saved_path.is_empty():
		return false
	var effective_chapter_id: String = clean_chapter_id
	if _project_cache.has(safe_id):
		effective_chapter_id = str(
			(_project_cache[safe_id] as Dictionary).get("active_chapter_id", clean_chapter_id)
		)
	Events.active_chapter_changed.emit(safe_id, effective_chapter_id)
	return true


## Waits for pending asynchronous project writes for `project_id` (or all projects if empty).
func flush_project_writes(project_id: String = "") -> void:
	if not project_id.is_empty():
		var sid: String = _sanitize_filename(project_id.strip_edges().trim_suffix(".json"))
		if not sid.is_empty():
			_flush_single_project_write(sid)
		return
	while true:
		_project_write_mutex.lock()
		var ids: Array = _project_write_states.keys()
		_project_write_mutex.unlock()
		if ids.is_empty():
			return
		for id_var: Variant in ids:
			_flush_single_project_write(str(id_var))

## Enqueues a per-project coalesced async JSON write on `WorkerThreadPool` (latest-wins).
func _enqueue_project_write(safe_id: String, file_path: String, snapshot: Dictionary) -> void:
	var old_tid: int = -1
	_project_write_mutex.lock()
	_async_write_enqueued_count += 1
	var state_var: Variant = _project_write_states.get(safe_id)
	var state: Dictionary = state_var if state_var is Dictionary else {
		"in_flight": false,
		"task_id": -1,
		"pending": false,
		"pending_path": "",
		"pending_data": {}
	}
	_project_write_states[safe_id] = state
	if bool(state.get("in_flight", false)):
		state["pending"] = true
		state["pending_path"] = file_path
		state["pending_data"] = snapshot
		_project_write_mutex.unlock()
		return
	old_tid = int(state.get("task_id", -1))
	state["in_flight"] = true
	state["pending"] = false
	state["pending_path"] = ""
	state["pending_data"] = {}
	var tid: int = WorkerThreadPool.add_task(
		_worker_write_project.bind(safe_id, file_path, snapshot),
		false,
		"ProjectSave"
	)
	state["task_id"] = tid
	_project_write_mutex.unlock()
	if old_tid != -1:
		WorkerThreadPool.wait_for_task_completion(old_tid)

## Worker task serializing and atomically writing project JSON, draining coalesced updates.
func _worker_write_project(safe_id: String, file_path: String, snapshot: Dictionary) -> void:
	var cur_path: String = file_path
	var cur_data: Dictionary = snapshot
	while true:
		var err: Error = AtomicJsonWriterCls.write_json(cur_path, cur_data, "\t")
		if err != OK:
			call_deferred(&"_on_project_write_failed", safe_id, cur_path, err)
		_project_write_mutex.lock()
		_async_write_worker_passes += 1
		var state_var: Variant = _project_write_states.get(safe_id)
		if state_var is Dictionary:
			var state: Dictionary = state_var
			if bool(state.get("pending", false)):
				cur_path = str(state.get("pending_path", ""))
				cur_data = state.get("pending_data", {}) as Dictionary
				state["pending"] = false
				state["pending_path"] = ""
				state["pending_data"] = {}
				_project_write_mutex.unlock()
				continue
			state["in_flight"] = false
		_project_write_mutex.unlock()
		return

## Main-thread handler logging background project write errors without touching prior valid JSON.
func _on_project_write_failed(safe_id: String, file_path: String, err: Error) -> void:
	_async_write_error_count += 1
	push_error("DataStore: Async save failed for '%s' (%s): error %d" % [
		safe_id, file_path, int(err)
	])

## Waits until any active and coalesced async writes for `safe_id` finish and reaps task IDs.
func _flush_single_project_write(safe_id: String) -> void:
	while true:
		_project_write_mutex.lock()
		var state_var: Variant = _project_write_states.get(safe_id)
		if not (state_var is Dictionary):
			_project_write_mutex.unlock()
			return
		var state: Dictionary = state_var
		var tid: int = int(state.get("task_id", -1))
		var in_flight: bool = bool(state.get("in_flight", false))
		var has_pending: bool = bool(state.get("pending", false))
		if tid == -1 and not in_flight and not has_pending:
			_project_write_states.erase(safe_id)
			_project_write_mutex.unlock()
			return
		_project_write_mutex.unlock()
		if tid != -1:
			WorkerThreadPool.wait_for_task_completion(tid)
			_project_write_mutex.lock()
			var post_var: Variant = _project_write_states.get(safe_id)
			if post_var is Dictionary:
				var post: Dictionary = post_var
				if int(post.get("task_id", -1)) == tid:
					post["task_id"] = -1
				if not bool(post.get("in_flight", false)) and not bool(post.get("pending", false)):
					_project_write_states.erase(safe_id)
					_project_write_mutex.unlock()
					return
			_project_write_mutex.unlock()
		else:
			OS.delay_usec(100)

## Returns true if `safe_id` currently has an in-flight or pending async project write.
func _has_pending_project_write(safe_id: String) -> bool:
	_project_write_mutex.lock()
	var has_entry: bool = _project_write_states.has(safe_id)
	_project_write_mutex.unlock()
	return has_entry

## Loads and normalizes a narrative project dictionary by `project_id` from `user://projects/`.
func load_project(project_id: String) -> Dictionary:
	var sid: String = _sanitize_filename(project_id.strip_edges().trim_suffix(".json"))
	if sid.is_empty():
		return {}
	_project_load_count += 1
	if _project_cache.has(sid):
		return (_project_cache[sid] as Dictionary).duplicate(true)
	flush_project_writes(sid)
	var loaded: Dictionary = _load_json_dict(_get_project_path(sid))
	if loaded.is_empty():
		return {}
	if str(loaded.get("id", "")).is_empty():
		loaded["id"] = sid
	var norm: Dictionary = ProjectSchemaCls.normalize_project(loaded)
	_migrate_legacy_starter_media_if_needed(sid, norm)
	_project_cache[sid] = norm.duplicate(true)
	_upsert_project_summary(sid, norm)
	return norm

## Clears cached normalized project data and metadata summaries for `project_id`, or all if empty.
func invalidate_project_cache(project_id: String = "") -> void:
	flush_project_writes(project_id)
	if project_id.is_empty():
		_project_cache.clear()
		_project_metadata_index.clear()
		_project_index_loaded = false
		return
	var sid: String = _sanitize_filename(project_id.strip_edges().trim_suffix(".json"))
	_project_cache.erase(sid)
	_project_metadata_index.erase(sid)
	_project_index_loaded = false

## Returns a shallow copy of the indexed metadata summary for `project_id` in O(1), or `{}`.
func get_project_summary(project_id: String) -> Dictionary:
	var sid: String = _sanitize_filename(project_id.strip_edges().trim_suffix(".json"))
	if sid.is_empty():
		return {}
	if _project_metadata_index.has(sid):
		return (_project_metadata_index[sid] as Dictionary).duplicate(false)
	if _project_index_loaded:
		return {}
	var proj_ref: Dictionary = _load_project_cached_ref(sid)
	if proj_ref.is_empty():
		return {}
	var summary: Dictionary = _build_project_summary(sid, proj_ref)
	_project_metadata_index[sid] = summary
	return summary.duplicate(false)

## Returns sorted shallow copies of all saved project metadata summaries in O(P log P).
func list_project_summaries() -> Array[Dictionary]:
	_ensure_project_metadata_index()
	var summaries: Array[Dictionary] = []
	for item_var: Variant in _project_metadata_index.values():
		if item_var is Dictionary:
			summaries.append((item_var as Dictionary).duplicate(false))
	summaries.sort_custom(_compare_projects_desc)
	return summaries

## Lists all saved projects sorted by `updated_at` descending.
func list_projects() -> Array[Dictionary]:
	var projects: Array[Dictionary] = []
	for base_id: String in _list_json_basenames(PROJECTS_DIR):
		var proj: Dictionary = load_project(base_id)
		if not proj.is_empty():
			projects.append(proj)
	projects.sort_custom(_compare_projects_desc)
	return projects

## Emits `flush_pending_edits_requested` when `project_id` matches the active project.
func flush_pending_edits_for_project(project_id: String) -> void:
	if active_project_id.is_empty():
		return
	var safe_id: String = _sanitize_filename(project_id)
	if not safe_id.is_empty() and safe_id == active_project_id:
		Events.flush_pending_edits_requested.emit()

## Duplicates an existing project (including its Ref Board media) with a new ID.
func duplicate_project(project_id: String) -> Dictionary:
	flush_pending_edits_for_project(project_id)
	flush_project_writes(project_id)
	var src: Dictionary = load_project(project_id)
	if src.is_empty():
		return {}
	var src_id: String = _sanitize_filename(str(src.get("id", project_id)))
	var dup: Dictionary = src.duplicate(true)
	var new_title: String = "%s (Copy)" % str(src.get("title", "Project")).strip_edges()
	var new_id: String = _make_unique_project_id(new_title)
	var now_str: String = Time.get_datetime_string_from_system()
	dup["id"] = new_id
	dup["title"] = new_title
	dup["created_at"] = now_str
	dup["updated_at"] = now_str
	dup["updated_ts"] = Time.get_unix_time_from_system()
	ProjectBundleCls.copy_project_media_dir(src_id, new_id, PROJECT_MEDIA_DIR)
	ProjectBundleCls.rewrite_project_media_paths(dup, src_id, new_id, PROJECT_MEDIA_DIR)
	if _write_json_file(_get_project_path(new_id), dup) != OK:
		ProjectBundleCls.delete_project_media_dir(new_id, PROJECT_MEDIA_DIR)
		return {}
	_project_cache[new_id] = dup.duplicate(true)
	_upsert_project_summary(new_id, dup)
	Events.project_created.emit(new_id)
	return dup

## Exports a normalized project as formatted JSON to `target_path` (or `md_export_dir`).
func export_project_json(project_id: String, target_path: String = "") -> String:
	flush_pending_edits_for_project(project_id)
	flush_project_writes(project_id)
	var proj: Dictionary = load_project(project_id)
	if proj.is_empty():
		return ""
	var normalized: Dictionary = ProjectSchemaCls.normalize_project(proj)
	ProjectMediaInventoryCls.sanitize_project_media_for_json(normalized)
	var dest: String = target_path.strip_edges()
	var use_explicit: bool = not dest.is_empty() and _is_explicit_path(dest)
	if dest.is_empty():
		dest = str(normalized.get("title", project_id))
	return export_text_file(dest, "json", JSON.stringify(normalized, "\t"), use_explicit)

## Imports a portable V1/V2 project JSON file into `user://projects/` with a fresh ID.
func import_project_json(source_path: String) -> Dictionary:
	var clean_path: String = source_path.strip_edges()
	if clean_path.is_empty() or not FileAccess.file_exists(clean_path):
		return {}
	var raw: Dictionary = _load_json_dict(clean_path)
	if not ProjectSchemaCls.is_valid_project_dict(raw):
		return {}
	var fallback: String = clean_path.get_file().get_basename().strip_edges()
	var seed_title: String = str(raw.get("title", "")).strip_edges()
	var new_id: String = _make_unique_project_id(seed_title if not seed_title.is_empty() else fallback)
	var imported: Dictionary = ProjectSchemaCls.prepare_imported_project(raw, new_id, fallback)
	if imported.is_empty() or _write_json_file(_get_project_path(new_id), imported) != OK:
		return {}
	_project_cache[new_id] = imported.duplicate(true)
	_upsert_project_summary(new_id, imported)
	Events.project_created.emit(new_id)
	return imported

## Deletes a project JSON and its history, clears active if matching, and emits signal.
func delete_project(project_id: String) -> bool:
	var safe_id: String = _sanitize_filename(project_id)
	if safe_id.is_empty():
		return false
	flush_project_writes(safe_id)
	var path: String = _get_project_path(safe_id)
	var removed: bool = false
	if FileAccess.file_exists(path):
		removed = (DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) == OK)
	_project_cache.erase(safe_id)
	_project_metadata_index.erase(safe_id)
	history.flush()
	history.delete_for_project(safe_id)
	ProjectBundleCls.delete_project_media_dir(safe_id, PROJECT_MEDIA_DIR)
	if active_project_id == safe_id:
		active_project_id = ""
		save_settings()
		Events.project_opened.emit("")
		Events.history_changed.emit("")
	if removed:
		Events.project_deleted.emit(safe_id)
	return removed


## Returns true if `project_id` has an in-flight async duplicate or delete lifecycle task.
func is_project_lifecycle_busy(project_id: String) -> bool:
	var safe_id: String = _sanitize_filename(project_id)
	if safe_id.is_empty():
		return false
	return _duplicating_source_ids.has(safe_id) or _deleting_project_ids.has(safe_id)


## Dispatches project duplication (JSON prep + media copy) to `WorkerThreadPool`.
func duplicate_project_async(project_id: String, on_complete: Callable = Callable()) -> int:
	_reap_completed_lifecycle_tasks()
	var safe_id: String = _sanitize_filename(project_id)
	if safe_id.is_empty():
		call_deferred(
			&"_invoke_lifecycle_callback",
			_make_dup_error("", "Invalid project ID"),
			on_complete
		)
		return -1
	if is_project_lifecycle_busy(safe_id):
		call_deferred(
			&"_invoke_lifecycle_callback",
			_make_dup_error(safe_id, "Project operation already in progress", true),
			on_complete
		)
		return -1
	flush_pending_edits_for_project(safe_id)
	flush_project_writes(safe_id)
	var src_path: String = _get_project_path(safe_id)
	if not FileAccess.file_exists(src_path):
		call_deferred(
			&"_invoke_lifecycle_callback",
			_make_dup_error(safe_id, "Project not found"),
			on_complete
		)
		return -1
	_project_lifecycle_staging_seq += 1
	var staging_id: String = "__dup_staging_%d_%d" % [
		Time.get_ticks_usec(), _project_lifecycle_staging_seq
	]
	_duplicating_source_ids[safe_id] = true
	_active_dup_staging_ids[staging_id] = true
	var src_global_path: String = ProjectSettings.globalize_path(src_path)
	var task_ref: Dictionary = {"id": -1}
	var task_id: int = WorkerThreadPool.add_task(
		_worker_duplicate_project.bind(
			safe_id, src_global_path, staging_id, PROJECT_MEDIA_DIR, on_complete, task_ref
		),
		false,
		"ProjectDuplicate"
	)
	task_ref["id"] = task_id
	_project_lifecycle_task_ids.append(task_id)
	return task_id


## Removes project JSON/caches/state immediately on main, then deletes history/media off-thread.
func delete_project_async(project_id: String, on_complete: Callable = Callable()) -> int:
	_reap_completed_lifecycle_tasks()
	var safe_id: String = _sanitize_filename(project_id)
	if safe_id.is_empty():
		call_deferred(
			&"_invoke_lifecycle_callback",
			{"ok": false, "removed": false, "busy": false, "project_id": "",
				"error": "Invalid project ID"},
			on_complete
		)
		return -1
	flush_project_writes(safe_id)
	if is_project_lifecycle_busy(safe_id):
		call_deferred(
			&"_invoke_lifecycle_callback",
			{"ok": false, "removed": false, "busy": true, "project_id": safe_id,
				"error": "Project operation already in progress"},
			on_complete
		)
		return -1
	var path: String = _get_project_path(safe_id)
	var removed: bool = false
	if FileAccess.file_exists(path):
		removed = (DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) == OK)
	_project_cache.erase(safe_id)
	_project_metadata_index.erase(safe_id)
	var detached_history: Dictionary = history.detach_for_project(safe_id)
	if active_project_id == safe_id:
		active_project_id = ""
		save_settings()
		Events.project_opened.emit("")
		Events.history_changed.emit("")
	if removed:
		Events.project_deleted.emit(safe_id)
	_deleting_project_ids[safe_id] = true
	var task_ref: Dictionary = {"id": -1}
	var task_id: int = WorkerThreadPool.add_task(
		_worker_delete_project_files.bind(
			safe_id, detached_history, PROJECT_MEDIA_DIR, removed, on_complete, task_ref
		),
		false,
		"ProjectDelete"
	)
	task_ref["id"] = task_id
	_project_lifecycle_task_ids.append(task_id)
	return task_id


## Waits for all active project duplicate/delete worker tasks to finish and clears tracked IDs.
func wait_for_project_lifecycle_tasks() -> void:
	var pending: Array[int] = _project_lifecycle_task_ids.duplicate()
	_project_lifecycle_task_ids.clear()
	for tid: int in pending:
		WorkerThreadPool.wait_for_task_completion(tid)


## Reaps completed project lifecycle worker task IDs without blocking the main thread.
func _reap_completed_lifecycle_tasks() -> void:
	for i: int in range(_project_lifecycle_task_ids.size() - 1, -1, -1):
		var tid: int = _project_lifecycle_task_ids[i]
		if WorkerThreadPool.is_task_completed(tid):
			WorkerThreadPool.wait_for_task_completion(tid)
			_project_lifecycle_task_ids.remove_at(i)


## Reaps a single completed lifecycle task by `task_ref["id"]` if still tracked.
func _reap_single_lifecycle_task(task_ref: Dictionary) -> void:
	_reap_completed_lifecycle_tasks()
	var tid: int = int(task_ref.get("id", -1))
	if tid >= 0:
		var idx: int = _project_lifecycle_task_ids.find(tid)
		if idx >= 0:
			WorkerThreadPool.wait_for_task_completion(tid)
			_project_lifecycle_task_ids.remove_at(idx)


## Worker task preparing a duplicated project payload and copying media into a staging directory.
func _worker_duplicate_project(
	src_id: String,
	src_global_path: String,
	staging_id: String,
	media_root: String,
	on_complete: Callable,
	task_ref: Dictionary
) -> void:
	if not FileAccess.file_exists(src_global_path):
		call_deferred(
			&"_finish_duplicate_project_async",
			{"ok": false, "error": "Project not found", "source_id": src_id,
				"staging_id": staging_id},
			on_complete,
			task_ref
		)
		return
	var text: String = FileAccess.get_file_as_string(src_global_path)
	var parsed: Variant = JSON.parse_string(text) if not text.is_empty() else null
	if not (parsed is Dictionary) or (parsed as Dictionary).is_empty():
		call_deferred(
			&"_finish_duplicate_project_async",
			{"ok": false, "error": "Failed to read source project", "source_id": src_id,
				"staging_id": staging_id},
			on_complete,
			task_ref
		)
		return
	var loaded: Dictionary = parsed as Dictionary
	if str(loaded.get("id", "")).is_empty():
		loaded["id"] = src_id
	var dup: Dictionary = ProjectSchemaCls.normalize_project(loaded)
	var new_title: String = "%s (Copy)" % str(dup.get("title", "Project")).strip_edges()
	var now_str: String = Time.get_datetime_string_from_system()
	dup["title"] = new_title
	dup["created_at"] = now_str
	dup["updated_at"] = now_str
	dup["updated_ts"] = Time.get_unix_time_from_system()
	var copy_res: Dictionary = ProjectBundleCls.copy_project_media_dir_checked(
		src_id, staging_id, media_root
	)
	if not bool(copy_res.get("ok", false)):
		ProjectBundleCls.delete_project_media_dir(staging_id, media_root)
		call_deferred(
			&"_finish_duplicate_project_async",
			{
				"ok": false,
				"error": str(copy_res.get("error", "Failed to copy project media")),
				"source_id": src_id,
				"staging_id": staging_id
			},
			on_complete,
			task_ref
		)
		return
	ProjectBundleCls.rewrite_project_media_paths(dup, src_id, staging_id, media_root)
	call_deferred(
		&"_finish_duplicate_project_async",
		{
			"ok": true,
			"error": "",
			"source_id": src_id,
			"staging_id": staging_id,
			"project": dup,
			"media_count": int(copy_res.get("copied", 0))
		},
		on_complete,
		task_ref
	)


## Main-thread finalizer renaming staged media, writing JSON, updating caches, and signaling.
func _finish_duplicate_project_async(
	worker_res: Dictionary, on_complete: Callable, task_ref: Dictionary
) -> void:
	_reap_single_lifecycle_task(task_ref)
	var src_id: String = str(worker_res.get("source_id", ""))
	var staging_id: String = str(worker_res.get("staging_id", ""))
	_duplicating_source_ids.erase(src_id)
	_active_dup_staging_ids.erase(staging_id)
	if not bool(worker_res.get("ok", false)):
		_cleanup_import_staging(staging_id)
		_invoke_lifecycle_callback(
			_make_dup_error(src_id, str(worker_res.get("error", "Duplicate failed"))),
			on_complete
		)
		return
	var proj_var: Variant = worker_res.get("project")
	if not (proj_var is Dictionary) or (proj_var as Dictionary).is_empty():
		_cleanup_import_staging(staging_id)
		_invoke_lifecycle_callback(
			_make_dup_error(src_id, "Invalid duplicated project data"),
			on_complete
		)
		return
	var dup: Dictionary = proj_var as Dictionary
	var new_title: String = str(dup.get("title", "Project (Copy)")).strip_edges()
	var new_id: String = _make_unique_project_id(new_title)
	if not _finalize_staged_media_dir(staging_id, new_id, dup):
		_invoke_lifecycle_callback(
			_make_dup_error(src_id, "Failed to finalize duplicated media"),
			on_complete
		)
		return
	dup["id"] = new_id
	if _write_json_file(_get_project_path(new_id), dup) != OK:
		ProjectBundleCls.delete_project_media_dir(new_id, PROJECT_MEDIA_DIR)
		_cleanup_import_staging(staging_id)
		_invoke_lifecycle_callback(
			_make_dup_error(src_id, "Failed to save duplicated project"),
			on_complete
		)
		return
	_project_cache[new_id] = dup.duplicate(true)
	_upsert_project_summary(new_id, dup)
	Events.project_created.emit(new_id)
	_invoke_lifecycle_callback(
		{
			"ok": true,
			"busy": false,
			"error": "",
			"source_id": src_id,
			"project_id": new_id,
			"project": dup,
			"media_count": int(worker_res.get("media_count", 0))
		},
		on_complete
	)


## Worker task waiting for detached history writes and removing history and media directories.
func _worker_delete_project_files(
	safe_id: String,
	detached_history: Dictionary,
	media_root: String,
	removed: bool,
	on_complete: Callable,
	task_ref: Dictionary
) -> void:
	var history_ok: bool = HistoryManagerCls.cleanup_detached_project_files(detached_history)
	var media_ok: bool = ProjectBundleCls.delete_project_media_dir(safe_id, media_root)
	var err_msg: String = ""
	if not removed:
		err_msg = "Project not found"
	elif not history_ok or not media_ok:
		err_msg = "Failed to clean up project files"
	call_deferred(
		&"_finish_delete_project_async",
		{
			"ok": removed and history_ok and media_ok,
			"removed": removed,
			"busy": false,
			"history_ok": history_ok,
			"media_ok": media_ok,
			"project_id": safe_id,
			"error": err_msg
		},
		on_complete,
		task_ref
	)


## Main-thread completion handler for `delete_project_async`.
func _finish_delete_project_async(
	worker_res: Dictionary, on_complete: Callable, task_ref: Dictionary
) -> void:
	_reap_single_lifecycle_task(task_ref)
	var safe_id: String = str(worker_res.get("project_id", ""))
	_deleting_project_ids.erase(safe_id)
	_invoke_lifecycle_callback(worker_res, on_complete)


## Builds a standardized error result dictionary for `duplicate_project_async`.
func _make_dup_error(src_id: String, err: String, busy: bool = false) -> Dictionary:
	return {
		"ok": false,
		"busy": busy,
		"error": err,
		"source_id": src_id,
		"project_id": "",
		"project": {},
		"media_count": 0
	}


## Invokes an async project lifecycle completion callback if it is still valid.
func _invoke_lifecycle_callback(res: Dictionary, on_complete: Callable) -> void:
	if on_complete.is_valid():
		on_complete.call(res)
## Exports `project_id` and its local Ref Board media as a `.kgb.zip` bundle into `md_export_dir`.
func export_project_bundle(project_id: String) -> Dictionary:
	flush_pending_edits_for_project(project_id)
	flush_project_writes(project_id)
	var proj: Dictionary = load_project(project_id)
	if proj.is_empty():
		return {"ok": false, "path": "", "media_count": 0, "error": "Project not found"}
	var dir_s: String = md_export_dir.strip_edges()
	return ProjectBundleCls.export_project_to_dir(
		proj, Tools.get_default_md_export_dir() if dir_s.is_empty() else dir_s
	)
## Dispatches `.kgb.zip` bundle export to `WorkerThreadPool` and invokes `on_complete(res)`.
func export_project_bundle_async(
	project_id: String, on_complete: Callable = Callable(), target_path: String = ""
) -> int:
	_reap_completed_bundle_tasks()
	flush_pending_edits_for_project(project_id)
	flush_project_writes(project_id)
	var proj: Dictionary = load_project(project_id)
	if proj.is_empty():
		call_deferred(
			&"_invoke_bundle_callback",
			{"ok": false, "path": "", "media_count": 0, "error": "Project not found"},
			on_complete
		)
		return -1
	var explicit_path: String = target_path.strip_edges()
	var resolved_target_path: String = ""
	if not explicit_path.is_empty():
		resolved_target_path = DataPathHelperCls.resolve_explicit_export_path(
			explicit_path, "kgb.zip"
		)
		if resolved_target_path.is_empty():
			call_deferred(
				&"_invoke_bundle_callback",
				{"ok": false, "path": "", "media_count": 0, "error": "Invalid export path"},
				on_complete
			)
			return -1
	var proj_copy: Dictionary = proj.duplicate(true)
	var dir_s: String = md_export_dir.strip_edges()
	var target_dir: String = Tools.get_default_md_export_dir() if dir_s.is_empty() else dir_s
	var task_id: int = WorkerThreadPool.add_task(
		_worker_export_bundle.bind(proj_copy, target_dir, resolved_target_path, on_complete),
		false,
		"BundleExport"
	)
	_bundle_task_ids.append(task_id)
	return task_id
## Imports a `.kgb.zip`, `.fountain`, or `.md` file as a new project with a collision-safe ID.
func import_project_file(file_path: String) -> Dictionary:
	var res: Dictionary = ProjectBundleCls.import_project_source(
		file_path, PROJECT_MEDIA_DIR, Callable(self, &"_make_unique_project_id"), ScriptImporterCls
	)
	if not bool(res.get("ok", false)):
		return res
	var new_id: String = str(res.get("project_id", ""))
	if _write_json_file(_get_project_path(new_id), res["project"]) != OK:
		ProjectBundleCls.delete_project_media_dir(new_id, PROJECT_MEDIA_DIR)
		return {"ok": false, "error": "Failed to save imported project"}
	var imported_proj: Dictionary = res["project"] as Dictionary
	_project_cache[new_id] = imported_proj.duplicate(true)
	_upsert_project_summary(new_id, imported_proj)
	Events.project_created.emit(new_id)
	return res
## Dispatches `.kgb.zip`, `.fountain`, or `.md` import to `WorkerThreadPool` and finalizes on main.
func import_project_file_async(file_path: String, on_complete: Callable = Callable()) -> int:
	_reap_completed_bundle_tasks()
	var clean_path: String = file_path.strip_edges()
	if clean_path.is_empty():
		call_deferred(
			&"_invoke_bundle_callback",
			{"ok": false, "error": "Invalid import path", "project": {},
				"project_id": "", "media_count": 0},
			on_complete
		)
		return -1
	_bundle_staging_seq += 1
	var staging_id: String = "__import_staging_%d_%d" % [Time.get_ticks_usec(), _bundle_staging_seq]
	var task_id: int = WorkerThreadPool.add_task(
		_worker_import_project_file.bind(clean_path, staging_id, PROJECT_MEDIA_DIR, on_complete),
		false,
		"BundleImport"
	)
	_bundle_task_ids.append(task_id)
	return task_id
## Dispatches entity extraction for a pre-parsed script project and finalizes import on main.
func commit_parsed_script_import_async(
	project: Dictionary, on_complete: Callable = Callable()
) -> int:
	_reap_completed_bundle_tasks()
	if project.is_empty():
		call_deferred(
			&"_invoke_bundle_callback",
			{"ok": false, "error": "Invalid imported project data", "project": {},
				"project_id": "", "media_count": 0},
			on_complete
		)
		return -1
	var proj_copy: Dictionary = project.duplicate(true)
	var task_id: int = WorkerThreadPool.add_task(
		_worker_commit_parsed_script_import.bind(proj_copy, on_complete),
		false,
		"ScriptImportCommit"
	)
	_bundle_task_ids.append(task_id)
	return task_id
## Waits for all active bundle worker tasks to finish and clears tracked task IDs.
func wait_for_bundle_tasks() -> void:
	for tid: int in _bundle_task_ids:
		WorkerThreadPool.wait_for_task_completion(tid)
	_bundle_task_ids.clear()
## Reaps completed bundle worker task IDs without blocking the main thread.
func _reap_completed_bundle_tasks() -> void:
	for i: int in range(_bundle_task_ids.size() - 1, -1, -1):
		var tid: int = _bundle_task_ids[i]
		if WorkerThreadPool.is_task_completed(tid):
			WorkerThreadPool.wait_for_task_completion(tid)
			_bundle_task_ids.remove_at(i)
## Worker task packing a cloned project dictionary and its Ref Board media into `.kgb.zip`.
func _worker_export_bundle(
	proj_copy: Dictionary, target_dir: String, target_path: String, on_complete: Callable
) -> void:
	var res: Dictionary = (
		ProjectBundleCls.export_bundle(proj_copy, target_path)
		if not target_path.is_empty()
		else ProjectBundleCls.export_project_to_dir(proj_copy, target_dir)
	)
	call_deferred(&"_finish_export_bundle_async", res, on_complete)
## Main-thread completion handler for `export_project_bundle_async`.
func _finish_export_bundle_async(res: Dictionary, on_complete: Callable) -> void:
	_reap_completed_bundle_tasks()
	_invoke_bundle_callback(res, on_complete)
## Worker task unpacking `.kgb.zip` into a staging directory or parsing `.fountain`/`.md`.
func _worker_import_project_file(
	file_path: String, staging_id: String, media_root: String, on_complete: Callable
) -> void:
	var lower: String = file_path.to_lower()
	if lower.ends_with(".kgb.zip") or lower.ends_with(".zip"):
		var imp: Dictionary = ProjectBundleCls.import_bundle(file_path, staging_id, media_root)
		if not bool(imp.get("ok", false)):
			ProjectBundleCls.delete_project_media_dir(staging_id, media_root)
		imp["staging_id"] = staging_id
		call_deferred(&"_finish_import_project_async", imp, on_complete)
		return
	var parsed: Dictionary = ScriptImporterCls.parse_file(file_path)
	parsed["staging_id"] = ""
	call_deferred(&"_finish_import_project_async", parsed, on_complete)
## Worker task running entity extraction on a cached script project without re-reading disk.
func _worker_commit_parsed_script_import(
	proj_copy: Dictionary, on_complete: Callable
) -> void:
	var proposals: Dictionary = ScriptImporterCls.extract_import_proposals(proj_copy)
	var res: Dictionary = {
		"ok": true,
		"error": "",
		"media_count": 0,
		"extraction_proposals": proposals,
		"project": proj_copy,
		"staging_id": ""
	}
	call_deferred(&"_finish_import_project_async", res, on_complete)
## Main-thread finalizer allocating project ID, renaming staging dir, saving JSON, and signaling.
func _finish_import_project_async(worker_res: Dictionary, on_complete: Callable) -> void:
	_reap_completed_bundle_tasks()
	var staging_id: String = str(worker_res.get("staging_id", ""))
	if not bool(worker_res.get("ok", false)):
		_cleanup_import_staging(staging_id)
		var err_res: Dictionary = worker_res.duplicate()
		err_res.erase("staging_id")
		_invoke_bundle_callback(err_res, on_complete)
		return
	var proj_var: Variant = worker_res.get("project")
	if not (proj_var is Dictionary) or (proj_var as Dictionary).is_empty():
		_cleanup_import_staging(staging_id)
		_invoke_bundle_callback(
			{"ok": false, "error": "Invalid imported project data", "project": {},
				"project_id": "", "media_count": 0},
			on_complete
		)
		return
	var proj: Dictionary = proj_var
	var title: String = str(proj.get("title", "")).strip_edges()
	var new_id: String = _make_unique_project_id(
		title if not title.is_empty() else "Imported Project"
	)
	if not _finalize_staged_media_dir(staging_id, new_id, proj):
		_invoke_bundle_callback(
			{"ok": false, "error": "Failed to finalize imported media", "project": {},
				"project_id": "", "media_count": 0},
			on_complete
		)
		return
	proj["id"] = new_id
	if _write_json_file(_get_project_path(new_id), proj) != OK:
		ProjectBundleCls.delete_project_media_dir(new_id, PROJECT_MEDIA_DIR)
		_cleanup_import_staging(staging_id)
		_invoke_bundle_callback(
			{"ok": false, "error": "Failed to save imported project", "project": {},
				"project_id": "", "media_count": 0},
			on_complete
		)
		return
	_project_cache[new_id] = proj.duplicate(true)
	_upsert_project_summary(new_id, proj)
	Events.project_created.emit(new_id)
	var proposals_var: Variant = worker_res.get("extraction_proposals")
	var proposals: Dictionary = proposals_var if proposals_var is Dictionary else {}
	_invoke_bundle_callback(
		{
			"ok": true,
			"error": "",
			"project_id": new_id,
			"project": proj,
			"media_count": int(worker_res.get("media_count", 0)),
			"extraction_proposals": proposals
		},
		on_complete
	)
## Atomically renames staged media into `PROJECT_MEDIA_DIR/<new_id>` and rewrites media paths.
func _finalize_staged_media_dir(staging_id: String, new_id: String, proj: Dictionary) -> bool:
	if staging_id.is_empty():
		return true
	var abs_staging: String = ProjectSettings.globalize_path(
		"%s/%s" % [PROJECT_MEDIA_DIR, staging_id]
	)
	var abs_target: String = ProjectSettings.globalize_path("%s/%s" % [PROJECT_MEDIA_DIR, new_id])
	if DirAccess.dir_exists_absolute(abs_staging):
		DirAccess.make_dir_recursive_absolute(abs_target.get_base_dir())
		if DirAccess.rename_absolute(abs_staging, abs_target) != OK:
			_cleanup_import_staging(staging_id)
			return false
	ProjectBundleCls.rewrite_project_media_paths(proj, staging_id, new_id, PROJECT_MEDIA_DIR)
	return true
## Deletes a temporary import staging directory if `staging_id` is non-empty.
func _cleanup_import_staging(staging_id: String) -> void:
	if not staging_id.is_empty():
		ProjectBundleCls.delete_project_media_dir(staging_id, PROJECT_MEDIA_DIR)
## Invokes an async bundle completion callback if it is still valid.
func _invoke_bundle_callback(res: Dictionary, on_complete: Callable) -> void:
	if on_complete.is_valid():
		on_complete.call(res)

## Sets active project ID, loads its history, persists settings, and emits `project_opened`.
func set_active_project(project_id: String) -> void:
	var safe_id: String = _sanitize_filename(project_id)
	if not active_project_id.is_empty():
		flush_project_writes(active_project_id)
	if not safe_id.is_empty():
		flush_project_writes(safe_id)
	if not safe_id.is_empty() and not FileAccess.file_exists(_get_project_path(safe_id)):
		return
	if not active_project_id.is_empty():
		Events.flush_pending_edits_requested.emit()
	history.flush()
	active_project_id = safe_id
	if not active_project_id.is_empty():
		history.load_for_project(active_project_id, load_project(active_project_id))
	save_settings()
	Events.project_opened.emit(active_project_id)
	Events.history_changed.emit(active_project_id)

## Undoes, redoes, jumps, or selectively restores history snapshots after flushing dirty edits.
func undo_project() -> bool: return _step_history("undo")
func redo_project() -> bool: return _step_history("redo")
func jump_to_history(index: int) -> bool: return _step_history("jump", index)
func restore_beat_from_history(snapshot_index: int, chapter_id: String, beat_uid: String) -> bool:
	if chapter_id.is_empty() or beat_uid.is_empty(): return false
	return _restore_from_history(snapshot_index, "beat", chapter_id, beat_uid)
func restore_chapter_from_history(snapshot_index: int, chapter_id: String) -> bool:
	if chapter_id.is_empty(): return false
	return _restore_from_history(snapshot_index, "chapter", chapter_id, "")
func restore_bible_from_history(snapshot_index: int) -> bool:
	return _restore_from_history(snapshot_index, "bible", "", "")
func restore_gdd_from_history(snapshot_index: int) -> bool:
	return _restore_from_history(snapshot_index, "gdd", "", "")
func restore_screenplay_from_history(snapshot_index: int) -> bool:
	return _restore_from_history(snapshot_index, "script", "", "")
func restore_full_from_history(snapshot_index: int) -> bool:
	return _restore_from_history(snapshot_index, "full", "", "")
func _step_history(op: String, index: int = -1) -> bool:
	if active_project_id.is_empty(): return false
	Events.flush_pending_edits_requested.emit()
	var snap: Dictionary = (
		history.undo() if op == "undo"
		else (history.redo() if op == "redo" else history.jump_to(index))
	)
	return _apply_history_snapshot(snap) if not snap.is_empty() else false
func _restore_from_history(idx: int, mode: String, ch_id: String, beat_uid: String) -> bool:
	if active_project_id.is_empty(): return false
	Events.flush_pending_edits_requested.emit()
	var active: Dictionary = {} if mode == "full" else load_project(active_project_id)
	var res: Dictionary = ScriptDiffCls.build_restore_result(
		active, history.get_snapshot_at(idx), idx, mode, ch_id, beat_uid, language
	)
	if res.is_empty(): return false
	return not save_project(
		active_project_id, res["project"] as Dictionary, str(res["label"]), "history"
	).is_empty()

## Clears earlier history entries for the active project while preserving its current state.
func clear_project_history() -> void:
	if not active_project_id.is_empty():
		history.clear_keep_current(load_project(active_project_id))
		Events.history_changed.emit(active_project_id)

## Returns localized display name for a macro framework ID (`none`, `random`, or JSON key).
func get_framework_name(fw_id: String, lang: String = "") -> String:
	var use_lang: String = language if lang.is_empty() else lang
	var clean_id: String = fw_id.to_lower().strip_edges()
	if clean_id == "none" or clean_id.is_empty():
		return Loc.t("macro_none", use_lang)
	if clean_id == "random":
		return Loc.t("macro_random", use_lang)
	var fw_var: Variant = frameworks_data.get(clean_id)
	if fw_var is Dictionary:
		var fw_dict: Dictionary = fw_var
		var ru_name: String = str(fw_dict.get("name_ru", "")).strip_edges()
		if use_lang == "ru" and not ru_name.is_empty():
			return ru_name
		var en_name: String = str(fw_dict.get("name", "")).strip_edges()
		if not en_name.is_empty():
			return en_name
	return Loc.t("macro_aristotle", use_lang) if clean_id == "aristotle" else fw_id

## Returns localized subtype entries (`{"id": String, "label": String}`) for a framework.
func get_framework_subtypes(fw_id: String, lang: String = "") -> Array[Dictionary]:
	var use_lang: String = language if lang.is_empty() else lang
	var clean_id: String = fw_id.to_lower().strip_edges()
	var out: Array[Dictionary] = []
	var fw_var: Variant = frameworks_data.get(clean_id)
	if not (fw_var is Dictionary):
		return out
	var fw_dict: Dictionary = fw_var
	if clean_id == "propp":
		return ProppParserCls.get_structural_modes(propp_data, use_lang)
	var key_map: Dictionary = {
		"campbell": "stages", "harmon": "steps", "borges": "cycles",
		"booker": "plots", "vonnegut": "shapes", "polti": "situations",
		"aristotle": "elements", "save_the_cat": "beats", "act_structures": "structures"
	}
	var arr_var: Variant = fw_dict.get(str(key_map.get(clean_id, "")))
	if not (arr_var is Array):
		return out
	var arr: Array = arr_var
	for item_var: Variant in arr:
		if not (item_var is Dictionary):
			continue
		var d: Dictionary = item_var
		var t_en: String = str(d.get("title", "")).strip_edges()
		var t_ru: String = str(d.get("title_ru", "")).strip_edges()
		var t_loc: String = t_ru if (use_lang == "ru" and not t_ru.is_empty()) else t_en
		var item_id: String = str(d.get("id", "")).strip_edges()
		if item_id.is_empty():
			item_id = t_en
		var lbl: String = t_loc
		if d.has("num"):
			lbl = "#%d %s" % [int(d.get("num", 0)), t_loc]
		elif d.has("stage"):
			lbl = "%s %d: %s" % [
				"Этап" if use_lang == "ru" else "Stage", int(d.get("stage", 0)), t_loc
			]
		elif d.has("step"):
			lbl = "%s %d: %s" % [
				"Шаг" if use_lang == "ru" else "Step", int(d.get("step", 0)), t_loc
			]
		if not lbl.is_empty():
			out.append({"id": item_id, "label": lbl})
	return out

## Timeline breakdown persistence helpers (`load`, `save`, `reset`, `list`, metadata).
func load_breakdown(video_id: String) -> Dictionary:
	_breakdown_load_count += 1
	var user_path: String = "%s/%s.json" % [BREAKDOWNS_DIR, _sanitize_filename(video_id)]
	if FileAccess.file_exists(user_path):
		_breakdown_user_disk_read_count += 1
		var user_dict: Dictionary = _load_json_dict(user_path)
		if not user_dict.is_empty():
			if user_dict.has("local_filename"):
				user_dict["local_filename"] = sanitize_video_filename(
					str(user_dict.get("local_filename", ""))
				)
			return user_dict
	var builtin_var: Variant = _builtin_breakdowns.get(video_id)
	if builtin_var is Dictionary:
		var builtin_dict: Dictionary = builtin_var
		if not builtin_dict.is_empty():
			_breakdown_builtin_deepcopy_count += 1
			return builtin_dict.duplicate(true)
	return {}
func save_breakdown(video_id: String, breakdown: Dictionary) -> String:
	var safe_id: String = _sanitize_filename(video_id)
	if safe_id.is_empty():
		return ""
	var file_path: String = "%s/%s.json" % [BREAKDOWNS_DIR, safe_id]
	var data_to_save: Dictionary = breakdown.duplicate(true)
	data_to_save["video_id"] = safe_id
	if data_to_save.has("local_filename"):
		data_to_save["local_filename"] = sanitize_video_filename(
			str(data_to_save.get("local_filename", ""))
		)
	data_to_save["updated_at"] = Time.get_datetime_string_from_system()
	if _write_json_file(file_path, data_to_save) != OK:
		return ""
	_breakdown_metadata_cache[safe_id] = {
		"mtime": FileAccess.get_modified_time(file_path),
		"title": str(data_to_save.get("title", "")),
		"title_ru": str(data_to_save.get("title_ru", ""))
	}
	return file_path
func reset_breakdown(video_id: String) -> Dictionary:
	var safe_id: String = _sanitize_filename(video_id)
	var user_path: String = "%s/%s.json" % [BREAKDOWNS_DIR, safe_id]
	if FileAccess.file_exists(user_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(user_path))
	_breakdown_metadata_cache.erase(safe_id)
	return load_breakdown(video_id)
func list_breakdowns() -> Array[String]:
	var ids: Array[String] = []
	for pair: Array in BUILTIN_BREAKDOWN_FILES:
		var vid: String = str(pair[0])
		if _builtin_breakdowns.has(vid) or FileAccess.file_exists(DATA_DIR + str(pair[1])):
			ids.append(vid)
	for custom_id: String in _list_json_basenames(BREAKDOWNS_DIR):
		if not ids.has(custom_id):
			ids.append(custom_id)
	return ids

## Returns lightweight `{video_id, title, title_ru}` metadata without deep-copying built-ins.
func get_breakdown_metadata(video_id: String) -> Dictionary:
	var safe_id: String = _sanitize_filename(video_id)
	if not safe_id.is_empty():
		var user_path: String = "%s/%s.json" % [BREAKDOWNS_DIR, safe_id]
		if FileAccess.file_exists(user_path):
			var mtime: int = FileAccess.get_modified_time(user_path)
			var cached_var: Variant = _breakdown_metadata_cache.get(safe_id)
			if cached_var is Dictionary:
				var cached: Dictionary = cached_var
				if mtime > 0 and int(cached.get("mtime", -1)) == mtime:
					return {
						"video_id": video_id,
						"title": str(cached.get("title", "")),
						"title_ru": str(cached.get("title_ru", ""))
					}
			_breakdown_user_disk_read_count += 1
			var user_dict: Dictionary = _load_json_dict(user_path)
			if not user_dict.is_empty():
				var u_title: String = str(user_dict.get("title", ""))
				var u_title_ru: String = str(user_dict.get("title_ru", ""))
				_breakdown_metadata_cache[safe_id] = {
					"mtime": mtime,
					"title": u_title,
					"title_ru": u_title_ru
				}
				return {
					"video_id": video_id,
					"title": u_title,
					"title_ru": u_title_ru
				}
			_breakdown_metadata_cache.erase(safe_id)
		else:
			_breakdown_metadata_cache.erase(safe_id)
	var builtin_var: Variant = _builtin_breakdowns.get(video_id)
	if not (builtin_var is Dictionary):
		builtin_var = _get_builtin_breakdown(video_id)
	if builtin_var is Dictionary:
		var builtin_dict: Dictionary = builtin_var
		if not builtin_dict.is_empty():
			return {
				"video_id": video_id,
				"title": str(builtin_dict.get("title", "")),
				"title_ru": str(builtin_dict.get("title_ru", ""))
			}
	return {}

## Returns lightweight breakdown metadata dicts for all breakdowns in `list_breakdowns()` order.
func list_breakdown_metadata() -> Array[Dictionary]:
	var items: Array[Dictionary] = []
	for vid: String in list_breakdowns():
		var meta: Dictionary = get_breakdown_metadata(vid)
		if meta.is_empty():
			meta = {"video_id": vid, "title": "", "title_ru": ""}
		items.append(meta)
	return items

## Exports text content with extension `ext` into `md_export_dir` (or an explicit path when opted in).
func export_text_file(
	filename: String,
	ext: String,
	content: String,
	allow_explicit_path: bool = false
) -> String:
	var clean_name: String = filename.strip_edges()
	var target_path: String = ""
	if allow_explicit_path and _is_explicit_path(clean_name):
		target_path = DataPathHelperCls.resolve_explicit_export_path(clean_name, ext)
	else:
		var export_dir: String = md_export_dir.strip_edges()
		export_dir = Tools.get_default_md_export_dir() if export_dir.is_empty() else export_dir
		target_path = DataPathHelperCls.resolve_contained_export_path(
			export_dir, filename, ext
		)
	if target_path.is_empty():
		return ""
	var file: FileAccess = FileAccess.open(target_path, FileAccess.WRITE)
	if file == null:
		return ""
	file.store_string(content)
	file.close()
	return target_path


## Exports raw binary bytes with extension `ext` into `md_export_dir` (or an explicit path when opted in).
func export_binary_file(
	filename: String,
	ext: String,
	data: PackedByteArray,
	allow_explicit_path: bool = false
) -> String:
	var clean_name: String = filename.strip_edges()
	var target_path: String = ""
	if allow_explicit_path and _is_explicit_path(clean_name):
		target_path = DataPathHelperCls.resolve_explicit_export_path(clean_name, ext)
	else:
		var export_dir: String = md_export_dir.strip_edges()
		export_dir = Tools.get_default_md_export_dir() if export_dir.is_empty() else export_dir
		target_path = DataPathHelperCls.resolve_contained_export_path(
			export_dir, filename, ext
		)
	if target_path.is_empty():
		return ""
	var file: FileAccess = FileAccess.open(target_path, FileAccess.WRITE)
	if file == null:
		return ""
	file.store_buffer(data)
	file.close()
	return target_path


## Dispatches screenplay PDF generation and binary write to `WorkerThreadPool`.
func export_screenplay_pdf_async(
	project: Dictionary,
	chapter_filter_id: String = "",
	lang: String = "",
	options: Dictionary = {},
	filename_stem: String = "",
	on_complete: Callable = Callable(),
	allow_explicit_path: bool = false
) -> int:
	_reap_completed_pdf_export_tasks()
	if project.is_empty():
		call_deferred(
			&"_invoke_pdf_export_callback",
			{"ok": false, "path": "", "error": "Empty project"},
			on_complete
		)
		return -1
	var proj_copy: Dictionary = project.duplicate(true)
	var opts_copy: Dictionary = options.duplicate(true)
	var use_lang: String = language if lang.is_empty() else lang
	var stem: String = filename_stem.strip_edges()
	if stem.is_empty():
		stem = str(proj_copy.get("title", "screenplay")).strip_edges()
	var dir_s: String = md_export_dir.strip_edges()
	var target_dir: String = Tools.get_default_md_export_dir() if dir_s.is_empty() else dir_s
	var task_ref: Dictionary = {"id": -1}
	var task_id: int = WorkerThreadPool.add_task(
		_worker_export_screenplay_pdf.bind(
			proj_copy, chapter_filter_id, use_lang, opts_copy,
			target_dir, stem, on_complete, task_ref, allow_explicit_path
		),
		false,
		"ScreenplayPdfExport"
	)
	task_ref["id"] = task_id
	_pdf_export_task_ids.append(task_id)
	return task_id


## Waits for all active PDF export worker tasks to finish and clears tracked task IDs.
func wait_for_pdf_export_tasks() -> void:
	for tid: int in _pdf_export_task_ids:
		WorkerThreadPool.wait_for_task_completion(tid)
	_pdf_export_task_ids.clear()


## Returns the number of currently tracked PDF export worker tasks.
func get_active_pdf_export_task_count() -> int:
	_reap_completed_pdf_export_tasks()
	return _pdf_export_task_ids.size()


## Reaps completed PDF export worker task IDs without blocking the main thread.
func _reap_completed_pdf_export_tasks() -> void:
	for i: int in range(_pdf_export_task_ids.size() - 1, -1, -1):
		var tid: int = _pdf_export_task_ids[i]
		if WorkerThreadPool.is_task_completed(tid):
			WorkerThreadPool.wait_for_task_completion(tid)
			_pdf_export_task_ids.remove_at(i)


## Worker task paginating screenplay, generating PDF bytes, and writing file to disk.
func _worker_export_screenplay_pdf(
	proj_copy: Dictionary,
	chapter_filter_id: String,
	use_lang: String,
	opts_copy: Dictionary,
	target_dir: String,
	stem: String,
	on_complete: Callable,
	task_ref: Dictionary,
	allow_explicit_path: bool = false
) -> void:
	var pdf_bytes: PackedByteArray = ScreenplayModelCls.export_project_pdf(
		proj_copy, chapter_filter_id, use_lang, opts_copy
	)
	if pdf_bytes.is_empty():
		call_deferred(
			&"_finish_export_screenplay_pdf_async",
			{"ok": false, "path": "", "error": "PDF generation failed"},
			on_complete,
			task_ref
		)
		return
	var target_path: String = ""
	if allow_explicit_path and _is_explicit_path(stem):
		target_path = DataPathHelperCls.resolve_explicit_export_path(stem, "pdf")
	else:
		target_path = DataPathHelperCls.resolve_contained_export_path(target_dir, stem, "pdf")
	if target_path.is_empty():
		call_deferred(
			&"_finish_export_screenplay_pdf_async",
			{"ok": false, "path": "", "error": "Invalid export path"},
			on_complete,
			task_ref
		)
		return
	var file: FileAccess = FileAccess.open(target_path, FileAccess.WRITE)
	if file == null:
		call_deferred(
			&"_finish_export_screenplay_pdf_async",
			{"ok": false, "path": "", "error": "Failed to open export file"},
			on_complete,
			task_ref
		)
		return
	file.store_buffer(pdf_bytes)
	file.close()
	call_deferred(
		&"_finish_export_screenplay_pdf_async",
		{"ok": true, "path": target_path, "error": ""},
		on_complete,
		task_ref
	)


## Main-thread completion handler for `export_screenplay_pdf_async`.
func _finish_export_screenplay_pdf_async(
	res: Dictionary,
	on_complete: Callable,
	task_ref: Dictionary
) -> void:
	_reap_completed_pdf_export_tasks()
	var tid: int = int(task_ref.get("id", -1))
	if tid >= 0:
		var idx: int = _pdf_export_task_ids.find(tid)
		if idx >= 0:
			WorkerThreadPool.wait_for_task_completion(tid)
			_pdf_export_task_ids.remove_at(idx)
	_invoke_pdf_export_callback(res, on_complete)


## Invokes an async PDF export completion callback if it is still valid.
func _invoke_pdf_export_callback(res: Dictionary, on_complete: Callable) -> void:
	if on_complete.is_valid():
		on_complete.call(res)


## Dispatches non-PDF screenplay or narrative engine export serialization and write to worker pool.
func export_screenplay_text_async(
	project: Dictionary,
	fmt: String,
	ext: String = "",
	is_engine: bool = false,
	chapter_filter_id: String = "",
	lang: String = "",
	filename_stem: String = "",
	on_complete: Callable = Callable(),
	allow_explicit_path: bool = false
) -> int:
	_reap_completed_screenplay_export_tasks()
	var use_ext: String = ext.strip_edges().to_lower()
	if use_ext.is_empty():
		use_ext = (
			NarrativeExporterCls.get_format_extension(fmt) if is_engine
			else (fmt if fmt in ["fountain", "fdx", "md", "json", "csv"] else "html")
		)
	if project.is_empty():
		call_deferred(
			&"_invoke_screenplay_task_callback",
			{"ok": false, "path": "", "ext": use_ext, "error": "Empty project"},
			on_complete
		)
		return -1
	var proj_copy: Dictionary = project.duplicate(true)
	var use_lang: String = language if lang.is_empty() else lang
	var stem: String = filename_stem.strip_edges()
	if stem.is_empty():
		stem = str(proj_copy.get("title", "screenplay")).strip_edges()
	var dir_s: String = md_export_dir.strip_edges()
	var target_dir: String = Tools.get_default_md_export_dir() if dir_s.is_empty() else dir_s
	var task_ref: Dictionary = {"id": -1}
	var task_id: int = WorkerThreadPool.add_task(
		_worker_export_screenplay_text.bind(
			proj_copy, fmt, use_ext, is_engine, chapter_filter_id, use_lang,
			target_dir, stem, on_complete, task_ref, allow_explicit_path
		),
		false,
		"ScreenplayTextExport"
	)
	task_ref["id"] = task_id
	_screenplay_export_task_ids.append(task_id)
	return task_id


## Waits for all active non-PDF screenplay export worker tasks to finish and clears tracked IDs.
func wait_for_screenplay_export_tasks() -> void:
	for tid: int in _screenplay_export_task_ids:
		WorkerThreadPool.wait_for_task_completion(tid)
	_screenplay_export_task_ids.clear()


## Returns the number of currently tracked non-PDF screenplay export worker tasks.
func get_active_screenplay_export_task_count() -> int:
	_reap_completed_screenplay_export_tasks()
	return _screenplay_export_task_ids.size()


## Reaps completed non-PDF screenplay export worker task IDs without blocking the main thread.
func _reap_completed_screenplay_export_tasks() -> void:
	for i: int in range(_screenplay_export_task_ids.size() - 1, -1, -1):
		var tid: int = _screenplay_export_task_ids[i]
		if WorkerThreadPool.is_task_completed(tid):
			WorkerThreadPool.wait_for_task_completion(tid)
			_screenplay_export_task_ids.remove_at(i)


## Worker task serializing a non-PDF screenplay/narrative format and writing it to disk.
func _worker_export_screenplay_text(
	proj_copy: Dictionary,
	fmt: String,
	ext: String,
	is_engine: bool,
	chapter_filter_id: String,
	use_lang: String,
	target_dir: String,
	stem: String,
	on_complete: Callable,
	task_ref: Dictionary,
	allow_explicit_path: bool = false
) -> void:
	var content: String = ""
	var table_content: String = ""
	var table_ext: String = ""
	var diagnostics: Dictionary = {}
	if is_engine:
		var bundle: Dictionary = NarrativeExporterCls.export_project_bundle(
			fmt, proj_copy, chapter_filter_id, use_lang, "csv"
		)
		content = str(bundle.get("script_content", ""))
		table_content = str(bundle.get("table_content", ""))
		table_ext = str(bundle.get("table_ext", "strings.csv"))
		var diag_var: Variant = bundle.get("diagnostics")
		if diag_var is Dictionary:
			diagnostics = diag_var
	else:
		match ext:
			"fountain":
				content = ScreenplayModelCls.export_project_fountain(
					proj_copy, chapter_filter_id, use_lang
				)
			"fdx":
				content = FdxCodecCls.export_project_fdx(
					proj_copy, chapter_filter_id, use_lang
				)
			"md":
				content = ScreenplayModelCls.export_project_markdown(
					proj_copy, chapter_filter_id, use_lang
				)
			"json":
				content = ScreenplayModelCls.export_project_json(
					proj_copy, chapter_filter_id, use_lang
				)
			"csv":
				content = ScreenplayModelCls.export_project_csv(
					proj_copy, chapter_filter_id, use_lang
				)
			_:
				content = ScreenplayModelCls.export_project_printable_html(
					proj_copy, chapter_filter_id, use_lang
				)
	var target_path: String = ""
	if allow_explicit_path and _is_explicit_path(stem):
		target_path = DataPathHelperCls.resolve_explicit_export_path(stem, ext)
	else:
		target_path = DataPathHelperCls.resolve_contained_export_path(target_dir, stem, ext)
	if target_path.is_empty():
		var err_payload: Dictionary = {
			"ok": false, "path": "", "table_path": "", "ext": ext, "error": "Invalid export path"
		}
		if is_engine:
			err_payload["diagnostics"] = diagnostics
		call_deferred(
			&"_finish_export_screenplay_text_async",
			err_payload,
			on_complete,
			task_ref
		)
		return
	var file: FileAccess = FileAccess.open(target_path, FileAccess.WRITE)
	if file == null:
		var open_err_payload: Dictionary = {
			"ok": false,
			"path": "",
			"table_path": "",
			"ext": ext,
			"error": "Failed to open export file"
		}
		if is_engine:
			open_err_payload["diagnostics"] = diagnostics
		call_deferred(
			&"_finish_export_screenplay_text_async",
			open_err_payload,
			on_complete,
			task_ref
		)
		return
	file.store_string(content)
	file.close()
	var table_path: String = ""
	if is_engine and not table_ext.is_empty():
		var base_stem: String = target_path
		var dot_ext: String = "." + ext
		if base_stem.to_lower().ends_with(dot_ext.to_lower()):
			base_stem = base_stem.substr(0, base_stem.length() - dot_ext.length())
		var cand_table: String = "%s.%s" % [base_stem, table_ext]
		var tfile: FileAccess = FileAccess.open(cand_table, FileAccess.WRITE)
		if tfile != null:
			tfile.store_string(table_content)
			tfile.close()
			table_path = cand_table
	var ok_payload: Dictionary = {
		"ok": true, "path": target_path, "table_path": table_path, "ext": ext, "error": ""
	}
	if is_engine:
		ok_payload["diagnostics"] = diagnostics
	call_deferred(
		&"_finish_export_screenplay_text_async",
		ok_payload,
		on_complete,
		task_ref
	)


## Main-thread completion handler for `export_screenplay_text_async`.
func _finish_export_screenplay_text_async(
	res: Dictionary,
	on_complete: Callable,
	task_ref: Dictionary
) -> void:
	_reap_completed_screenplay_export_tasks()
	var tid: int = int(task_ref.get("id", -1))
	if tid >= 0:
		var idx: int = _screenplay_export_task_ids.find(tid)
		if idx >= 0:
			WorkerThreadPool.wait_for_task_completion(tid)
			_screenplay_export_task_ids.remove_at(idx)
	_invoke_screenplay_task_callback(res, on_complete)


## Dispatches `.fdx`, `.fountain`, or engine narrative file read and parse to `WorkerThreadPool`.
func import_screenplay_async(
	path: String,
	on_complete: Callable = Callable()
) -> int:
	_reap_completed_screenplay_import_tasks()
	var clean_path: String = path.strip_edges()
	if clean_path.is_empty() or not FileAccess.file_exists(clean_path):
		call_deferred(
			&"_invoke_screenplay_task_callback",
			{"ok": false, "error_code": "file_not_found", "error": "File not found"},
			on_complete
		)
		return -1
	var ext: String = clean_path.get_extension().to_lower()
	var is_narrative: bool = NarrativeImporterCls.is_supported_path(clean_path)
	if ext != "fdx" and ext != "fountain" and not is_narrative:
		call_deferred(
			&"_invoke_screenplay_task_callback",
			{
				"ok": false,
				"error_code": "unsupported_ext",
				"ext": ext,
				"error": "Unsupported format .%s" % ext
			},
			on_complete
		)
		return -1
	var task_ref: Dictionary = {"id": -1}
	var task_id: int = WorkerThreadPool.add_task(
		_worker_import_screenplay.bind(clean_path, ext, is_narrative, on_complete, task_ref),
		false,
		"ScreenplayImport"
	)
	task_ref["id"] = task_id
	_screenplay_import_task_ids.append(task_id)
	return task_id


## Waits for all active screenplay import worker tasks to finish and clears tracked IDs.
func wait_for_screenplay_import_tasks() -> void:
	for tid: int in _screenplay_import_task_ids:
		WorkerThreadPool.wait_for_task_completion(tid)
	_screenplay_import_task_ids.clear()


## Returns the number of currently tracked screenplay import worker tasks.
func get_active_screenplay_import_task_count() -> int:
	_reap_completed_screenplay_import_tasks()
	return _screenplay_import_task_ids.size()


## Reaps completed screenplay import worker task IDs without blocking the main thread.
func _reap_completed_screenplay_import_tasks() -> void:
	for i: int in range(_screenplay_import_task_ids.size() - 1, -1, -1):
		var tid: int = _screenplay_import_task_ids[i]
		if WorkerThreadPool.is_task_completed(tid):
			WorkerThreadPool.wait_for_task_completion(tid)
			_screenplay_import_task_ids.remove_at(i)


## Worker task reading and parsing a `.fdx`, `.fountain`, or engine narrative file off the main thread.
func _worker_import_screenplay(
	clean_path: String,
	ext: String,
	is_narrative: bool,
	on_complete: Callable,
	task_ref: Dictionary
) -> void:
	var parsed: Dictionary = {}
	if is_narrative:
		parsed = NarrativeImporterCls.parse_for_screenplay(clean_path)
	else:
		var text: String = FileAccess.get_file_as_string(clean_path)
		var fallback_title: String = (
			clean_path.get_file().get_basename().replace("_", " ").strip_edges()
		)
		if ext == "fdx":
			parsed = FdxCodecCls.parse_fdx(text, fallback_title)
		else:
			parsed = ScreenplayModelCls.parse_fountain_import(text, fallback_title)
	call_deferred(&"_finish_import_screenplay_async", parsed, on_complete, task_ref)


## Main-thread completion handler for `import_screenplay_async`.
func _finish_import_screenplay_async(
	res: Dictionary,
	on_complete: Callable,
	task_ref: Dictionary
) -> void:
	_reap_completed_screenplay_import_tasks()
	var tid: int = int(task_ref.get("id", -1))
	if tid >= 0:
		var idx: int = _screenplay_import_task_ids.find(tid)
		if idx >= 0:
			WorkerThreadPool.wait_for_task_completion(tid)
			_screenplay_import_task_ids.remove_at(idx)
	_invoke_screenplay_task_callback(res, on_complete)


## Dispatches `.fountain`, `.fdx`, or `.md` preview parse (no extraction) to `WorkerThreadPool`.
func preview_script_import_async(
	path: String,
	on_complete: Callable = Callable()
) -> int:
	_reap_completed_script_preview_tasks()
	var clean_path: String = path.strip_edges()
	if clean_path.is_empty():
		var err_res: Dictionary = {"ok": false, "error": "File not found"}
		var err_box: Dictionary = {"res": err_res}
		var err_entry: Dictionary = {
			"id": -1,
			"delivered": false,
			"result_box": err_box,
			"on_complete": on_complete
		}
		_script_preview_tasks.append(err_entry)
		call_deferred(&"_finish_script_import_preview_async", err_res, on_complete, err_entry)
		return -1
	var result_box: Dictionary = {}
	var entry: Dictionary = {
		"id": -1,
		"delivered": false,
		"result_box": result_box,
		"on_complete": on_complete
	}
	var task_id: int = WorkerThreadPool.add_task(
		_worker_preview_script_import.bind(clean_path, on_complete, entry, result_box),
		false,
		"ScriptImportPreview"
	)
	entry["id"] = task_id
	_script_preview_tasks.append(entry)
	return task_id


## Waits for all active script preview tasks and delivers any pending callbacks on main thread.
func wait_for_script_preview_tasks() -> void:
	var pending: Array[Dictionary] = _script_preview_tasks.duplicate()
	_script_preview_tasks.clear()
	for entry: Dictionary in pending:
		var tid: int = int(entry.get("id", -1))
		if tid >= 0:
			WorkerThreadPool.wait_for_task_completion(tid)
			entry["id"] = -1
		if not bool(entry.get("delivered", false)):
			entry["delivered"] = true
			var rbox_var: Variant = entry.get("result_box")
			var res: Dictionary = {}
			if rbox_var is Dictionary:
				var r_var: Variant = (rbox_var as Dictionary).get("res")
				if r_var is Dictionary:
					res = r_var
			var cb_var: Variant = entry.get("on_complete")
			if cb_var is Callable:
				_invoke_screenplay_task_callback(res, cb_var as Callable)


## Returns the number of currently tracked script preview worker tasks.
func get_active_script_preview_task_count() -> int:
	_reap_completed_script_preview_tasks()
	var active: int = 0
	for entry: Dictionary in _script_preview_tasks:
		if int(entry.get("id", -1)) >= 0:
			active += 1
	return active


## Reaps completed script preview worker tasks without blocking the main thread.
func _reap_completed_script_preview_tasks() -> void:
	for i: int in range(_script_preview_tasks.size() - 1, -1, -1):
		var entry: Dictionary = _script_preview_tasks[i]
		var tid: int = int(entry.get("id", -1))
		if tid >= 0 and WorkerThreadPool.is_task_completed(tid):
			WorkerThreadPool.wait_for_task_completion(tid)
			entry["id"] = -1
		if int(entry.get("id", -1)) < 0 and bool(entry.get("delivered", false)):
			_script_preview_tasks.remove_at(i)


## Worker task parsing a script file for preview without running entity extraction.
func _worker_preview_script_import(
	clean_path: String,
	on_complete: Callable,
	entry: Dictionary,
	result_box: Dictionary
) -> void:
	var parsed: Dictionary = ScriptImporterCls.parse_file(clean_path, false)
	result_box["res"] = parsed
	call_deferred(&"_finish_script_import_preview_async", parsed, on_complete, entry)


## Main-thread completion handler for `preview_script_import_async`.
func _finish_script_import_preview_async(
	res: Dictionary,
	on_complete: Callable,
	entry: Dictionary
) -> void:
	var tid: int = int(entry.get("id", -1))
	if tid >= 0:
		WorkerThreadPool.wait_for_task_completion(tid)
		entry["id"] = -1
	var already_delivered: bool = bool(entry.get("delivered", false))
	entry["delivered"] = true
	var idx: int = _script_preview_tasks.find(entry)
	if idx >= 0:
		_script_preview_tasks.remove_at(idx)
	_reap_completed_script_preview_tasks()
	if not already_delivered:
		_invoke_screenplay_task_callback(res, on_complete)


## Invokes an async screenplay export/import completion callback if it is still valid.
func _invoke_screenplay_task_callback(res: Dictionary, on_complete: Callable) -> void:
	if on_complete.is_valid():
		on_complete.call(res)

func _is_explicit_path(path: String) -> bool:
	return ProjectSchemaCls.is_explicit_path(path)

## Exports all breakdowns as a JSONL training dataset in `user://datasets/`.
func export_breakdowns_jsonl(output_filename: String = "kgb_breakdowns.jsonl") -> Dictionary:
	var safe_name: String = _sanitize_filename(output_filename.trim_suffix(".jsonl"))
	if safe_name.is_empty():
		safe_name = "kgb_breakdowns"
	var out_path: String = "%s/%s.jsonl" % [DATASETS_DIR, safe_name]
	var file: FileAccess = FileAccess.open(out_path, FileAccess.WRITE)
	if file == null:
		return {"path": "", "global_path": "", "record_count": 0, "error": "Write failed"}
	var record_count: int = 0
	for video_id: String in list_breakdowns():
		var bd: Dictionary = load_breakdown(video_id)
		var entries_var: Variant = bd.get("entries")
		if bd.is_empty() or not (entries_var is Array):
			continue
		var entries_arr: Array = entries_var
		for item_var: Variant in entries_arr:
			if not (item_var is Dictionary):
				continue
			var entry: Dictionary = item_var
			var beat_ids: Array[int] = []
			var beat_titles: Array[String] = []
			var beats_var: Variant = entry.get("beat_ids")
			if beats_var is Array:
				var beats_arr: Array = beats_var
				for b_var: Variant in beats_arr:
					beat_ids.append(int(b_var))
					beat_titles.append(get_beat_title(int(b_var), "en"))
			file.store_line(JSON.stringify({
				"video_id": video_id, "title": str(bd.get("title", video_id)),
				"author": str(bd.get("author", "")), "url": str(bd.get("url", "")),
				"entry_id": str(entry.get("id", "")), "time_sec": int(entry.get("time_sec", 0)),
				"end_sec": int(entry.get("end_sec", 0)), "time_str": str(entry.get("time_str", "")),
				"beat_ids": beat_ids, "beat_titles": beat_titles,
				"label": str(entry.get("label", "")), "notes": str(entry.get("notes", ""))
			}))
			record_count += 1
	file.close()
	return {
		"path": out_path, "global_path": ProjectSettings.globalize_path(out_path),
		"record_count": record_count, "error": ""
	}

## Lazily parses and caches a static JSON dataset from `res://data/`.
func _get_cached_json(key: String, filename: String) -> Dictionary:
	if not _json_cache.has(key):
		_json_cache[key] = _load_json_dict(DATA_DIR + filename)
	var cached: Variant = _json_cache[key]
	return cached if cached is Dictionary else {}

## Lazily parses and caches a built-in breakdown JSON from `res://data/`.
func _get_builtin_breakdown(video_id: String) -> Dictionary:
	if _builtin_breakdowns.has(video_id):
		var cached: Variant = _builtin_breakdowns[video_id]
		return cached if cached is Dictionary else {}
	for pair: Array in BUILTIN_BREAKDOWN_FILES:
		if str(pair[0]) == video_id:
			var loaded: Dictionary = _load_json_dict(DATA_DIR + str(pair[1]))
			_builtin_breakdowns[video_id] = loaded
			return loaded
	return {}

## Loads all JSON knowledge bases from `res://data/` with graceful empty fallbacks.
func _reload_all_data() -> void:
	_json_cache.clear()
	for pair: Array in [
		["kgb_beats_data", "kgb_beats.json"], ["video_clips_manifest", "video_clips_manifest.json"],
		["propp_data", "propp_data.json"], ["frameworks_data", "frameworks.json"],
		["formalism_extract", "formalism_extract.json"], ["craft_lessons", "craft_lessons.json"],
		["book_boulevard", "book_boulevard.json"], ["video_sources", "video_sources.json"],
		["one_page_gdd_data", "one_page_gdd.json"]
	]:
		set(StringName(str(pair[0])), _get_cached_json(str(pair[0]), str(pair[1])))
	_builtin_breakdowns.clear()
	_breakdown_metadata_cache.clear()
	for pair: Array in BUILTIN_BREAKDOWN_FILES:
		var loaded: Dictionary = _get_builtin_breakdown(str(pair[0]))
		if not loaded.is_empty():
			_builtin_breakdowns[str(pair[0])] = loaded
	var ep1_var: Variant = _builtin_breakdowns.get("hl2_ep1")
	var ep2_var: Variant = _builtin_breakdowns.get("hl2_ep2")
	hl2_ep1_breakdown = ep1_var if ep1_var is Dictionary else {}
	hl2_ep2_breakdown = ep2_var if ep2_var is Dictionary else {}
	_rebuild_beat_caches()

## Rebuilds O(1) beat lookup caches and clip count caches from loaded JSON data.
func _rebuild_beat_caches() -> void:
	_all_beats_cache.clear()
	_beats_by_id.clear()
	var beats_var: Variant = kgb_beats_data.get("beats")
	if beats_var is Array:
		for item: Variant in (beats_var as Array):
			if item is Dictionary:
				var beat_dict: Dictionary = item
				_all_beats_cache.append(beat_dict)
				_beats_by_id[int(beat_dict.get("id", -1))] = beat_dict
	ScreenplayModelCls.set_beat_title_cache(_beats_by_id)
	_rebuild_backtracking_caches()
	_rebuild_clip_caches()

## Rebuilds cached custom-clip existence and per-beat clip counts without per-lookup disk I/O.
func _rebuild_clip_caches() -> void:
	_custom_clip_exists_cache.clear()
	_clip_counts_cache.clear()
	for key_var: Variant in _custom_clips.keys():
		var b_id: int = int(str(key_var))
		var c_path: String = str(_custom_clips[key_var])
		var exists: bool = not c_path.is_empty() and FileAccess.file_exists(c_path)
		_custom_clip_exists_cache[b_id] = exists
		if exists:
			_clip_counts_cache[b_id] = 1
	var clips_var: Variant = video_clips_manifest.get("clips")
	if not (clips_var is Dictionary):
		return
	for key_var: Variant in (clips_var as Dictionary).keys():
		var entry_var: Variant = (clips_var as Dictionary)[key_var]
		if not (entry_var is Dictionary):
			continue
		var entry_d: Dictionary = entry_var
		var cnt: int = 0
		var multi_var: Variant = entry_d.get("clips")
		if multi_var is Array:
			for item_var: Variant in (multi_var as Array):
				cnt += 1 if item_var is Dictionary else 0
		elif not str(entry_d.get("clip_path", "")).is_empty():
			cnt = 1
		if cnt > 0:
			var b_id: int = int(str(key_var))
			_clip_counts_cache[b_id] = int(_clip_counts_cache.get(b_id, 0)) + cnt

## Loads settings from `user://settings.cfg`, encrypted secrets, and env API keys.
func _load_settings() -> void:
	md_export_dir = Tools.get_default_md_export_dir()
	_env_api_keys.clear()
	_last_saved_secrets.clear()
	_config.clear()
	if _config.load(SETTINGS_PATH) != OK:
		provider = "offline"
		_custom_clips.clear()
		_rebuild_clip_caches()
		var init_keys: Dictionary = SecretStoreCls.load_secrets()
		_apply_resolved_api_keys(init_keys)
		language = StarterProjectLoaderCls.detect_locale_language(OS.get_locale())
		first_run_seeded = false
		quick_start_dismissed = false
		auto_check_updates = true
		save_settings()
		return
	provider = str(_config.get_value("ai", "provider", "ollama"))
	ollama_base_url = str(_config.get_value("ai", "ollama_base_url", "")).strip_edges()
	ollama_model = str(_config.get_value("ai", "ollama_model", "gemma4:e4b"))
	ollama_think = bool(_config.get_value("ai", "ollama_think", true))
	var raw_gemini: String = str(_config.get_value("ai", "gemini_model", "gemini-2.5-flash"))
	gemini_model = SecretStoreCls.migrate_legacy_gemini_model(raw_gemini)
	claude_model = str(_config.get_value("ai", "claude_model", "claude-sonnet-4-6"))
	openai_model = str(_config.get_value("ai", "openai_model", "gpt-4.1"))
	custom_base_url = str(_config.get_value("ai", "custom_base_url", "https://openrouter.ai/api/v1"))
	custom_model = str(_config.get_value("ai", "custom_model", ""))
	custom_preset_name = str(_config.get_value("ai", "custom_preset_name", "OpenRouter"))
	language = str(_config.get_value("ui", "language", "en"))
	ui_scale = snappedf(clampf(
		float(_config.get_value("ui", "ui_scale", UI_SCALE_DEFAULT)), UI_SCALE_MIN, UI_SCALE_MAX
	), 0.01)
	editor_font_size = clampi(
		int(_config.get_value("ui", "editor_font_size", EDITOR_FONT_DEFAULT)),
		EDITOR_FONT_MIN, EDITOR_FONT_MAX
	)
	glass_mode = bool(_config.get_value("ui", "glass_mode", false))
	split_view_enabled = bool(_config.get_value("ui", "split_view_enabled", false))
	split_view_ratio = snappedf(clampf(
		float(_config.get_value("ui", "split_view_ratio", SPLIT_RATIO_DEFAULT)),
		SPLIT_RATIO_MIN, SPLIT_RATIO_MAX
	), 0.01)
	active_project_id = str(_config.get_value("project", "last_project_id", ""))
	first_run_seeded = bool(_config.get_value("app", "first_run_seeded", false))
	auto_check_updates = bool(_config.get_value("app", "auto_check_updates", true))
	quick_start_dismissed = bool(_config.get_value("ui", "quick_start_dismissed", false))
	_v2_migrated = bool(_config.get_value("migration", "v2_migrated", false))
	ollama_num_ctx = clampi(
		int(_config.get_value("ai", "ollama_num_ctx", OLLAMA_NUM_CTX_DEFAULT)),
		OLLAMA_NUM_CTX_MIN, OLLAMA_NUM_CTX_MAX
	)
	var has_max_out: bool = _config.has_section_key("ai", "max_output_tokens")
	var migrated_max_out: bool = (
		not has_max_out and _config.has_section_key("ai", "claude_max_tokens")
	)
	var raw_max_out: int = (
		int(_config.get_value("ai", "max_output_tokens", MAX_OUTPUT_TOKENS_DEFAULT))
		if has_max_out
		else int(_config.get_value("ai", "claude_max_tokens", MAX_OUTPUT_TOKENS_DEFAULT))
	)
	max_output_tokens = clampi(raw_max_out, MAX_OUTPUT_TOKENS_MIN, MAX_OUTPUT_TOKENS_MAX)
	use_custom_temperature = bool(_config.get_value("ai", "use_custom_temperature", false))
	temperature = snappedf(clampf(
		float(_config.get_value("ai", "temperature", TEMPERATURE_DEFAULT)),
		TEMPERATURE_MIN, TEMPERATURE_MAX
	), 0.01)
	var saved_dir: String = str(_config.get_value("export", "md_export_dir", "")).strip_edges()
	if not saved_dir.is_empty():
		md_export_dir = saved_dir
	_custom_clips.clear()
	if _config.has_section("custom_clips"):
		for k: String in _config.get_section_keys("custom_clips"):
			var v: String = str(_config.get_value("custom_clips", k, ""))
			if not v.is_empty():
				_custom_clips[k] = v
	_rebuild_clip_caches()
	var mig: Dictionary = SecretStoreCls.load_and_migrate_legacy(_config)
	_apply_resolved_api_keys(mig["keys"] as Dictionary)
	var migrated_legacy_keys: bool = bool(mig.get("migrated", false))
	if FileAccess.file_exists(SecretStoreCls.SECRETS_PATH) and not migrated_legacy_keys:
		_last_saved_secrets = _build_disk_secrets()
	if migrated_legacy_keys or gemini_model != raw_gemini or migrated_max_out:
		save_settings()


## Returns the clamped Ollama context window size (`num_ctx`).
func get_effective_ollama_num_ctx() -> int:
	return clampi(ollama_num_ctx, OLLAMA_NUM_CTX_MIN, OLLAMA_NUM_CTX_MAX)


## Returns the clamped universal output token limit for all AI providers.
func get_effective_max_output_tokens() -> int:
	return clampi(max_output_tokens, MAX_OUTPUT_TOKENS_MIN, MAX_OUTPUT_TOKENS_MAX)


## Returns custom sampling temperature when enabled, otherwise the clamped workflow default.
func get_effective_temperature(workflow_default: float) -> float:
	var raw_val: float = temperature if use_custom_temperature else workflow_default
	return snappedf(clampf(raw_val, TEMPERATURE_MIN, TEMPERATURE_MAX), 0.01)


## Resets Ollama context window, output token limit, and temperature override to defaults.
func reset_generation_settings() -> void:
	ollama_num_ctx = OLLAMA_NUM_CTX_DEFAULT
	max_output_tokens = MAX_OUTPUT_TOKENS_DEFAULT
	use_custom_temperature = false
	temperature = TEMPERATURE_DEFAULT
	save_settings()

## Applies loaded secret keys with environment-variable precedence tracking.
func _apply_resolved_api_keys(saved_keys: Dictionary) -> void:
	for pair: Array in [
		["gemini", "gemini_api_key"], ["claude", "claude_api_key"],
		["openai", "openai_api_key"], ["custom", "custom_api_key"]
	]:
		var kp: String = str(pair[1])
		var saved_v: String = str(saved_keys.get(str(pair[0]), ""))
		set(StringName(kp), ApiKeyStoreCls.resolve_key(kp, saved_v, _env_api_keys))

## Seeds the bilingual starter project once on a clean install when no projects exist.
func _seed_starter_project_if_needed() -> void:
	if first_run_seeded:
		return
	if _list_json_basenames(PROJECTS_DIR).is_empty():
		var res: Dictionary = StarterProjectLoaderCls.reset_starter_project(
			PROJECTS_DIR, language, PROJECT_MEDIA_DIR
		)
		var sid: String = _sanitize_filename(str(res.get("id", "")))
		var proj_var: Variant = res.get("project")
		if sid.is_empty() or not (proj_var is Dictionary):
			return
		_seed_starter_history(sid, proj_var as Dictionary, language)
		active_project_id = sid
	first_run_seeded = true
	save_settings()
## Seeds two ordered history snapshots (baseline outline + V2 showcase) for the starter project.
func _seed_starter_history(project_id: String, final_project: Dictionary, lang: String) -> void:
	var clean_sid: String = _sanitize_filename(project_id)
	if clean_sid.is_empty():
		return
	var entries: Array[Dictionary] = StarterProjectLoaderCls.build_starter_history_entries(
		lang, final_project
	)
	if entries.is_empty():
		return
	history.flush()
	if active_project_id == clean_sid:
		history.seed_snapshots(clean_sid, entries)
	else:
		history.delete_for_project(clean_sid)
		var temp_history: HistoryManagerCls = HistoryManagerCls.new()
		temp_history.seed_snapshots(clean_sid, entries)
## Refreshes the starter project on language change only if the on-disk file is unmodified.
func _refresh_unmodified_starter_for_language() -> void:
	var sid: String = _sanitize_filename(StarterProjectLoaderCls.get_starter_project_id())
	if sid.is_empty():
		return
	var path: String = _get_project_path(sid)
	if not FileAccess.file_exists(path):
		return
	var existing: Dictionary = _load_json_dict(path)
	if existing.is_empty():
		return
	var matched_lang: String = StarterProjectLoaderCls.match_starter_language(existing)
	if matched_lang.is_empty() or matched_lang == language:
		return
	reset_starter_project(false)
func _ensure_user_dirs() -> void:
	for d: String in [
		SESSIONS_DIR, PROJECTS_DIR, HISTORY_DIR, PROJECT_MEDIA_DIR,
		BREAKDOWNS_DIR, CUSTOM_CLIPS_DIR, VIDEOS_DIR, DATASETS_DIR, EXPORTS_DIR
	]:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(d))
## Idempotently migrates legacy `user://sessions/*.json` into `user://projects/legacy_*.json`.
func _migrate_legacy_sessions_to_projects() -> void:
	for sess_name: String in list_sessions():
		var safe_sess: String = _sanitize_filename(sess_name)
		if safe_sess.is_empty():
			continue
		var proj_id: String = "legacy_%s" % safe_sess
		var proj_path: String = _get_project_path(proj_id)
		if FileAccess.file_exists(proj_path):
			continue
		var sess: Dictionary = load_session(sess_name)
		if sess.is_empty():
			continue
		var seq_var: Variant = sess.get("sequence")
		var seq_arr: Array = seq_var if seq_var is Array else []
		var rows: int = clampi(maxi(4, ceili(float(seq_arr.size()) / 9.0)), 4, 8)
		var act_count: int = 5 if seq_arr.size() > 3 * 3 * rows else 3
		var cells: Dictionary = Tools.sequence_to_cells(seq_arr, act_count, 3, rows)
		var lore_var: Variant = sess.get("lore")
		var lore: Dictionary = lore_var if lore_var is Dictionary else {
			"world": "", "enemies": "", "protagonist": "", "tone_constraints": "",
			"story_mission": str(sess.get("context", "")), "strict_user_lore": true
		}
		var saved_at: String = str(sess.get("saved_at", Time.get_datetime_string_from_system()))
		_write_json_file(proj_path, {
			"id": proj_id, "title": sess_name, "premise": str(lore.get("story_mission", "")),
			"created_at": saved_at, "updated_at": saved_at, "updated_ts": 0.0,
			"matrix": {"act_count": act_count, "cols_per_act": 3, "rows": rows, "cells": cells},
			"beat_bank": [], "framework_id": str(sess.get("framework_id", "none")),
			"subtype": str(sess.get("subtype", "")), "lore": lore,
			"backtracking_mods": sess.get("backtracking_mods", []),
			"prompt_text": str(sess.get("prompt_text", "")),
			"story_text": str(sess.get("story_text", ""))
		})

## One-time migration of V1 project files in `user://projects/` to V2 with `.v1.bak` backups.
func _migrate_v1_projects_to_v2() -> void:
	if _v2_migrated:
		return
	for base_id: String in _list_json_basenames(PROJECTS_DIR):
		var path: String = _get_project_path(base_id)
		var raw: Dictionary = _load_json_dict(path)
		if raw.is_empty():
			continue
		var is_v1: bool = (
			not raw.has("chapters")
			or int(raw.get("schema_version", 1)) < ProjectSchemaCls.SCHEMA_VERSION
		)
		if not is_v1:
			continue
		var bak_path: String = path + ".v1.bak"
		if not FileAccess.file_exists(bak_path):
			_write_json_file(bak_path, raw)
		_write_json_file(path, ProjectSchemaCls.normalize_project(raw))
	_v2_migrated = true
	save_settings()

## Merges a full project payload into `merged` while preserving fields owned by other split panes.
func _merge_full_project_payload(
	merged: Dictionary, payload: Dictionary, source_tab: String
) -> void:
	if source_tab == "beat_studio":
		var existing_script: Dictionary = (
			merged["script"] as Dictionary if merged.get("script") is Dictionary else {}
		)
		for key_var: Variant in payload.keys():
			merged[key_var] = payload[key_var]
		if not existing_script.is_empty():
			merged["script"] = _merge_script_for_beat_studio(existing_script, payload.get("script"))
		return
	if source_tab == "screenplay":
		_merge_screenplay_full_payload(merged, payload)
		return
	if source_tab == "ref_board":
		_merge_ref_board_full_payload(merged, payload)
		return
	for key_var: Variant in payload.keys():
		merged[key_var] = payload[key_var]


## Merges a Ref Board save by updating only per-chapter `ref_board` data on matching chapters.
func _merge_ref_board_full_payload(merged: Dictionary, payload: Dictionary) -> void:
	var incoming_by_id: Dictionary = {}
	var incoming_chs_var: Variant = payload.get("chapters")
	if incoming_chs_var is Array:
		for ch_var: Variant in incoming_chs_var:
			if ch_var is Dictionary:
				var inc_ch: Dictionary = ch_var
				var ch_id: String = str(inc_ch.get("id", ""))
				if not ch_id.is_empty():
					incoming_by_id[ch_id] = inc_ch
	var merged_chs_var: Variant = merged.get("chapters")
	if not (merged_chs_var is Array) or incoming_by_id.is_empty():
		return
	var next_chs: Array = (merged_chs_var as Array).duplicate(false)
	for i: int in range(next_chs.size()):
		var ch_var: Variant = next_chs[i]
		if not (ch_var is Dictionary):
			continue
		var ch_id: String = str((ch_var as Dictionary).get("id", ""))
		if not incoming_by_id.has(ch_id):
			continue
		var inc_ch: Dictionary = incoming_by_id[ch_id] as Dictionary
		var rb_var: Variant = inc_ch.get("ref_board")
		if rb_var is Dictionary:
			var ch_copy: Dictionary = (ch_var as Dictionary).duplicate(false)
			ch_copy["ref_board"] = ProjectSchemaCls._normalize_ref_board(rb_var)
			next_chs[i] = ch_copy
	merged["chapters"] = next_chs


## Preserves authoritative screenplay `beat_scripts` and `title_page` across Beat Studio saves.
func _merge_script_for_beat_studio(
	existing_script: Dictionary, incoming_var: Variant
) -> Dictionary:
	var result: Dictionary = existing_script.duplicate(false)
	if not (incoming_var is Dictionary):
		return result
	var incoming: Dictionary = incoming_var
	var res_bs: Dictionary = (
		(result["beat_scripts"] as Dictionary).duplicate(false)
		if result.get("beat_scripts") is Dictionary else {}
	)
	var inc_bs: Dictionary = (
		incoming["beat_scripts"] as Dictionary if incoming.get("beat_scripts") is Dictionary else {}
	)
	for k_var: Variant in inc_bs.keys():
		if not res_bs.has(k_var):
			res_bs[k_var] = inc_bs[k_var]
	result["beat_scripts"] = res_bs
	var res_lr: Dictionary = (
		result["line_registry"] as Dictionary if result.get("line_registry") is Dictionary else {}
	)
	var inc_lr: Dictionary = (
		incoming["line_registry"] as Dictionary
		if incoming.get("line_registry") is Dictionary
		else {}
	)
	for k_var: Variant in inc_lr.keys():
		if not res_lr.has(k_var):
			res_lr[k_var] = inc_lr[k_var]
	result["line_registry"] = res_lr
	var res_tp: Dictionary = (
		(result["title_page"] as Dictionary).duplicate(false)
		if result.get("title_page") is Dictionary else {}
	)
	var inc_tp: Dictionary = (
		incoming["title_page"] as Dictionary if incoming.get("title_page") is Dictionary else {}
	)
	var cur_title: String = str(res_tp.get("title", "")).strip_edges()
	var inc_title: String = str(inc_tp.get("title", "")).strip_edges()
	if cur_title in ["", "Untitled Project"] and not inc_title.is_empty():
		res_tp["title"] = inc_title
		result["title_page"] = res_tp
	return result


## Merges a Screenplay save without overwriting Beat Studio chapter treatment/bank/bible fields.
func _merge_screenplay_full_payload(merged: Dictionary, payload: Dictionary) -> void:
	var existing_chapters_by_id: Dictionary = {}
	var existing_chs_var: Variant = merged.get("chapters")
	if existing_chs_var is Array:
		for ch_var: Variant in existing_chs_var:
			if ch_var is Dictionary:
				var ch_id: String = str((ch_var as Dictionary).get("id", ""))
				if not ch_id.is_empty():
					existing_chapters_by_id[ch_id] = ch_var as Dictionary
	var existing_bible: Dictionary = (
		merged["bible"] as Dictionary if merged.get("bible") is Dictionary else {}
	)
	var existing_active_ch: String = str(merged.get("active_chapter_id", ""))
	for key_var: Variant in payload.keys():
		if str(key_var) == "active_chapter_id" and not existing_active_ch.is_empty():
			continue
		merged[key_var] = payload[key_var]
	if not existing_bible.is_empty() and merged.get("bible") is Dictionary:
		var incoming_bible: Dictionary = merged["bible"] as Dictionary
		var merged_bible: Dictionary = existing_bible.duplicate(false)
		if incoming_bible.has("entities"):
			merged_bible["entities"] = incoming_bible["entities"]
		merged["bible"] = merged_bible
	var merged_chs_var: Variant = merged.get("chapters")
	if merged_chs_var is Array and not existing_chapters_by_id.is_empty():
		var preserved_keys: Array[String] = [
			"title", "mission", "framework_id", "subtype", "craft_lens_id",
			"include_beat_examples", "backtracking_mods", "prompt_text",
			"pitch_text", "story_text", "beat_bank", "propp",
			"continuity_summary", "ref_board"
		]
		var new_chapters: Array = []
		for ch_var: Variant in merged_chs_var:
			if not (ch_var is Dictionary):
				new_chapters.append(ch_var)
				continue
			var ch_id: String = str((ch_var as Dictionary).get("id", ""))
			if not existing_chapters_by_id.has(ch_id):
				new_chapters.append(ch_var)
				continue
			var ch: Dictionary = (ch_var as Dictionary).duplicate(false)
			var prev_ch: Dictionary = existing_chapters_by_id[ch_id] as Dictionary
			for pk: String in preserved_keys:
				if prev_ch.has(pk):
					ch[pk] = prev_ch[pk]
			new_chapters.append(ch)
		merged["chapters"] = new_chapters


## Merges a legacy partial project payload into `merged`'s bible and active chapter.
func _merge_partial_project_payload(
	merged: Dictionary, payload: Dictionary, clone_incoming: bool = false
) -> void:
	for top_k: String in ["title", "premise", "active_chapter_id", "bible", "script",
			"one_page_gdd", "beat_uid_seq", "entity_uid_seq"]:
		if not payload.has(top_k):
			continue
		if top_k == "one_page_gdd":
			var fallback_title: String = str(merged.get("title", ""))
			var inc_gdd_var: Variant = payload.get("one_page_gdd")
			if inc_gdd_var is Dictionary:
				var merged_gdd: Dictionary = ProjectSchemaCls.normalize_one_page_gdd(
					merged.get("one_page_gdd"), fallback_title
				)
				var inc_gdd: Dictionary = inc_gdd_var
				for gk_var: Variant in inc_gdd.keys():
					var gk: String = str(gk_var)
					if gk == "meta" and inc_gdd.get("meta") is Dictionary:
						var merged_meta: Dictionary = (
							(merged_gdd["meta"] as Dictionary).duplicate(true)
							if merged_gdd.get("meta") is Dictionary else {}
						)
						var inc_meta: Dictionary = inc_gdd["meta"] as Dictionary
						for mk_var: Variant in inc_meta.keys():
							merged_meta[str(mk_var)] = inc_meta[mk_var]
						merged_gdd["meta"] = merged_meta
					else:
						var gval: Variant = inc_gdd[gk_var]
						if clone_incoming and (gval is Dictionary or gval is Array):
							gval = (
								(gval as Dictionary).duplicate(true)
								if gval is Dictionary else (gval as Array).duplicate(true)
							)
						merged_gdd[gk] = gval
				merged["one_page_gdd"] = ProjectSchemaCls.normalize_one_page_gdd(
					merged_gdd, fallback_title
				)
			else:
				merged["one_page_gdd"] = ProjectSchemaCls.normalize_one_page_gdd(
					inc_gdd_var, fallback_title
				)
		else:
			var val: Variant = payload[top_k]
			if clone_incoming and (val is Dictionary or val is Array):
				val = (
					(val as Dictionary).duplicate(true)
					if val is Dictionary else (val as Array).duplicate(true)
				)
			merged[top_k] = val
	var active_ch_copy: Dictionary = {}
	var chs_var: Variant = merged.get("chapters")
	if chs_var is Array and not (chs_var as Array).is_empty():
		var chs_arr: Array = (chs_var as Array).duplicate(false)
		var active_id: String = str(merged.get("active_chapter_id", ""))
		var active_idx: int = ProjectSchemaCls.find_chapter_index(merged, active_id)
		if active_idx < 0:
			active_idx = 0
		if chs_arr[active_idx] is Dictionary:
			active_ch_copy = (chs_arr[active_idx] as Dictionary).duplicate(false)
			chs_arr[active_idx] = active_ch_copy
			merged["chapters"] = chs_arr
	if not active_ch_copy.is_empty():
		for ch_k: String in ["matrix", "beat_bank", "framework_id", "subtype",
				"backtracking_mods", "prompt_text", "story_text", "mission", "ref_board"]:
			if payload.has(ch_k):
				var ch_val: Variant = payload[ch_k]
				if clone_incoming and (ch_val is Dictionary or ch_val is Array):
					ch_val = (
						(ch_val as Dictionary).duplicate(true)
						if ch_val is Dictionary else (ch_val as Array).duplicate(true)
					)
				active_ch_copy[ch_k] = ch_val
	var lore_var: Variant = payload.get("lore")
	if lore_var is Dictionary:
		var old_lore: Dictionary = lore_var
		var bible_var: Variant = merged.get("bible")
		var bible: Dictionary = (
			(bible_var as Dictionary).duplicate(false) if bible_var is Dictionary else {}
		)
		for k: String in ["world", "enemies", "protagonist", "tone_constraints"]:
			if old_lore.has(k):
				bible[k] = str(old_lore.get(k, ""))
		if old_lore.has("strict_user_lore"):
			bible["strict_user_lore"] = bool(old_lore.get("strict_user_lore", true))
		merged["bible"] = bible
		if not active_ch_copy.is_empty() and old_lore.has("story_mission"):
			active_ch_copy["mission"] = str(old_lore.get("story_mission", ""))

func _apply_history_snapshot(snap: Dictionary) -> bool:
	flush_project_writes(active_project_id)
	var normalized: Dictionary = ProjectSchemaCls.normalize_project(snap)
	normalized["id"] = active_project_id
	normalized["updated_at"] = Time.get_datetime_string_from_system()
	normalized["updated_ts"] = Time.get_unix_time_from_system()
	if _write_json_file(_get_project_path(active_project_id), normalized) != OK:
		return false
	_project_cache[active_project_id] = normalized
	_upsert_project_summary(active_project_id, normalized)
	Events.project_saved.emit(active_project_id)
	Events.project_structure_changed.emit(active_project_id, "history")
	Events.history_changed.emit(active_project_id)
	return true
## Returns full `user://projects/<id>.json` path, JSON I/O, directory listing, and sanitization.
func _get_project_path(project_id: String) -> String:
	return "%s/%s.json" % [PROJECTS_DIR, _sanitize_filename(project_id)]
func _make_unique_project_id(title: String) -> String:
	var slug: String = _sanitize_filename(title.to_lower().replace(" ", "_")).left(32)
	if slug.is_empty():
		slug = "project"
	var ts: int = int(Time.get_unix_time_from_system())
	_project_seq_counter += 1
	var candidate: String = "%s_%d_%d" % [slug, ts, _project_seq_counter]
	while FileAccess.file_exists(_get_project_path(candidate)):
		_project_seq_counter += 1
		candidate = "%s_%d_%d" % [slug, ts, _project_seq_counter]
	return candidate
## Loads/saves/lists JSON files and sanitizes filename stem.
func _load_json_dict(path: String) -> Dictionary:
	var projects_prefix: String = PROJECTS_DIR + "/"
	if path.begins_with(projects_prefix) and path.ends_with(".json"):
		var stem: String = _sanitize_filename(
			path.substr(projects_prefix.length()).trim_suffix(".json")
		)
		if not stem.is_empty() and _has_pending_project_write(stem):
			flush_project_writes(stem)
	var text: String = FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""
	var parsed: Variant = JSON.parse_string(text) if not text.is_empty() else null
	return parsed if parsed is Dictionary else {}
## Serializes a dictionary to formatted JSON on disk atomically via a temporary file.
func _write_json_file(path: String, data: Dictionary) -> Error:
	return AtomicJsonWriterCls.write_json(path, data, "\t")
## Lazily populates `_project_metadata_index` once from `PROJECTS_DIR` without deep copies.
func _ensure_project_metadata_index() -> void:
	if _project_index_loaded:
		return
	_project_metadata_index.clear()
	for base_id: String in _list_json_basenames(PROJECTS_DIR):
		var sid: String = _sanitize_filename(base_id)
		if sid.is_empty():
			continue
		var proj_ref: Dictionary = _load_project_cached_ref(sid)
		if not proj_ref.is_empty():
			_project_metadata_index[sid] = _build_project_summary(sid, proj_ref)
	_project_index_loaded = true
## Returns cached normalized project dictionary reference without deep-copying.
func _load_project_cached_ref(project_id: String) -> Dictionary:
	var sid: String = _sanitize_filename(project_id.strip_edges().trim_suffix(".json"))
	if sid.is_empty():
		return {}
	if _project_cache.has(sid):
		return _project_cache[sid] as Dictionary
	flush_project_writes(sid)
	var loaded: Dictionary = _load_json_dict(_get_project_path(sid))
	if loaded.is_empty():
		return {}
	if str(loaded.get("id", "")).is_empty():
		loaded["id"] = sid
	var norm: Dictionary = ProjectSchemaCls.normalize_project(loaded)
	_migrate_legacy_starter_media_if_needed(sid, norm)
	_project_cache[sid] = norm
	return norm


## Materializes legacy `res://assets/starter_refs/` PNGs on first load of the starter project.
func _migrate_legacy_starter_media_if_needed(sid: String, norm: Dictionary) -> void:
	var starter_sid: String = _sanitize_filename(StarterProjectLoaderCls.get_starter_project_id())
	if sid == starter_sid:
		if StarterProjectLoaderCls.materialize_starter_media(norm, PROJECT_MEDIA_DIR) > 0:
			_write_json_file(_get_project_path(sid), norm)
## Builds a flat metadata summary dictionary from a normalized project dictionary.
func _build_project_summary(project_id: String, proj: Dictionary) -> Dictionary:
	var sid: String = _sanitize_filename(project_id.strip_edges().trim_suffix(".json"))
	var active_ch: Dictionary = ProjectSchemaCls.get_active_chapter(proj)
	var chapters_var: Variant = proj.get("chapters")
	var ch_count: int = (chapters_var as Array).size() if chapters_var is Array else 1
	return {
		"id": sid,
		"title": str(proj.get("title", sid)),
		"premise": str(proj.get("premise", "")),
		"updated_at": str(proj.get("updated_at", "")),
		"updated_ts": float(proj.get("updated_ts", 0.0)),
		"framework_id": str(active_ch.get("framework_id", proj.get("framework_id", "none"))),
		"active_chapter_title": str(active_ch.get("title", "")).strip_edges(),
		"chapter_count": ch_count,
		"beat_count": ProjectSchemaCls.count_total_beats(proj)
	}
## Inserts or updates a project summary in `_project_metadata_index`.
func _upsert_project_summary(project_id: String, proj: Dictionary) -> void:
	var sid: String = _sanitize_filename(project_id.strip_edges().trim_suffix(".json"))
	if sid.is_empty() or proj.is_empty():
		return
	_project_metadata_index[sid] = _build_project_summary(sid, proj)
## Comparator sorting project dictionaries or summaries by `updated_at` then `updated_ts` descending.
func _compare_projects_desc(a: Dictionary, b: Dictionary) -> bool:
	var a_upd: String = str(a.get("updated_at", ""))
	var b_upd: String = str(b.get("updated_at", ""))
	return (
		a_upd > b_upd if a_upd != b_upd
		else float(a.get("updated_ts", 0.0)) > float(b.get("updated_ts", 0.0))
	)
func _list_json_basenames(dir_path: String) -> Array[String]:
	if dir_path == PROJECTS_DIR:
		_project_dir_scan_count += 1
	var names: Array[String] = []
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null: return names
	dir.list_dir_begin()
	var entry: String = dir.get_next()
	while not entry.is_empty():
		if not dir.current_is_dir() and entry.ends_with(".json"):
			names.append(entry.trim_suffix(".json"))
		entry = dir.get_next()
	dir.list_dir_end()
	names.sort()
	return names
func _sanitize_filename(raw_name: String) -> String:
	return DataPathHelperCls.sanitize_filename(raw_name)

## Validates that `raw_name` is a bare video filename with an allowlisted extension.
func is_valid_video_filename(raw_name: String) -> bool:
	return DataPathHelperCls.is_valid_video_filename(raw_name)

## Returns a trimmed bare video filename if valid, or `""` otherwise.
func sanitize_video_filename(raw_name: String) -> String:
	return DataPathHelperCls.sanitize_video_filename(raw_name)
