## Global event bus for decoupled communication across UI tabs, storage, and AI backends.
extends Node

## Emitted when AI generation starts in either Beat Pitch or Story mode.
@warning_ignore("unused_signal")
signal generation_started(mode: String)

## Emitted once when a reasoning model streams thinking tokens before answer text.
@warning_ignore("unused_signal")
signal thinking_started(model_name: String)

## Emitted when a streaming text token arrives from the active AI provider.
@warning_ignore("unused_signal")
signal token_received(token: String)

## Emitted when the active AI streaming response finishes cleanly.
@warning_ignore("unused_signal")
signal generation_finished(full_response: String)

## Emitted when the active AI streaming response is cancelled by the user or preempted.
@warning_ignore("unused_signal")
signal generation_cancelled

## Emitted when an AI provider stops generation because of a token limit.
@warning_ignore("unused_signal")
signal generation_truncated(provider: String, stop_reason: String, max_tokens: int)

## Emitted when an AI generation request fails or aborts due to an error.
@warning_ignore("unused_signal")
signal generation_error(error_message: String)

## Emitted when Stage 3 prompt markers are missing or malformed during prompt dispatch.
@warning_ignore("unused_signal")
signal prompt_warning(warning_message: String)

## Emitted when streaming speed or token count telemetry updates.
@warning_ignore("unused_signal")
signal stream_metrics_updated(tokens_per_sec: float, total_tokens: int)

## Emitted when connection status to the local Ollama daemon changes.
@warning_ignore("unused_signal")
signal ollama_status_changed(connected: bool, error_message: String)

## Emitted when model-aware Ollama readiness changes (0=OFFLINE, 1=NO_MODEL, 2=READY).
@warning_ignore("unused_signal")
signal ollama_readiness_changed(state: int, active_model: String)

## Emitted when installed models are loaded from the Ollama tags endpoint.
@warning_ignore("unused_signal")
signal models_loaded(models: Array[String])

## Emitted when model memory availability status changes.
@warning_ignore("unused_signal")
signal model_availability_updated(unavailable_models: Dictionary)

## Emitted when Ollama reports insufficient RAM/VRAM to load a model.
@warning_ignore("unused_signal")
signal memory_error_occurred(raw_error: String, required_gib: float, available_gib: float)

## Emitted periodically during a streaming `POST /api/pull` model download.
@warning_ignore("unused_signal")
signal model_pull_progress(model: String, status: String, pct: float)

## Emitted when a streaming `POST /api/pull` model download completes or fails.
@warning_ignore("unused_signal")
signal model_pull_finished(model: String, success: bool, error_message: String)

## Emitted to request immediate VRAM eviction (`keep_alive: 0`) of the active Ollama model.
@warning_ignore("unused_signal")
signal ollama_vram_evict_requested

## Emitted when the active AI provider or active model changes.
@warning_ignore("unused_signal")
signal provider_changed(provider: String, model: String)

## Emitted when UI/data display language toggles (`"en"` or `"ru"`).
@warning_ignore("unused_signal")
signal language_changed(lang_code: String)

## Emitted when user UI scale or script editor font size preference changes.
@warning_ignore("unused_signal")
signal ui_scale_changed(scale_factor: float)

## Emitted when translucent Glass Mode preference changes in [DataStore].
@warning_ignore("unused_signal")
signal glass_mode_changed(enabled: bool)

## Emitted when a Google AI Studio connection test completes.
@warning_ignore("unused_signal")
signal gemini_test_completed(success: bool, message: String)

## Emitted when live Gemini model list fetch completes.
@warning_ignore("unused_signal")
signal gemini_models_fetched(success: bool, models: Array[String], message: String)

## Emitted when live provider model list fetch completes (`claude`, `openai`, `custom`).
@warning_ignore("unused_signal")
signal provider_models_fetched(
	provider: String,
	success: bool,
	models: Array[String],
	message: String
)

## Emitted by Propp Lab to populate Beat Studio with a structured parsed formula payload.
@warning_ignore("unused_signal")
signal send_formula_to_studio(
	beats: Array[int],
	framework_id: String,
	formula_note: String,
	propp_payload: Dictionary
)

## Emitted by Frameworks tab to apply a macro framework and subtype in Beat Studio.
@warning_ignore("unused_signal")
signal use_framework_in_studio(framework_id: String, subtype: String)

## Emitted by Frameworks tab to apply a Formalist or Shklovsky craft lens in Beat Studio.
@warning_ignore("unused_signal")
signal use_craft_lens_in_studio(lens_id: String)

## Emitted by 55 Beats Library to append a single beat to Beat Studio.
@warning_ignore("unused_signal")
signal add_beat_to_studio(beat_id: int)

## Emitted by Beat Studio or Timeline to inspect a beat in the 55 Beats Library.
@warning_ignore("unused_signal")
signal open_beat_in_library(beat_id: int)

## Emitted by Beat Studio to open a specific beat directly in the Script editor.
@warning_ignore("unused_signal")
signal open_beat_in_script(
	project_id: String,
	chapter_id: String,
	coord_key: String,
	beat_uid: String
)

## Emitted by Script editor to focus and scroll to a specific beat cell in Beat Studio.
@warning_ignore("unused_signal")
signal focus_beat_in_studio(
	project_id: String,
	chapter_id: String,
	coord_key: String
)

## Emitted to switch the top-level tab index in [MainController].
@warning_ignore("unused_signal")
signal switch_main_tab(tab_index: int)

## Emitted when a custom clip is attached to a beat in [DataStore].
@warning_ignore("unused_signal")
signal custom_clip_attached(beat_id: int, clip_path: String)

## Emitted when a new narrative project is created in [DataStore].
@warning_ignore("unused_signal")
signal project_created(project_id: String)

## Emitted when a narrative project becomes active in [DataStore].
@warning_ignore("unused_signal")
signal project_opened(project_id: String)

## Emitted when a narrative project is saved to disk in [DataStore].
@warning_ignore("unused_signal")
signal project_saved(project_id: String)

## Emitted when a narrative project is deleted from disk in [DataStore].
@warning_ignore("unused_signal")
signal project_deleted(project_id: String)

## Emitted when a project's chapter list, Bible, matrix, script, or history changes.
@warning_ignore("unused_signal")
signal project_structure_changed(project_id: String, source_tab: String)

## Emitted when the active chapter changes within the open game project.
@warning_ignore("unused_signal")
signal active_chapter_changed(project_id: String, chapter_id: String)

## Emitted when the active project's undo/redo history stack changes.
@warning_ignore("unused_signal")
signal history_changed(project_id: String)

## Emitted before history jumps/restores so editors flush pending dirty edits first.
@warning_ignore("unused_signal")
signal flush_pending_edits_requested

## Emitted when a provider connection test completes (`ollama`, `gemini`, `claude`, etc.).
@warning_ignore("unused_signal")
signal provider_test_completed(provider: String, success: bool, message: String)

## Emitted when any tab requests opening the localized About, Help & Feedback dialog.
@warning_ignore("unused_signal")
signal open_about_dialog_requested

## Emitted when the opt-in startup update check preference changes in [DataStore].
@warning_ignore("unused_signal")
signal auto_update_setting_changed(enabled: bool)

## Emitted when an update check finishes with a structured status dictionary.
@warning_ignore("unused_signal")
signal update_check_completed(status: Dictionary)


## Disables idle frame processing because the event bus is purely signal-driven.
func _ready() -> void:
	set_process(false)
	set_physics_process(false)
