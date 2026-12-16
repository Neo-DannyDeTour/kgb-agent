## Unified AI backend facade managing Ollama and Gemini clients plus narrative prompt builders.
extends Node

## Static prompt builder for Stage 1 beat pitching and Stage 2 causal story generation.
class PromptBuilder:
	## Anti-slop and causality guidelines shared across all narrative generation prompts.
	const ANTI_SLOP_RULES: String = (
		"ANTI-SLOP & CRAFT RULES:\n"
		+ "- Use concrete, observable actions, verbs, mechanics, and spatial details.\n"
		+ "- Avoid vague clichés ('neon-lit', 'shivers down spine', 'tapestry', 'testament', "
		+ "'delve', 'symphony of chaos', 'unbeknownst', 'a stark reminder').\n"
		+ "- Ground every beat in playable interaction, visual staging, or tactile consequence."
	)

	## Builds Stage 1 system and user prompts to pitch concrete ideas for each rolled beat.
	static func build_beat_pitch_prompt(
		beats: Array[Dictionary],
		context: String,
		framework_id: String = "",
		subtype: String = "",
		backtracking_mods: Array[String] = [],
		lang: String = "en"
	) -> Dictionary:
		var target_lang: String = "Russian" if lang == "ru" else "English"
		var sys_prompt: String = (
			"You are a senior narrative & level designer using the Cinematic Gameplay Base "
			+ "(KGB 55 Beats). Write concise, actionable gameplay beat pitches in %s.\n%s"
			% [target_lang, ANTI_SLOP_RULES]
		)

		var lines: Array[String] = []
		lines.append("GAME / LEVEL CONTEXT:")
		var default_ctx: String = "General action-adventure level."
		lines.append(
			context.strip_edges() if not context.strip_edges().is_empty() else default_ctx
		)
		lines.append("")

		if not framework_id.is_empty() and framework_id.to_lower() != "none":
			var fw_line: String = "MACRO FRAMEWORK: %s" % framework_id
			if not subtype.is_empty():
				fw_line += " — Subtype/Archetype: %s" % subtype
			lines.append(fw_line)
			lines.append("")

		lines.append("ROLLED BEAT SEQUENCE TO PITCH:")
		lines.append(_format_beats_block(beats, lang))

		if not backtracking_mods.is_empty():
			lines.append("")
			lines.append("BACKTRACKING MODIFIERS (Beat #31 active — weave these in):")
			for mod_text: String in backtracking_mods:
				lines.append("- " + mod_text)

		lines.append("")
		lines.append(
			"TASK: For each numbered beat above, pitch 2 concrete, playable options showing "
			+ "what the player sees, does, and what breaks or shifts. Keep each beat crisp."
		)

		return {
			"system": sys_prompt,
			"user": "\n".join(lines)
		}

	## Builds Stage 2 prompts enforcing strict IF -> BUT -> THEREFORE causality across beats.
	static func build_story_prompt(
		beats: Array[Dictionary],
		context: String,
		framework_id: String = "",
		subtype: String = "",
		use_aristotle: bool = false,
		backtracking_mods: Array[String] = [],
		pitch_notes: String = "",
		lang: String = "en"
	) -> Dictionary:
		var target_lang: String = "Russian" if lang == "ru" else "English"
		var sys_parts: Array[String] = []
		sys_parts.append(
			"You are a master game narrative designer and screenwriter writing in %s." % target_lang
		)
		sys_parts.append(
			"STRICT CAUSALITY RULE (Stone & Parker): NEVER connect scenes with 'and then'. "
			+ "Every beat MUST connect to the next via explicit IF -> BUT -> THEREFORE causality:\n"
			+ "- IF [current beat goal/action succeeds or begins],\n"
			+ "- BUT [friction, complication, reversal, or obstacle intervenes],\n"
			+ "- THEREFORE [player/protagonist is forced into the next beat]."
		)
		var use_aristotle_fw: bool = use_aristotle or framework_id.to_lower() == "aristotle"
		if use_aristotle_fw:
			_append_framework_system_rule(sys_parts, "aristotle", subtype)
		elif not framework_id.is_empty() and framework_id.to_lower() != "none":
			_append_framework_system_rule(sys_parts, framework_id, subtype)
		sys_parts.append(ANTI_SLOP_RULES)

		var lines: Array[String] = []
		lines.append("GAME / LEVEL CONTEXT:")
		var default_ctx: String = "General action-adventure level."
		lines.append(
			context.strip_edges() if not context.strip_edges().is_empty() else default_ctx
		)
		lines.append("")

		if not framework_id.is_empty() and framework_id.to_lower() != "none":
			var fw_line: String = "MACRO FRAMEWORK: %s" % framework_id
			if not subtype.is_empty():
				fw_line += " (%s)" % subtype
			lines.append(fw_line)
			lines.append("")

		lines.append("APPROVED BEAT SEQUENCE:")
		lines.append(_format_beats_block(beats, lang))

		if not backtracking_mods.is_empty():
			lines.append("")
			lines.append("BACKTRACKING RULES APPLIED (#31):")
			for mod_text: String in backtracking_mods:
				lines.append("- " + mod_text)

		if not pitch_notes.strip_edges().is_empty():
			lines.append("")
			lines.append("STAGE 1 PITCH NOTES TO HONOR:")
			lines.append(pitch_notes.strip_edges())

		lines.append("")
		lines.append(
			"OUTPUT FORMAT:\n"
			+ "1. Write a connected playable level/story treatment covering every beat in order.\n"
			+ "2. Explicitly mark transitions with **BUT** and **THEREFORE** between beats.\n"
			+ "3. End with a concise pacing & player-agency summary."
		)

		return {
			"system": "\n\n".join(sys_parts),
			"user": "\n".join(lines)
		}

	## Assembles full V2 Stage 3 prompt with structured lore, strict-lore flag, and macro framework.
	static func assemble_full_prompt(
		beats_rows: Array[Dictionary],
		lore: Dictionary,
		framework_id: String,
		subtype: String,
		backtracking_mods: Array[String],
		lang: String
	) -> Dictionary:
		var target_lang: String = "Russian" if lang == "ru" else "English"
		var strict_lore: bool = bool(lore.get("strict_user_lore", false))
		var sys_parts: Array[String] = []
		sys_parts.append(
			"You are a master game narrative designer and screenwriter writing in %s." % target_lang
		)
		sys_parts.append(
			"STRICT CAUSALITY RULE (Stone & Parker): NEVER connect scenes with 'and then'. "
			+ "Every beat MUST connect to the next via explicit IF -> BUT -> THEREFORE causality:\n"
			+ "- IF [current beat goal/action succeeds or begins],\n"
			+ "- BUT [friction, complication, reversal, or obstacle intervenes],\n"
			+ "- THEREFORE [player/protagonist is forced into the next beat]."
		)
		_append_framework_system_rule(sys_parts, framework_id, subtype)

		if strict_lore:
			sys_parts.append(
				"STRICT USER LORE CONSTRAINT: Preserve and iterate strictly on the user's "
				+ "stated World, Enemies, Protagonist, Mission Draft, and Constraints below. "
				+ "Do NOT invent new factions, characters, or worldbuilding unless asked."
			)
		sys_parts.append(ANTI_SLOP_RULES)

		var lines: Array[String] = []
		_append_lore_section(lines, "WORLD & SETTING", str(lore.get("world", "")))
		_append_lore_section(lines, "ENEMIES & FACTIONS", str(lore.get("enemies", "")))
		_append_lore_section(lines, "PROTAGONIST & MECHANICS", str(lore.get("protagonist", "")))
		_append_lore_section(
			lines,
			"EXISTING STORY / MISSION DRAFT",
			str(lore.get("story_mission", ""))
		)
		_append_lore_section(lines, "TONE & CONSTRAINTS", str(lore.get("tone_constraints", "")))

		if not framework_id.is_empty() and framework_id.to_lower() != "none":
			var fw_line: String = "MACRO FRAMEWORK: %s" % framework_id
			if not subtype.is_empty():
				fw_line += " — %s" % subtype
			lines.append(fw_line)
			lines.append("")

		lines.append("APPROVED BEAT SEQUENCE:")
		lines.append(_format_beats_block(beats_rows, lang))

		if not backtracking_mods.is_empty():
			lines.append("")
			lines.append("BACKTRACKING RULES APPLIED (#31):")
			for mod_text: String in backtracking_mods:
				lines.append("- " + mod_text)

		lines.append("")
		lines.append(
			"OUTPUT FORMAT:\n"
			+ "1. Write a connected playable level/story treatment covering every beat in order.\n"
			+ "2. Explicitly mark transitions with **BUT** and **THEREFORE** between beats.\n"
			+ "3. End with a concise pacing & player-agency summary."
		)

		var sys_str: String = "\n\n".join(sys_parts)
		var user_str: String = "\n".join(lines)
		var combined: String = "=== SYSTEM ===\n%s\n\n=== USER ===\n%s" % [sys_str, user_str]
		return {
			"system": sys_str,
			"user": user_str,
			"combined_preview": combined
		}

	## Appends framework-specific narrative structure instructions to `sys_parts`.
	static func _append_framework_system_rule(
		sys_parts: Array[String],
		framework_id: String,
		subtype: String
	) -> void:
		var fw_lower: String = framework_id.to_lower().strip_edges()
		if fw_lower == "aristotle":
			sys_parts.append(
				"MACRO FRAMEWORK — ARISTOTLE'S 6 ELEMENTS: Structure the treatment explicitly "
				+ "around Plot (Mythos), Character (Ethos), Theme/Thought (Dianoia), "
				+ "Dialogue/Diction (Lexis), Audio/Music (Melos), and Visual Spectacle (Opsis)."
			)
		elif fw_lower == "save_the_cat":
			var stc_rule: String = (
				"MACRO FRAMEWORK — SAVE THE CAT! (15 BEATS & SNYDER RULES): Align pacing across "
				+ "Opening Image, Catalyst, Debate, Break into Two, Fun & Games, Midpoint, "
				+ "Bad Guys Close In, All Is Lost, Dark Night of the Soul, Finale, and Final "
				+ "Image. Apply Snyder craft rules (Save the Cat Moment, Pope in the Pool, "
				+ "Double Mumbo Jumbo limit, Primal Urge, Laying Pipe)."
			)
			if not subtype.is_empty():
				stc_rule += " Focus Beat/Rule: %s." % subtype
			sys_parts.append(stc_rule)
		elif fw_lower == "act_structures":
			var act_rule: String = (
				"MACRO FRAMEWORK — 3/4/5-ACT STRUCTURES: Honor clear act turns and structural "
				+ "functions (3-Act Setup/Confrontation/Resolution, 4-Act Kishotenketsu "
				+ "Ki-Sho-Ten-Ketsu contrast/twist without forced villainy, or 5-Act Freytag "
				+ "Exposition/Rising/Climax/Falling/Denouement)."
			)
			if not subtype.is_empty():
				act_rule += " Selected Structure: %s." % subtype
			sys_parts.append(act_rule)
		elif not fw_lower.is_empty() and fw_lower != "none":
			var fw_rule: String = "MACRO FRAMEWORK: Apply '%s'" % framework_id
			if not subtype.is_empty():
				fw_rule += " (Subtype: %s)" % subtype
			fw_rule += " across the beat escalation."
			sys_parts.append(fw_rule)

	## Appends a labeled lore block to `lines` when non-empty.
	static func _append_lore_section(lines: Array[String], header: String, body: String) -> void:
		var clean: String = body.strip_edges()
		if clean.is_empty():
			return
		lines.append("%s:" % header)
		lines.append(clean)
		lines.append("")

	## Formats rolled or matrix beat dictionaries into numbered lines grouped by Act if present.
	static func _format_beats_block(beats: Array[Dictionary], lang: String) -> String:
		var lines: Array[String] = []
		var current_act: int = -1
		for idx: int in range(beats.size()):
			var row: Dictionary = beats[idx]
			var act_idx: int = int(row.get("act", -1))
			if act_idx >= 0 and act_idx != current_act:
				current_act = act_idx
				if not lines.is_empty():
					lines.append("")
				lines.append("ACT %d:" % (current_act + 1))

			var custom_title: String = str(row.get("custom_title", "")).strip_edges()
			var beat_ids_var: Variant = row.get("beat_ids")
			var labels: Array[String] = []
			if beat_ids_var is Array:
				var beat_ids_arr: Array = beat_ids_var
				for b_var: Variant in beat_ids_arr:
					var b_id: int = int(b_var)
					if b_id <= 0:
						continue
					var beat_meta: Dictionary = DataStore.get_beat(b_id)
					var title: String = DataStore.get_beat_title(b_id, lang)
					var summary: String = str(
						beat_meta.get("summary_ru" if lang == "ru" else "summary_en", "")
					)
					if summary.is_empty():
						labels.append("#%d %s" % [b_id, title])
					else:
						labels.append("#%d %s (%s)" % [b_id, title, summary])

			var body_str: String = ""
			if not custom_title.is_empty() and not labels.is_empty():
				body_str = "%s [%s]" % [custom_title, " + ".join(labels)]
			elif not custom_title.is_empty():
				body_str = custom_title
			elif not labels.is_empty():
				body_str = " + ".join(labels)
			else:
				body_str = "(Custom Beat)"

			var row_line: String = "%d. %s" % [idx + 1, body_str]
			var notes: String = str(row.get("notes", "")).strip_edges()
			if not notes.is_empty():
				row_line += " | Designer Note: %s" % notes
			lines.append(row_line)
		return "\n".join(lines)


## Child client handling local Ollama communication.
var ollama: OllamaClient = OllamaClient.new()

## Child client handling Google AI Studio Gemini REST communication.
var gemini: GeminiClient = GeminiClient.new()


## Attaches Ollama and Gemini child clients and disables idle frame processing.
func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	ollama.name = "OllamaClient"
	gemini.name = "GeminiClient"
	add_child(ollama)
	add_child(gemini)


## Returns active provider identifier (`"ollama"` or `"gemini"`).
func get_active_provider() -> String:
	return DataStore.provider


## Sets active provider (`"ollama"` or `"gemini"`) in [DataStore].
func set_active_provider(provider: String) -> void:
	DataStore.set_provider(provider)


## Returns active model name for the current provider.
func get_active_model() -> String:
	return DataStore.get_active_model()


## Updates the active model for the currently selected provider.
func set_active_model(model_name: String) -> void:
	var clean_name: String = model_name.strip_edges()
	if get_active_provider() == "gemini":
		DataStore.gemini_model = clean_name
	else:
		DataStore.ollama_model = clean_name
	DataStore.save_settings()
	Events.provider_changed.emit(DataStore.provider, DataStore.get_active_model())


## Returns true if either Ollama or Gemini currently has an active generation stream.
func is_streaming() -> bool:
	return ollama.is_streaming() or gemini.is_streaming()


## Builds Stage 1 beat pitch prompts via [PromptBuilder].
func build_beat_pitch_prompt(
	beats: Array[Dictionary],
	context: String,
	framework_id: String = "",
	subtype: String = "",
	backtracking_mods: Array[String] = [],
	lang: String = ""
) -> Dictionary:
	var use_lang: String = DataStore.language if lang.is_empty() else lang
	return PromptBuilder.build_beat_pitch_prompt(
		beats,
		context,
		framework_id,
		subtype,
		backtracking_mods,
		use_lang
	)


## Builds Stage 2 IF -> BUT -> THEREFORE story prompts via [PromptBuilder].
func build_story_prompt(
	beats: Array[Dictionary],
	context: String,
	framework_id: String = "",
	subtype: String = "",
	use_aristotle: bool = false,
	backtracking_mods: Array[String] = [],
	pitch_notes: String = "",
	lang: String = ""
) -> Dictionary:
	var use_lang: String = DataStore.language if lang.is_empty() else lang
	return PromptBuilder.build_story_prompt(
		beats,
		context,
		framework_id,
		subtype,
		use_aristotle,
		backtracking_mods,
		pitch_notes,
		use_lang
	)


## Streams Stage 1 beat pitch generation using the active AI provider.
func pitch_beats(
	beats: Array[Dictionary],
	context: String,
	framework_id: String = "",
	subtype: String = "",
	backtracking_mods: Array[String] = [],
	lang: String = ""
) -> void:
	var prompts: Dictionary = build_beat_pitch_prompt(
		beats,
		context,
		framework_id,
		subtype,
		backtracking_mods,
		lang
	)
	Events.generation_started.emit("pitch")
	generate_from_prompts(
		str(prompts.get("system", "")),
		str(prompts.get("user", "")),
		0.7
	)


## Streams Stage 2 causal story generation using the active AI provider.
func generate_story(
	beats: Array[Dictionary],
	context: String,
	framework_id: String = "",
	subtype: String = "",
	use_aristotle: bool = false,
	backtracking_mods: Array[String] = [],
	pitch_notes: String = "",
	lang: String = ""
) -> void:
	var prompts: Dictionary = build_story_prompt(
		beats,
		context,
		framework_id,
		subtype,
		use_aristotle,
		backtracking_mods,
		pitch_notes,
		lang
	)
	Events.generation_started.emit("story")
	generate_from_prompts(
		str(prompts.get("system", "")),
		str(prompts.get("user", "")),
		0.75
	)


## Assembles full Stage 3 editable prompt via [PromptBuilder].
func assemble_full_prompt(
	beats_rows: Array[Dictionary],
	lore: Dictionary,
	framework_id: String = "",
	subtype: String = "",
	backtracking_mods: Array[String] = [],
	lang: String = ""
) -> Dictionary:
	var use_lang: String = DataStore.language if lang.is_empty() else lang
	return PromptBuilder.assemble_full_prompt(
		beats_rows,
		lore,
		framework_id,
		subtype,
		backtracking_mods,
		use_lang
	)


## Dispatches a user-edited Stage 3 prompt (parsing `=== SYSTEM ===` / `=== USER ===` markers).
func generate_from_edited_prompt(
	full_prompt_text: String,
	temperature: float = 0.75
) -> void:
	var raw: String = full_prompt_text.strip_edges()
	var sys_prompt: String = ""
	var user_prompt: String = raw
	var sys_marker: String = "=== SYSTEM ==="
	var user_marker: String = "=== USER ==="
	var sys_idx: int = raw.find(sys_marker)
	var user_idx: int = raw.find(user_marker)
	if sys_idx >= 0 and user_idx > sys_idx:
		sys_prompt = raw.substr(
			sys_idx + sys_marker.length(),
			user_idx - (sys_idx + sys_marker.length())
		).strip_edges()
		user_prompt = raw.substr(user_idx + user_marker.length()).strip_edges()

	Events.generation_started.emit("story")
	generate_from_prompts(sys_prompt, user_prompt, temperature)


## Dispatches raw system and user prompts to the currently active AI provider.
func generate_from_prompts(
	system_prompt: String,
	user_prompt: String,
	temperature: float = 0.7
) -> void:
	stop_generation()
	var provider: String = get_active_provider()
	if provider == "gemini":
		gemini.start_chat_stream(
			DataStore.gemini_api_key,
			DataStore.gemini_model,
			system_prompt,
			user_prompt,
			temperature
		)
	else:
		var messages: Array[Dictionary] = []
		if not system_prompt.strip_edges().is_empty():
			messages.append({"role": "system", "content": system_prompt})
		messages.append({"role": "user", "content": user_prompt})
		ollama.start_chat_stream(
			DataStore.ollama_model,
			messages,
			8192,
			temperature
		)


## Stops any active generation stream on either Ollama or Gemini.
func stop_generation() -> void:
	if ollama.is_streaming():
		ollama.stop_stream()
	if gemini.is_streaming():
		gemini.stop_stream()


## Probes local Ollama daemon connectivity and refreshes installed models.
func check_ollama_connection() -> void:
	ollama.check_connection_and_fetch_models()


## Starts streaming `POST /api/pull` for an Ollama model tag.
func pull_ollama_model(model_tag: String) -> void:
	ollama.pull_model(model_tag)


## Cancels an active Ollama model pull stream.
func cancel_ollama_pull() -> void:
	ollama.cancel_pull()


## Requests immediate Ollama VRAM eviction (`keep_alive: 0`).
func evict_ollama_vram() -> void:
	ollama.evict_active_model_from_vram()


## Tests the configured or supplied Google AI Studio API key and model.
func test_gemini_connection(api_key: String = "", model_name: String = "") -> void:
	var use_key: String = DataStore.gemini_api_key if api_key.is_empty() else api_key
	var use_model: String = DataStore.gemini_model if model_name.is_empty() else model_name
	gemini.test_connection(use_key, use_model)
