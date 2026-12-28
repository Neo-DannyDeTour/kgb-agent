## Headless integration tests for V2 starter showcase, seeded history, reset, and language sync.
extends SceneTree

const StarterProjectLoaderCls = preload("res://scripts/data/starter_project_loader.gd")
const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")
const EntityRegistryCls = preload("res://scripts/data/entity_registry.gd")
const ScriptDiffCls = preload("res://scripts/data/script_diff.gd")

var _passes: int = 0
var _failures: int = 0
var _ran: bool = false


func _process(_delta: float) -> bool:
	if _ran:
		return true
	_ran = true
	print("=== Starter V2 Showcase, Reset & History Test Suite ===")
	_run_all_tests()
	print("=== Result: %d passed, %d failed ===" % [_passes, _failures])
	quit(0 if _failures == 0 else 1)
	return true


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passes += 1
		print("[PASS] %s" % msg)
	else:
		_failures += 1
		printerr("[FAIL] %s" % msg)


func _run_all_tests() -> void:
	_test_starter_payloads_v2_parity()
	_test_game_bible_cards_panel()
	_test_fountain_autocomplete_indexing()
	_test_chapter_continuity_ui()
	_test_datastore_reset_history_and_language_sync()
	_test_ref_board_and_history_tabs()
	_test_projects_tab_reset_controls()


func _test_starter_payloads_v2_parity() -> void:
	for lang: String in ["en", "ru"]:
		var proj: Dictionary = StarterProjectLoaderCls.build_starter_project(lang)
		_check(not proj.is_empty(), "[%s] starter project builds non-empty" % lang)
		var norm: Dictionary = ProjectSchemaCls.normalize_project(proj.duplicate(true))
		_check(
			StarterProjectLoaderCls.matches_starter_language(norm, lang),
			"[%s] starter payload passes normalize_project without dropped fields" % lang
		)
		var bible: Dictionary = proj.get("bible", {}) as Dictionary
		_check(
			not str(bible.get("gameplay_mechanics", "")).strip_edges().is_empty(),
			"[%s] bible.gameplay_mechanics is populated" % lang
		)
		var ents: Array = EntityRegistryCls.get_entities(proj)
		var type_counts: Dictionary = {"character": 0, "location": 0, "item": 0, "enemy": 0}
		for ev: Variant in ents:
			if ev is Dictionary:
				var et: String = str((ev as Dictionary).get("type", ""))
				if type_counts.has(et):
					type_counts[et] = int(type_counts[et]) + 1
		_check(
			int(type_counts["character"]) >= 2
			and int(type_counts["location"]) >= 2
			and int(type_counts["item"]) >= 2
			and int(type_counts["enemy"]) >= 2,
			"[%s] bible.entities populates character/location/item/enemy (%s)" % [
				lang, str(type_counts)
			]
		)
		var arch: Dictionary = bible.get("propp_archetypes", {}) as Dictionary
		var non_empty_arch: int = 0
		for k: Variant in arch.keys():
			var v: Variant = arch[k]
			if v is Dictionary and not str((v as Dictionary).get("label", "")).is_empty():
				non_empty_arch += 1
		_check(non_empty_arch == 7, "[%s] all 7 propp_archetypes bindings populated" % lang)

		var chs: Array = proj.get("chapters", []) as Array
		_check(chs.size() == 2, "[%s] starter has 2 chapters" % lang)
		var ch1: Dictionary = chs[0] as Dictionary
		var ch2: Dictionary = chs[1] as Dictionary
		_check(
			str(ch1.get("id", "")) == "ch_1" and str(ch2.get("id", "")) == "ch_2",
			"[%s] chapter IDs are ch_1 and ch_2" % lang
		)
		_check(
			not str(ch1.get("continuity_summary", "")).strip_edges().is_empty(),
			"[%s] ch_1 continuity_summary is populated" % lang
		)
		var ch1_rb: Dictionary = ch1.get("ref_board", {}) as Dictionary
		var ch2_rb: Dictionary = ch2.get("ref_board", {}) as Dictionary
		var ch1_groups: Array = ch1_rb.get("groups", []) as Array
		var ch2_groups: Array = ch2_rb.get("groups", []) as Array
		var ch1_imgs: Array = ch1_rb.get("images", []) as Array
		var ch2_imgs: Array = ch2_rb.get("images", []) as Array
		_check(
			ch1_groups.size() == 3
			and ch2_groups.size() == 2
			and ch1_imgs.size() == 3
			and ch2_imgs.size() == 2
			and (ch1_rb.get("media_refs", []) as Array).is_empty()
			and (ch2_rb.get("media_refs", []) as Array).is_empty(),
			"[%s] both chapters have bundled ref_board images (3 & 2), matching groups, and empty media_refs" % lang
		)
		var all_refs_valid: bool = true
		var total_img_bytes: int = 0
		for pair: Array in [[ch1_imgs, ch1_groups], [ch2_imgs, ch2_groups]]:
			var imgs_arr: Array = pair[0] as Array
			var grps_arr: Array = pair[1] as Array
			var img_ids: Dictionary = {}
			for iv: Variant in imgs_arr:
				if not (iv is Dictionary):
					all_refs_valid = false
					continue
				var idict: Dictionary = iv as Dictionary
				var iid: String = str(idict.get("id", ""))
				var ipath: String = str(idict.get("path", ""))
				var ilbl: String = str(idict.get("label", "")).strip_edges()
				img_ids[iid] = true
				if (
					iid.is_empty()
					or not ipath.begins_with("res://assets/starter_refs/")
					or not ipath.to_lower().ends_with(".png")
					or not FileAccess.file_exists(ipath)
					or ilbl.is_empty()
				):
					all_refs_valid = false
				else:
					var fbytes: PackedByteArray = FileAccess.get_file_as_bytes(ipath)
					if fbytes.is_empty() or fbytes.size() >= 51200:
						all_refs_valid = false
					total_img_bytes += fbytes.size()
			for gv: Variant in grps_arr:
				if not (gv is Dictionary):
					all_refs_valid = false
					continue
				var gdict: Dictionary = gv as Dictionary
				var mids: Array = gdict.get("member_ids", []) as Array
				if mids.is_empty():
					all_refs_valid = false
				for mv: Variant in mids:
					if not img_ids.has(str(mv)):
						all_refs_valid = false
		_check(
			all_refs_valid and total_img_bytes > 0 and total_img_bytes < 256000,
			"[%s] bundled starter ref PNGs exist under res:// (<50KB each, total %d bytes) and match group member_ids" % [
				lang, total_img_bytes
			]
		)
		var ch1_cells: Dictionary = (ch1.get("matrix", {}) as Dictionary).get("cells", {}) as Dictionary
		var ch2_cells: Dictionary = (ch2.get("matrix", {}) as Dictionary).get("cells", {}) as Dictionary
		var has_tags: bool = false
		var has_cross_link: bool = false
		for cv: Variant in ch1_cells.values():
			if cv is Dictionary:
				var cd: Dictionary = cv
				var etags: Dictionary = cd.get("entity_tags", {}) as Dictionary
				if not (etags.get("character_ids", []) as Array).is_empty():
					has_tags = true
				for lv: Variant in (cd.get("links", []) as Array):
					if lv is Dictionary and str((lv as Dictionary).get("target", "")).begins_with("ch_2::"):
						has_cross_link = true
		_check(has_tags, "[%s] starter beats have populated entity_tags" % lang)
		_check(has_cross_link, "[%s] ch_1 has cross-chapter link to ch_2" % lang)
		_check(ch2_cells.size() >= 4, "[%s] ch_2 has at least 4 beats" % lang)
		var bs: Dictionary = (proj.get("script", {}) as Dictionary).get("beat_scripts", {}) as Dictionary
		_check(
			bs.has("ch_1::b_1") and bs.has("ch_1::b_6")
			and bs.has("ch_2::b_7") and bs.has("ch_2::b_10"),
			"[%s] script.beat_scripts covers ch_1 and ch_2 beats" % lang
		)


func _test_game_bible_cards_panel() -> void:
	var proj: Dictionary = StarterProjectLoaderCls.build_starter_project("en")
	var panel_cls: GDScript = ResourceLoader.load(
		"res://scripts/ui/game_bible_cards_panel.gd"
	) as GDScript
	var panel: VBoxContainer = panel_cls.new() as VBoxContainer
	root.add_child(panel)
	panel.call(&"set_project", proj)
	var all_populated: bool = true
	for etype: String in ["character", "location", "item", "enemy"]:
		var cards_count: int = int(panel.call(&"get_section_cards_count", etype))
		if cards_count < 2:
			all_populated = false
	_check(
		all_populated,
		"GameBibleCardsPanel renders Characters, Locations, Items, and Enemies without migration"
	)
	root.remove_child(panel)
	panel.free()


func _test_fountain_autocomplete_indexing() -> void:
	var proj: Dictionary = StarterProjectLoaderCls.build_starter_project("en")
	var provider_cls: GDScript = ResourceLoader.load(
		"res://scripts/ui/fountain_autocomplete_provider.gd"
	) as GDScript
	var provider: RefCounted = provider_cls.new() as RefCounted
	provider.call(&"rebuild_index", proj)
	var chars: Array = provider.get(&"_characters") as Array
	var locs: Array = provider.get(&"_locations") as Array
	_check(
		chars.has("MIRA VANCE") and chars.has("DISPATCHER ORLOV"),
		"FountainAutocompleteProvider indexes structured starter characters"
	)
	_check(
		locs.has("SIGNAL TOWER 09 PIER")
		and locs.has("SWITCHGEAR GALLERY")
		and locs.has("SUBMERGED CAUSEWAY"),
		"FountainAutocompleteProvider indexes structured starter locations"
	)


func _test_chapter_continuity_ui() -> void:
	var proj: Dictionary = StarterProjectLoaderCls.build_starter_project("en")
	var cc_cls: GDScript = ResourceLoader.load(
		"res://scripts/ui/chapter_continuity_ui.gd"
	) as GDScript
	var host: VBoxContainer = VBoxContainer.new()
	root.add_child(host)
	var noop: Callable = func() -> void: pass
	var refs: Dictionary = cc_cls.call(
		&"build_stage2_continuity_ui", host, noop, noop
	) as Dictionary
	var chs: Array = proj.get("chapters", []) as Array
	cc_cls.call(&"refresh_from_project", refs, proj, chs[1] as Dictionary, "en")
	var panel: Control = refs.get("panel") as Control
	var prior_box: Control = refs.get("prior_box") as Control
	var prior_preview: Label = refs.get("prior_preview") as Label
	_check(panel != null and panel.visible, "ChapterContinuityUI panel is visible for starter")
	_check(
		prior_box != null and prior_box.visible
		and prior_preview != null and prior_preview.text.contains("Tower 09"),
		"ChapterContinuityUI displays Chapter 1 recap when Chapter 2 is selected"
	)
	root.remove_child(host)
	host.free()


func _test_datastore_reset_history_and_language_sync() -> void:
	var ds: Node = root.get_node_or_null(^"/root/DataStore")
	_check(ds != null, "DataStore autoload is available")
	if ds == null:
		return
	var orig_lang: String = str(ds.get(&"language"))
	ds.call(&"set_language", "en")
	var sid: String = str(ds.call(&"reset_starter_project", true))
	_check(
		sid == StarterProjectLoaderCls.get_starter_project_id(),
		"reset_starter_project returns starter ID"
	)

	var hm: RefCounted = ds.get(&"history") as RefCounted
	var entries: Array = hm.call(&"get_entries_meta") as Array
	_check(entries.size() == 2, "reset_starter_project seeds 2 history snapshots")
	_check(bool(hm.call(&"can_undo")), "HistoryManager.can_undo() is true after starter reset")
	var snap0: Dictionary = hm.call(&"get_snapshot_at", 0) as Dictionary
	var snap1: Dictionary = hm.call(&"get_snapshot_at", 1) as Dictionary
	var diff: Dictionary = ScriptDiffCls.diff_projects(snap0, snap1)
	_check(
		int(diff.get("total_change_count", 0)) > 0,
		"Seeded starter history snapshots have a non-empty diff (%d changes)" % int(
			diff.get("total_change_count", 0)
		)
	)

	# Switch language on unmodified starter -> should auto-refresh to RU + RU history
	ds.call(&"set_language", "ru")
	var ru_proj: Dictionary = ds.call(&"load_project", sid) as Dictionary
	_check(
		str(ru_proj.get("title", "")).contains("Сигнальная башня"),
		"set_language('ru') auto-refreshes unmodified starter project to Russian"
	)
	var ru_entries: Array = hm.call(&"get_entries_meta") as Array
	var ru_lbl0: String = (
		str((ru_entries[0] as Dictionary).get("label", "")) if not ru_entries.is_empty() else ""
	)
	_check(
		ru_entries.size() == 2 and ru_lbl0.contains("Глава 1"),
		"set_language('ru') re-seeds localized Russian starter history"
	)

	# Edit the starter project, then switch back to EN -> must preserve user edits!
	ru_proj["title"] = "My Custom Edited Tower"
	ds.call(&"save_project", sid, ru_proj, "User Edit", "test")
	ds.call(&"set_language", "en")
	var after_lang_proj: Dictionary = ds.call(&"load_project", sid) as Dictionary
	_check(
		str(after_lang_proj.get("title", "")) == "My Custom Edited Tower",
		"set_language('en') preserves user-edited starter project without overwriting"
	)

	# Explicit reset restores clean EN starter and 2 snapshots
	ds.call(&"reset_starter_project", true)
	var clean_en: Dictionary = ds.call(&"load_project", sid) as Dictionary
	_check(
		str(clean_en.get("title", "")).contains("Signal Tower 09")
		and (hm.call(&"get_entries_meta") as Array).size() == 2,
		"Explicit reset_starter_project restores clean EN starter and 2 history snapshots"
	)
	if str(ds.get(&"language")) != orig_lang:
		ds.call(&"set_language", orig_lang)


func _test_ref_board_and_history_tabs() -> void:
	var ds: Node = root.get_node_or_null(^"/root/DataStore")
	if ds == null:
		return
	ds.call(&"set_language", "en")
	ds.call(&"reset_starter_project", true)

	# RefBoardTab single-chapter and Mega-Board views
	var rb_res: Resource = ResourceLoader.load("res://scenes/tabs/ref_board_tab.tscn")
	if rb_res is PackedScene:
		var rb_tab: Control = (rb_res as PackedScene).instantiate() as Control
		root.add_child(rb_tab)
		rb_tab.call(&"_load_active_project")
		var empty_hint: Label = rb_tab.get(&"_empty_hint") as Label
		var groups_single: Dictionary = rb_tab.get(&"_groups_by_key") as Dictionary
		var cards_single: Dictionary = rb_tab.get(&"_cards_by_key") as Dictionary
		_check(
			empty_hint != null and not empty_hint.visible
			and groups_single.size() == 3 and cards_single.size() == 3,
			"RefBoardTab hides _empty_hint and renders 3 starter groups + 3 cards in single-chapter view"
		)
		rb_tab.set(&"_all_chapters_mode", true)
		rb_tab.call(&"_rebuild_canvas", true)
		var groups_mega: Dictionary = rb_tab.get(&"_groups_by_key") as Dictionary
		var cards_mega: Dictionary = rb_tab.get(&"_cards_by_key") as Dictionary
		var mega_frames: Dictionary = rb_tab.get(&"_mega_frames") as Dictionary
		_check(
			not empty_hint.visible and groups_mega.size() == 5
			and cards_mega.size() == 5 and mega_frames.size() == 2,
			"RefBoardTab renders 2 chapter frames, 5 starter groups, and 5 cards in Mega-Board view"
		)
		# Verify chapters with groups but zero images still show non-blocking _empty_hint
		rb_tab.set(&"_all_chapters_mode", false)
		var group_only_proj: Dictionary = ProjectSchemaCls.create_game_project(
			"__group_only_hint_check", "Group Only", "Chapter 1", 3, 3, 4, "",
			"action_adventure_slice", "en"
		)
		rb_tab.set(&"_project", group_only_proj)
		rb_tab.call(&"_rebuild_canvas", true)
		var grp_only_groups: Dictionary = rb_tab.get(&"_groups_by_key") as Dictionary
		var grp_only_cards: Dictionary = rb_tab.get(&"_cards_by_key") as Dictionary
		_check(
			grp_only_groups.size() == 2 and grp_only_cards.is_empty() and empty_hint.visible,
			"RefBoardTab keeps _empty_hint visible when chapter has groups but zero image cards"
		)
		root.remove_child(rb_tab)
		rb_tab.free()

	# HistoryTab (_ready calls _refresh_timeline automatically when visible)
	var hist_res: Resource = ResourceLoader.load("res://scenes/tabs/history_tab.tscn")
	if hist_res is PackedScene:
		var hist_tab: Control = (hist_res as PackedScene).instantiate() as Control
		root.add_child(hist_tab)
		var undo_btn: Button = hist_tab.get(&"_undo_btn") as Button
		var timeline_list: Control = hist_tab.get(&"_timeline_list") as Control
		var changed_sections: Array = hist_tab.get(&"_changed_sections") as Array
		_check(
			timeline_list != null and timeline_list.get_child_count() == 2,
			"HistoryTab displays 2 snapshot rows on first open of starter"
		)
		_check(undo_btn != null and not undo_btn.disabled, "HistoryTab enables Undo button")
		_check(
			not changed_sections.is_empty(),
			"HistoryTab displays non-empty diff sections (%d)" % changed_sections.size()
		)
		root.remove_child(hist_tab)
		hist_tab.free()


func _test_projects_tab_reset_controls() -> void:
	var ds: Node = root.get_node_or_null(^"/root/DataStore")
	if ds == null:
		return
	var pt_res: Resource = ResourceLoader.load("res://scenes/tabs/projects_tab.tscn")
	_check(pt_res is PackedScene, "projects_tab.tscn loads cleanly")
	if not (pt_res is PackedScene):
		return
	var pt: Control = (pt_res as PackedScene).instantiate() as Control
	root.add_child(pt)
	var qs_reset_btn: Button = pt.get_node_or_null(
		^"RootVBox/QuickStartPanel/QuickStartVBox/QuickStartActionsFlow/ResetStarterBtn"
	) as Button
	var confirm_dlg: ConfirmationDialog = pt.get_node_or_null(
		^"ResetStarterConfirmDialog"
	) as ConfirmationDialog
	_check(qs_reset_btn != null, "ProjectsTab QuickStartPanel has ResetStarterBtn")
	_check(confirm_dlg != null, "ProjectsTab has ResetStarterConfirmDialog")

	var card_reset_btn: Node = pt.find_child("ResetStarterCardBtn", true, false)
	_check(card_reset_btn is Button, "Starter project card exposes ResetStarterCardBtn")

	# Edit starter, switch to RU, confirm reset dialog -> should reset to RU V2 starter
	var sid: String = StarterProjectLoaderCls.get_starter_project_id()
	var edited: Dictionary = ds.call(&"load_project", sid) as Dictionary
	edited["title"] = "Temporary User Edit"
	ds.call(&"save_project", sid, edited, "Edit", "test")
	ds.call(&"set_language", "ru")
	var still_edited: Dictionary = ds.call(&"load_project", sid) as Dictionary
	_check(
		str(still_edited.get("title", "")) == "Temporary User Edit",
		"Edited starter stays intact before ResetStarterConfirmDialog confirmation"
	)
	pt.call(&"_on_reset_starter_confirmed")
	var reset_proj: Dictionary = ds.call(&"load_project", sid) as Dictionary
	_check(
		str(reset_proj.get("title", "")).contains("Сигнальная башня"),
		"Confirming Reset Starter in ProjectsTab re-seeds starter in active language (RU)"
	)
	ds.call(&"set_language", "en")
	root.remove_child(pt)
	pt.free()
