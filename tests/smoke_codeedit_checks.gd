extends RefCounted
## Smoke checks for PR #21 Fountain CodeEdit, highlighting, and completion.

const ThemeBuilderCls = preload("res://scripts/ui/theme_builder.gd")
const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")
const ScreenplayPaginatorCls = preload("res://scripts/data/screenplay_paginator.gd")
const FdxCodecCls = preload("res://scripts/data/fdx_codec.gd")
const FountainHighlighterCls = preload("res://scripts/ui/fountain_syntax_highlighter.gd")
const FountainAutocompleteCls = preload("res://scripts/ui/fountain_autocomplete_provider.gd")
const FountainSmartFormatCls = preload("res://scripts/ui/fountain_smart_format.gd")


static func _test_script_code_edit_v22(check_fn: Callable) -> void:
	_test_fountain_highlighter(check_fn)
	_test_fountain_autocomplete(check_fn)
	_test_fountain_smart_format(check_fn)
	_test_standard_transitions_unified(check_fn)
	_test_code_edit_theme(check_fn)


## Verifies distinct Fountain syntax colors for SEQ, scene, character, paren, transition, and notes.
static func _test_fountain_highlighter(check_fn: Callable) -> void:
	var hl: SyntaxHighlighter = FountainHighlighterCls.new()
	var seq_map: Dictionary = hl.call(&"highlight_line_with_context", "SEQ. 0100 - INTRO", true, false)
	var sc_map: Dictionary = hl.call(&"highlight_line_with_context", "EXT. ALLEY - NIGHT", true, false)
	var ch_map: Dictionary = hl.call(&"highlight_line_with_context", "BELLA (V.O.)", true, false)
	var pa_map: Dictionary = hl.call(&"highlight_line_with_context", "(whispering)", false, true)
	var tr_map: Dictionary = hl.call(&"highlight_line_with_context", "CUT TO:", true, false)
	var nt_map: Dictionary = hl.call(&"highlight_line_with_context", "Action [[check pace]]", true, false)
	var colors_ok: bool = (
		_span_color(seq_map, 0) == FountainHighlighterCls.COLOR_SEQ
		and _span_color(sc_map, 0) == FountainHighlighterCls.COLOR_SCENE
		and _span_color(ch_map, 0) == FountainHighlighterCls.COLOR_CHARACTER
		and _span_color(ch_map, 6) == FountainHighlighterCls.COLOR_PAREN
		and _span_color(pa_map, 0) == FountainHighlighterCls.COLOR_PAREN
		and _span_color(tr_map, 0) == FountainHighlighterCls.COLOR_TRANSITION
		and _span_color(nt_map, 7) == FountainHighlighterCls.COLOR_NOTE
	)
	check_fn.call(colors_ok, "FountainSyntaxHighlighter styles SEQ/scene/char/paren/trans/notes")


## Verifies FountainAutocompleteProvider indexing and context-aware suggestions.
static func _test_fountain_autocomplete(check_fn: Callable) -> void:
	var prov: RefCounted = FountainAutocompleteCls.new()
	var proj: Dictionary = {
		"bible": {
			"protagonist": "Bella Bittersweet - detective",
			"characters": "Josephine K, Mechanic Orlov: engineer"
		},
		"script": {
			"beat_scripts": {
				"ch_1::b1": "EXT. ROOFTOP - RAIN\n\nWARDEN\nHalt!\n\nSMASH CUT TO:"
			}
		}
	}
	prov.call(&"rebuild_index", proj)
	var chars: Array[String] = prov.call(&"get_characters")
	var locs: Array[String] = prov.call(&"get_locations")
	var times: Array[String] = prov.call(&"get_times")
	check_fn.call(
		chars.has("BELLA BITTERSWEET")
		and chars.has("JOSEPHINE K")
		and chars.has("MECHANIC ORLOV")
		and chars.has("WARDEN")
		and locs.has("ROOFTOP")
		and times.has("RAIN"),
		"FountainAutocompleteProvider indexes bible characters, protagonist, cues, locs, times"
	)
	var char_sug: Array[Dictionary] = prov.call(&"get_suggestions", PackedStringArray(["", "jo"]), 1, 2)
	var loc_sug: Array[Dictionary] = prov.call(&"get_suggestions", PackedStringArray(["EXT. RO"]), 0, 7)
	var time_sug: Array[Dictionary] = prov.call(&"get_suggestions", 
		PackedStringArray(["EXT. ROOFTOP - N"]), 0, 16
	)
	var ext_sug: Array[Dictionary] = prov.call(&"get_suggestions", 
		PackedStringArray(["", "BELLA (V)"]), 1, 8
	)
	var par_sug: Array[Dictionary] = prov.call(&"get_suggestions", 
		PackedStringArray(["BELLA", "(wh)"]), 1, 3
	)
	var tr_sug: Array[Dictionary] = prov.call(&"get_suggestions", PackedStringArray(["", ">CU"]), 1, 3)
	check_fn.call(
		_has_display(char_sug, "JOSEPHINE K")
		and _has_display(loc_sug, "ROOFTOP")
		and _has_display(time_sug, "NIGHT")
		and _has_display(ext_sug, "(V.O.)")
		and _has_display(par_sug, "(whispering)")
		and _has_display(tr_sug, "CUT TO:"),
		"FountainAutocompleteProvider returns context-aware char/loc/time/ext/paren/trans options"
	)
	check_fn.call(
		not (proj["bible"] as Dictionary).has("entities"),
		"FountainAutocompleteProvider._index_bible does not mutate legacy bible dictionary"
	)
	_test_fountain_autocomplete_paren_gating(check_fn, prov)
	_test_fountain_autocomplete_entities_and_triggers(check_fn)


## Verifies parenthesis autocomplete gating for action lines, closed parens, and chained cues.
static func _test_fountain_autocomplete_paren_gating(
	check_fn: Callable, prov: RefCounted
) -> void:
	var action_paren: Array[Dictionary] = prov.call(
		&"get_suggestions", PackedStringArray(["", "He whispers (V"]), 1, 14
	)
	var closed_ext: Array[Dictionary] = prov.call(
		&"get_suggestions", PackedStringArray(["", "AGENT (V.O.)"]), 1, 12
	)
	var closed_ext_sp: Array[Dictionary] = prov.call(
		&"get_suggestions", PackedStringArray(["", "AGENT (V.O.) "]), 1, 13
	)
	var closed_paren: Array[Dictionary] = prov.call(
		&"get_suggestions", PackedStringArray(["BELLA", "(beat)"]), 1, 6
	)
	var closed_paren_sp: Array[Dictionary] = prov.call(
		&"get_suggestions", PackedStringArray(["BELLA", "(beat) "]), 1, 7
	)
	var chained_ext: Array[Dictionary] = prov.call(
		&"get_suggestions", PackedStringArray(["", "AGENT (V.O.) ("]), 1, 14
	)
	var forced_ext: Array[Dictionary] = prov.call(
		&"get_suggestions", PackedStringArray(["", "@McCLANE (O)"]), 1, 11
	)
	check_fn.call(
		action_paren.is_empty()
		and closed_ext.is_empty()
		and closed_ext_sp.is_empty()
		and closed_paren.is_empty()
		and closed_paren_sp.is_empty()
		and _has_display(chained_ext, "(CONT'D)")
		and _has_display(chained_ext, "(V.O.)")
		and _has_display(forced_ext, "(O.S.)"),
		"FountainAutocompleteProvider gates parens on unclosed cues and allows chained extensions"
	)


## Verifies structured entities, world locs, unspaced dash, and forced `.` / `@` triggers.
static func _test_fountain_autocomplete_entities_and_triggers(check_fn: Callable) -> void:
	var prov: RefCounted = FountainAutocompleteCls.new()
	var entity_proj: Dictionary = {
		"bible": {
			"protagonist": "",
			"characters": "",
			"world": "Old Subway - underground lines\nDockyard: foggy pier",
			"entities": [
				{
					"id": "ent_1",
					"type": "character",
					"display_name": "Elena Vance",
					"aliases": ["The Courier", "Vance"]
				},
				{
					"id": "ent_2",
					"type": "location",
					"display_name": "Rooftop Observatory",
					"aliases": ["Observatory"]
				},
				{
					"id": "ent_3",
					"type": "item",
					"display_name": "Cipher Key",
					"aliases": ["Brass Key"]
				},
				{
					"id": "ent_4",
					"type": "enemy",
					"display_name": "Iron Hound",
					"aliases": ["Sentinel"]
				}
			]
		},
		"script": {
			"beat_scripts": {
				"ch_1::b1": "INT. OFFICE - STORM\n\nAction line."
			}
		}
	}
	prov.call(&"rebuild_index", entity_proj)
	var chars: Array[String] = prov.call(&"get_characters")
	var locs: Array[String] = prov.call(&"get_locations")
	check_fn.call(
		chars.has("ELENA VANCE")
		and chars.has("THE COURIER")
		and chars.has("VANCE")
		and not chars.has("CIPHER KEY")
		and not chars.has("IRON HOUND")
		and locs.has("ROOFTOP OBSERVATORY")
		and locs.has("OBSERVATORY")
		and locs.has("OLD SUBWAY")
		and locs.has("DOCKYARD")
		and not locs.has("CIPHER KEY")
		and not locs.has("IRON HOUND"),
		"FountainAutocompleteProvider indexes structured entities, aliases, and world locations"
	)
	var world_sug: Array[Dictionary] = prov.call(
		&"get_suggestions", PackedStringArray(["INT. OL"]), 0, 7
	)
	var dash_sug: Array[Dictionary] = prov.call(
		&"get_suggestions", PackedStringArray(["INT. OFFICE -"]), 0, 13
	)
	var dot_bare_sug: Array[Dictionary] = prov.call(
		&"get_suggestions", PackedStringArray(["."]), 0, 1
	)
	var dot_loc_sug: Array[Dictionary] = prov.call(
		&"get_suggestions", PackedStringArray([".RO"]), 0, 3
	)
	var dot_time_sug: Array[Dictionary] = prov.call(
		&"get_suggestions", PackedStringArray([".OFFICE -"]), 0, 9
	)
	var double_dot_sug: Array[Dictionary] = prov.call(
		&"get_suggestions", PackedStringArray([".."]), 0, 2
	)
	var ellipsis_sug: Array[Dictionary] = prov.call(
		&"get_suggestions", PackedStringArray(["..."]), 0, 3
	)
	var at_bare_sug: Array[Dictionary] = prov.call(
		&"get_suggestions", PackedStringArray(["", "@"]), 1, 1
	)
	var at_char_sug: Array[Dictionary] = prov.call(
		&"get_suggestions", PackedStringArray(["", "@EL"]), 1, 3
	)
	var at_mid_sug: Array[Dictionary] = prov.call(
		&"get_suggestions", PackedStringArray(["Action line", "@EL"]), 1, 3
	)
	check_fn.call(
		_has_display(world_sug, "OLD SUBWAY")
		and _has_display_insert(dash_sug, "DAY", " DAY")
		and _has_display_insert(dash_sug, "STORM", " STORM")
		and _has_display(dot_bare_sug, "OBSERVATORY")
		and _has_display(dot_loc_sug, "ROOFTOP OBSERVATORY")
		and _has_display_insert(dot_time_sug, "NIGHT", " NIGHT")
		and double_dot_sug.is_empty()
		and ellipsis_sug.is_empty()
		and _has_display(at_bare_sug, "THE COURIER")
		and _has_display(at_char_sug, "ELENA VANCE")
		and at_mid_sug.is_empty(),
		"FountainAutocompleteProvider handles world locs, unspaced dash, and forced . / @ triggers"
	)
	var edit: CodeEdit = CodeEdit.new()
	FountainSmartFormatCls.configure_code_edit(edit, FountainHighlighterCls.new())
	check_fn.call(
		edit.code_completion_prefixes.has("@") and edit.code_completion_prefixes.has("."),
		"FountainSmartFormat.configure_code_edit registers @ and . completion prefixes"
	)
	edit.free()


## Verifies FMT_DIALOGUE casing, FMT_SCENE EXT preservation, Shift+Tab, smart Enter, auto-upper.
static func _test_fountain_smart_format(check_fn: Callable) -> void:
	var dlg: String = FountainSmartFormatCls.format_line(
		"HOLD_FIRE AT SECTOR_7", FountainSmartFormatCls.FMT_DIALOGUE
	)
	var sc_ext: String = FountainSmartFormatCls.format_line(
		"ext. alley - night", FountainSmartFormatCls.FMT_SCENE
	)
	var sc_ie: String = FountainSmartFormatCls.format_line(
		"int./ext. car - day", FountainSmartFormatCls.FMT_SCENE
	)
	var sc_ie_short: String = FountainSmartFormatCls.format_line(
		"i/e. tunnel - dusk", FountainSmartFormatCls.FMT_SCENE
	)
	var sc_def: String = FountainSmartFormatCls.format_line(
		"bunker - day", FountainSmartFormatCls.FMT_SCENE
	)
	check_fn.call(
		dlg == "Hold_fire at sector_7"
		and sc_ext == "EXT. ALLEY - NIGHT"
		and sc_ie == "INT./EXT. CAR - DAY"
		and sc_ie_short == "I/E. TUNNEL - DUSK"
		and sc_def == "INT. BUNKER - DAY",
		"FountainSmartFormat preserves underscores in dialogue and EXT./INT./EXT./I/E. in scenes"
	)
	var rev1: int = FountainSmartFormatCls.next_cycle_stage(
		0, FountainSmartFormatCls.FMT_DIALOGUE, 0, true
	)
	var rev2: int = FountainSmartFormatCls.next_cycle_stage(
		0, FountainSmartFormatCls.FMT_ACTION, 0, true
	)
	var enter_scene: Dictionary = FountainSmartFormatCls.compute_enter_action(
		PackedStringArray(["EXT. ALLEY - NIGHT"]), 0, 18
	)
	var enter_char: Dictionary = FountainSmartFormatCls.compute_enter_action(
		PackedStringArray(["", "BELLA"]), 1, 5
	)
	var enter_paren: Dictionary = FountainSmartFormatCls.compute_enter_action(
		PackedStringArray(["BELLA", "(beat)"]), 1, 5
	)
	var enter_exit_dlg: Dictionary = FountainSmartFormatCls.compute_enter_action(
		PackedStringArray(["BELLA", "Hello.", ""]), 2, 0
	)
	var auto_up: Dictionary = FountainSmartFormatCls.auto_uppercase_scene_prefix("ext.", 4)
	check_fn.call(
		rev1 == FountainSmartFormatCls.FMT_CHARACTER
		and rev2 == FountainSmartFormatCls.FMT_SCENE
		and str(enter_scene.get("insert_text", "")) == "\n\n"
		and bool(enter_char.get("handled", false))
		and str(enter_char.get("insert_text", "")) == "\n"
		and bool(enter_paren.get("move_to_eol", false))
		and bool(enter_exit_dlg.get("handled", false))
		and bool(auto_up.get("changed", false))
		and str(auto_up.get("new_line", "")) == "EXT.",
		"Shift+Tab reverse cycling, smart Enter transitions, and live auto-uppercase work"
	)
	var enter_ext_close: Dictionary = FountainSmartFormatCls.compute_enter_action(
		PackedStringArray(["", "AGENT (V.O.)"]), 1, 11
	)
	var enter_ext_mid: Dictionary = FountainSmartFormatCls.compute_enter_action(
		PackedStringArray(["", "AGENT (V.O.)"]), 1, 8
	)
	var enter_forced_close: Dictionary = FountainSmartFormatCls.compute_enter_action(
		PackedStringArray(["", "@McCLANE (O.S.)"]), 1, 14
	)
	var enter_forced_mid: Dictionary = FountainSmartFormatCls.compute_enter_action(
		PackedStringArray(["", "@McCLANE (O.S.)"]), 1, 11
	)
	var enter_chained_close: Dictionary = FountainSmartFormatCls.compute_enter_action(
		PackedStringArray(["", "AGENT (V.O.) (CONT'D)"]), 1, 20
	)
	var enter_dual_close: Dictionary = FountainSmartFormatCls.compute_enter_action(
		PackedStringArray(["", "AGENT (V.O.) ^"]), 1, 11
	)
	var enter_action_close: Dictionary = FountainSmartFormatCls.compute_enter_action(
		PackedStringArray(["", "He looks (nervous)"]), 1, 17
	)
	check_fn.call(
		bool(enter_ext_close.get("handled", false))
		and bool(enter_ext_close.get("move_to_eol", false))
		and str(enter_ext_close.get("insert_text", "")) == "\n"
		and not bool(enter_ext_mid.get("handled", false))
		and bool(enter_forced_close.get("handled", false))
		and bool(enter_forced_close.get("move_to_eol", false))
		and str(enter_forced_close.get("insert_text", "")) == "\n"
		and not bool(enter_forced_mid.get("handled", false))
		and bool(enter_chained_close.get("handled", false))
		and bool(enter_chained_close.get("move_to_eol", false))
		and not bool(enter_dual_close.get("handled", false))
		and not bool(enter_action_close.get("handled", false)),
		"Smart Enter jumps past trailing ) on character cues without breaking mid-line or dual cues"
	)
	var fwd_blank: int = FountainSmartFormatCls.next_cycle_stage(-1, -1, 0, false, "", true, false)
	var fwd_scene: int = FountainSmartFormatCls.next_cycle_stage(
		-1, -1, 1, false, "EXT. ALLEY - NIGHT", true, false
	)
	var fwd_char: int = FountainSmartFormatCls.next_cycle_stage(
		-1, -1, 2, false, "BELLA", true, false
	)
	var fwd_dlg: int = FountainSmartFormatCls.next_cycle_stage(
		-1, -1, 3, false, "Hello.", false, true
	)
	var fwd_paren: int = FountainSmartFormatCls.next_cycle_stage(
		-1, -1, 4, false, "(beat)", false, true
	)
	var fwd_trans: int = FountainSmartFormatCls.next_cycle_stage(
		-1, -1, 5, false, "> FADE OUT.", true, false
	)
	check_fn.call(
		fwd_blank == FountainSmartFormatCls.FMT_CHARACTER
		and fwd_scene == FountainSmartFormatCls.FMT_ACTION
		and fwd_char == FountainSmartFormatCls.FMT_DIALOGUE
		and fwd_dlg == FountainSmartFormatCls.FMT_PAREN
		and fwd_paren == FountainSmartFormatCls.FMT_TRANSITION
		and fwd_trans == FountainSmartFormatCls.FMT_SCENE,
		"Forward Tab detects current Fountain element on newly focused lines"
	)
	var act_up: String = FountainSmartFormatCls.format_line(
		"BELLA", FountainSmartFormatCls.FMT_ACTION
	)
	var act_mix: String = FountainSmartFormatCls.format_line(
		"She opens the door.", FountainSmartFormatCls.FMT_ACTION
	)
	var tr_fade_out: String = FountainSmartFormatCls.format_line(
		"FADE OUT.", FountainSmartFormatCls.FMT_TRANSITION
	)
	var tr_fade_out_idem: String = FountainSmartFormatCls.format_line(
		"> FADE OUT.", FountainSmartFormatCls.FMT_TRANSITION
	)
	var tr_fade_in: String = FountainSmartFormatCls.format_line(
		"FADE IN:", FountainSmartFormatCls.FMT_TRANSITION
	)
	var tr_cut: String = FountainSmartFormatCls.format_line(
		"CUT", FountainSmartFormatCls.FMT_TRANSITION
	)
	var tr_cut_idem: String = FountainSmartFormatCls.format_line(
		"CUT TO:", FountainSmartFormatCls.FMT_TRANSITION
	)
	check_fn.call(
		act_up == "Bella"
		and act_mix == "She opens the door."
		and tr_fade_out == "> FADE OUT."
		and tr_fade_out_idem == "> FADE OUT."
		and tr_fade_in == "> FADE IN:"
		and tr_cut == "CUT TO:"
		and tr_cut_idem == "CUT TO:",
		"FMT_ACTION sentence-cases uppercase text and FMT_TRANSITION handles forced transitions"
	)
	var s_scene: String = FountainSmartFormatCls.strip_fountain_markers(".ROOFTOP")
	var s_ellipsis: String = FountainSmartFormatCls.strip_fountain_markers("...she pauses.")
	var s_dots: String = FountainSmartFormatCls.strip_fountain_markers("..hmm")
	var s_char: String = FountainSmartFormatCls.strip_fountain_markers("@McCLANE")
	var s_dual: String = FountainSmartFormatCls.strip_fountain_markers("@BELLA ^")
	var s_action: String = FountainSmartFormatCls.strip_fountain_markers("!EXPLOSION")
	var s_lyric: String = FountainSmartFormatCls.strip_fountain_markers("~La la la")
	var s_center: String = FountainSmartFormatCls.strip_fountain_markers("> THE END <")
	check_fn.call(
		s_scene == "ROOFTOP"
		and s_ellipsis == "...she pauses."
		and s_dots == "..hmm"
		and s_char == "McCLANE"
		and s_dual == "BELLA"
		and s_action == "EXPLOSION"
		and s_lyric == "La la la"
		and s_center == "THE END",
		"strip_fountain_markers strips forced Fountain 1.1 markers while preserving ellipses"
	)


## Verifies all 23 canonical transitions across model, AST, highlighter, autocomplete, PDF, and FDX.
static func _test_standard_transitions_unified(check_fn: Callable) -> void:
	var std_list: Array[String] = ScreenplayModelCls.STANDARD_TRANSITIONS
	check_fn.call(
		std_list.size() == 23 and std_list.has("INTERCUT WITH:"),
		"ScreenplayModel.STANDARD_TRANSITIONS defines all 23 canonical transitions"
	)
	var all_is_tr: bool = true
	var all_ast_ok: bool = true
	var all_hl_ok: bool = true
	var all_smart_ok: bool = true
	var hl: SyntaxHighlighter = FountainHighlighterCls.new()
	var beat_blocks: Array[String] = []
	for tr: String in std_list:
		if not ScreenplayModelCls.is_transition(tr):
			all_is_tr = false
		var ast_blank: Array[Dictionary] = ScreenplayModelCls.parse_fountain_ast(
			"%s\n\nAction follows." % tr
		)
		var ast_forced: Array[Dictionary] = ScreenplayModelCls.parse_fountain_ast(
			"> %s\nAction follows." % tr
		)
		if (
			ast_blank.is_empty()
			or str(ast_blank[0].get("type", "")) != "transition"
			or str(ast_blank[0].get("text", "")) != tr
			or ast_forced.size() < 2
			or str(ast_forced[0].get("type", "")) != "transition"
			or str(ast_forced[1].get("type", "")) != "action"
		):
			all_ast_ok = false
		var tr_map: Dictionary = hl.call(&"highlight_line_with_context", tr, true, false)
		if _span_color(tr_map, 0) != FountainHighlighterCls.COLOR_TRANSITION:
			all_hl_ok = false
		var stage: int = FountainSmartFormatCls.detect_line_stage(tr, true, false)
		var enter_res: Dictionary = FountainSmartFormatCls.compute_enter_action(
			PackedStringArray([tr]), 0, tr.length()
		)
		if (
			stage != FountainSmartFormatCls.FMT_TRANSITION
			or not bool(enter_res.get("handled", false))
			or str(enter_res.get("insert_text", "")) != "\n\n"
		):
			all_smart_ok = false
		beat_blocks.append("%s\n\nAction follows." % tr)
	var edge_ok: bool = (
		not ScreenplayModelCls.is_transition("fade out.")
		and not ScreenplayModelCls.is_transition("Fade In:")
		and not ScreenplayModelCls.is_transition("back to scene")
		and not ScreenplayModelCls.is_transition("> THE END <")
		and ScreenplayModelCls.is_transition("> CUSTOM TRANSITION")
		and FountainSmartFormatCls.format_line(
			"BACK TO SCENE", FountainSmartFormatCls.FMT_TRANSITION
		) == "> BACK TO SCENE"
		and FountainSmartFormatCls.format_line(
			"INTERCUT WITH:", FountainSmartFormatCls.FMT_TRANSITION
		) == "> INTERCUT WITH:"
	)
	check_fn.call(
		all_is_tr and edge_ok,
		"ScreenplayModel.is_transition recognizes all 23 transitions while keeping prose/centered safe"
	)
	check_fn.call(
		all_ast_ok and all_hl_ok and all_smart_ok,
		"AST, syntax highlighter, and smart format classify all 23 bare transitions consistently"
	)
	var combined_script: String = "\n\n".join(beat_blocks)
	_test_standard_transitions_downstream(check_fn, std_list, combined_script)


## Verifies autocomplete indexing, PDF pagination, and FDX export for all 23 bare transitions.
static func _test_standard_transitions_downstream(
	check_fn: Callable, std_list: Array[String], combined_script: String
) -> void:
	var prov: RefCounted = FountainAutocompleteCls.new()
	prov.call(&"rebuild_index", {
		"bible": {"protagonist": "", "characters": ""},
		"script": {"beat_scripts": {"ch_1::b1": combined_script}}
	})
	var chars: Array[String] = prov.call(&"get_characters")
	var trans: Array[String] = prov.call(&"get_transitions")
	var auto_ok: bool = true
	for tr: String in std_list:
		if not trans.has(tr) or chars.has(tr):
			auto_ok = false
	check_fn.call(
		auto_ok,
		"FountainAutocompleteProvider indexes all 23 bare transitions as transitions, not characters"
	)
	var elements: Array[Dictionary] = ScreenplayPaginatorCls.parse_fountain_elements(
		combined_script
	)
	var pag_trans: Dictionary = {}
	for el: Dictionary in elements:
		if str(el.get("type", "")) == "transition":
			pag_trans[str(el.get("text", ""))] = true
	var pag_ok: bool = true
	for tr: String in std_list:
		if not pag_trans.has(tr):
			pag_ok = false
	check_fn.call(
		pag_ok,
		"ScreenplayPaginator.parse_fountain_elements emits transition elements for all 23 transitions"
	)
	var fdx_xml: String = FdxCodecCls.export_fountain_to_fdx(combined_script)
	var fdx_ok: bool = true
	for tr: String in std_list:
		var expected_tag: String = "<Paragraph Type=\"Transition\"><Text>%s</Text></Paragraph>" % tr
		if not fdx_xml.contains(expected_tag):
			fdx_ok = false
	check_fn.call(
		fdx_ok,
		"FdxCodec.export_fountain_to_fdx exports all 23 bare transitions as Transition paragraphs"
	)


## Verifies ThemeBuilder includes CodeEdit completion popup stylebox and colors.
static func _test_code_edit_theme(check_fn: Callable) -> void:
	var theme: Theme = ThemeBuilderCls.build_dark_pro_theme()
	check_fn.call(
		theme.has_stylebox(&"completion", &"CodeEdit")
		and theme.has_color(&"completion_background_color", &"CodeEdit")
		and theme.has_color(&"completion_selected_color", &"CodeEdit")
		and theme.has_color(&"completion_existing_color", &"CodeEdit"),
		"ThemeBuilder defines CodeEdit completion popup stylebox and colors"
	)


## Helper reading a `Color` from a `SyntaxHighlighter` column span dictionary.
static func _span_color(span_map: Dictionary, col: int) -> Color:
	var entry_var: Variant = span_map.get(col)
	if entry_var is Dictionary:
		var entry: Dictionary = entry_var
		var c_var: Variant = entry.get("color")
		if c_var is Color:
			return c_var
	return Color(0, 0, 0, 0)


## Helper returning true if any completion dictionary in `items` has `display == expected`.
static func _has_display(items: Array[Dictionary], expected: String) -> bool:
	for item: Dictionary in items:
		if str(item.get("display", "")) == expected:
			return true
	return false


## Helper returning true if any completion item matches both `display` and `insert`.
static func _has_display_insert(
	items: Array[Dictionary], expected_display: String, expected_insert: String
) -> bool:
	for item: Dictionary in items:
		if (
			str(item.get("display", "")) == expected_display
			and str(item.get("insert", "")) == expected_insert
		):
			return true
	return false
