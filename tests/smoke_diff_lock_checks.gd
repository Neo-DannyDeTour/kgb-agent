## Headless verification checks for ScriptDiff, selective restore, undo flush, and locked SEQ.
extends RefCounted

const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")
const HistoryManagerCls = preload("res://scripts/data/history_manager.gd")
const ScriptDiffCls = preload("res://scripts/data/script_diff.gd")

const NEW_LOC_KEYS: Array[String] = [
	"history_inspector_hdr", "history_compare_lbl", "history_active_project",
	"history_all_changed_beats", "history_select_hint", "history_no_changes",
	"history_diff_summary_fmt", "history_section_bible", "history_section_title_page",
	"history_section_chapter_meta",
	"history_restore_beat_btn", "history_restore_chapter_btn",
	"history_restore_script_btn", "history_restore_full_btn", "history_confirm_full_title",
	"history_confirm_full_body", "history_undo_action_btn", "history_undo_action_tip",
	"lock_seq_chk", "beat_lock_tip", "beat_unlock_tip"
]


## Runs all diff inspector, selective restore, undo coordination, and locked SEQ checks.
static func run_all(root: Node, data_store: Node, check_fn: Callable) -> void:
	_test_script_diff_and_bbcode(check_fn)
	_test_decoupled_beat_and_screenplay_restore(check_fn)
	_test_treatment_structure_and_bible_diffs(check_fn)
	_test_title_page_and_beat_meta_diffs(check_fn)
	_test_beat_restore_collision_metadata_and_added_removal(check_fn)
	_test_history_non_destructive_read(check_fn)
	_test_renumber_locked_seqs(check_fn)
	_test_lock_ui_controls(root, check_fn)
	_test_history_tab_and_selective_restore(root, data_store, check_fn)
	_test_history_tab_hidden_deferral_and_coalescing(root, data_store, check_fn)
	_test_history_tab_treatment_and_chapter_restore(root, data_store, check_fn)
	_test_history_tab_title_page_and_active_flush(root, data_store, check_fn)
	_test_screenplay_dirty_flush(root, data_store, check_fn)
	_test_new_localization_keys(check_fn)


## Verifies deterministic line/beat diffing, blue additions, red strikethrough, and BBCode escaping.
static func _test_script_diff_and_bbcode(check_fn: Callable) -> void:
	var old_txt: String = "INT. LAB - NIGHT\nOld line [[note [1]]]\nKeep me"
	var new_txt: String = "INT. LAB - NIGHT\nNew line [alert]\nKeep me"
	var ops1: Array[Dictionary] = ScriptDiffCls.diff_lines(old_txt, new_txt)
	var ops2: Array[Dictionary] = ScriptDiffCls.diff_lines(old_txt, new_txt)
	check_fn.call(ops1 == ops2, "ScriptDiff.diff_lines is deterministic")
	var bb: String = ScriptDiffCls.format_line_diff_bbcode(ops1)
	check_fn.call(
		bb.contains("[color=#60A5FA]+ New line [lb]alert][/color]"),
		"ScriptDiff renders blue additions with safe [lb] escaping"
	)
	check_fn.call(
		bb.contains("[color=#F87171][s]- Old line [lb][lb]note [lb]1]]][/s][/color]"),
		"ScriptDiff renders red strikethrough deletions with safe [lb] escaping"
	)


## Verifies apply_beat_restore and apply_screenplay_restore keep synopsis and scripts decoupled.
static func _test_decoupled_beat_and_screenplay_restore(check_fn: Callable) -> void:
	var snap: Dictionary = ProjectSchemaCls.create_game_project(
		"p_snap", "Snap", "Chapter 1", 1, 2, 1, "Premise"
	)
	var s_cells: Dictionary = (((snap["chapters"] as Array)[0] as Dictionary)["matrix"] as Dictionary)[
		"cells"
	]
	s_cells["a0_r0_c0"] = {
		"beat_uid": "b_1", "seq_code": "0100", "custom_title": "Intro",
		"beat_ids": [1], "synopsis": "Snap synopsis 1", "notes": "Snap legacy 1"
	}
	s_cells["a0_r0_c1"] = {
		"beat_uid": "b_2", "seq_code": "0200", "custom_title": "Chase",
		"beat_ids": [2], "synopsis": "Snap synopsis 2", "notes": "Snap legacy 2"
	}
	(snap["script"] as Dictionary)["beat_scripts"] = {
		"ch_1::b_1": "INT. SNAP ONE - NIGHT\n",
		"ch_1::b_2": "EXT. SNAP TWO - DAY\n"
	}

	var active: Dictionary = snap.duplicate(true)
	var a_cells: Dictionary = (((active["chapters"] as Array)[0] as Dictionary)[
		"matrix"
	] as Dictionary)["cells"]
	(a_cells["a0_r0_c0"] as Dictionary)["synopsis"] = "Active synopsis 1"
	(a_cells["a0_r0_c0"] as Dictionary)["notes"] = "Active notes 1"
	(a_cells["a0_r0_c1"] as Dictionary)["synopsis"] = "Active synopsis 2"
	(a_cells["a0_r0_c1"] as Dictionary)["notes"] = "Active notes 2"
	(active["script"] as Dictionary)["beat_scripts"] = {
		"ch_1::b_1": "INT. ACTIVE ONE - NIGHT\n",
		"ch_1::b_2": "EXT. ACTIVE TWO - DAY\n"
	}

	var beat_res: Dictionary = ScriptDiffCls.apply_beat_restore(active, snap, "ch_1", "b_1")
	var br_cells: Dictionary = (((beat_res["chapters"] as Array)[0] as Dictionary)[
		"matrix"
	] as Dictionary)["cells"]
	var br_c1: Dictionary = br_cells["a0_r0_c0"]
	var br_bs: Dictionary = (beat_res["script"] as Dictionary)["beat_scripts"]
	check_fn.call(
		str(br_c1.get("synopsis", "")) == "Snap synopsis 1"
		and str(br_c1.get("notes", "")) == "Active notes 1"
		and str(br_bs.get("ch_1::b_1", "")) == "INT. SNAP ONE - NIGHT\n"
		and str(br_bs.get("ch_1::b_2", "")) == "EXT. ACTIVE TWO - DAY\n",
		"ScriptDiff.apply_beat_restore restores synopsis and script independently"
	)

	var scr_res: Dictionary = ScriptDiffCls.apply_screenplay_restore(active, snap)
	var sr_cells: Dictionary = (((scr_res["chapters"] as Array)[0] as Dictionary)[
		"matrix"
	] as Dictionary)["cells"]
	var sr_c1: Dictionary = sr_cells["a0_r0_c0"]
	var sr_c2: Dictionary = sr_cells["a0_r0_c1"]
	var sr_bs: Dictionary = (scr_res["script"] as Dictionary)["beat_scripts"]
	check_fn.call(
		str(sr_bs.get("ch_1::b_1", "")) == "INT. SNAP ONE - NIGHT\n"
		and str(sr_bs.get("ch_1::b_2", "")) == "EXT. SNAP TWO - DAY\n"
		and str(sr_c1.get("synopsis", "")) == "Active synopsis 1"
		and str(sr_c1.get("notes", "")) == "Active notes 1"
		and str(sr_c2.get("synopsis", "")) == "Active synopsis 2"
		and str(sr_c2.get("notes", "")) == "Active notes 2",
		"ScriptDiff.apply_screenplay_restore restores scripts without modifying cell synopsis/notes"
	)

	# Pre-migration snapshot lacking cell["synopsis"] and beat_scripts falls back to legacy notes.
	var legacy_snap: Dictionary = ProjectSchemaCls.create_game_project(
		"p_leg", "Legacy", "Chapter 1", 1, 2, 1, "Premise"
	)
	var l_cells: Dictionary = (((legacy_snap["chapters"] as Array)[0] as Dictionary)[
		"matrix"
	] as Dictionary)["cells"]
	l_cells["a0_r0_c0"] = {
		"beat_uid": "b_1", "seq_code": "0100", "custom_title": "Intro",
		"beat_ids": [1], "notes": "INT. LEGACY SCENE - DAWN"
	}
	legacy_snap.erase("script")

	var leg_beat: Dictionary = ScriptDiffCls.apply_beat_restore(active, legacy_snap, "ch_1", "b_1")
	var lb_c1: Dictionary = ((((leg_beat["chapters"] as Array)[0] as Dictionary)[
		"matrix"
	] as Dictionary)["cells"] as Dictionary)["a0_r0_c0"]
	var lb_bs: Dictionary = (leg_beat["script"] as Dictionary)["beat_scripts"]
	check_fn.call(
		str(lb_c1.get("synopsis", "")) == "INT. LEGACY SCENE - DAWN"
		and str(lb_bs.get("ch_1::b_1", "")) == "INT. LEGACY SCENE - DAWN",
		"ScriptDiff.apply_beat_restore falls back to legacy notes on pre-migration snapshots"
	)

	var leg_scr: Dictionary = ScriptDiffCls.apply_screenplay_restore(active, legacy_snap)
	var ls_c1: Dictionary = ((((leg_scr["chapters"] as Array)[0] as Dictionary)[
		"matrix"
	] as Dictionary)["cells"] as Dictionary)["a0_r0_c0"]
	var ls_bs: Dictionary = (leg_scr["script"] as Dictionary)["beat_scripts"]
	check_fn.call(
		str(ls_bs.get("ch_1::b_1", "")) == "INT. LEGACY SCENE - DAWN"
		and str(ls_c1.get("synopsis", "")) == "Active synopsis 1"
		and str(ls_c1.get("notes", "")) == "Active notes 1",
		"ScriptDiff.apply_screenplay_restore falls back to legacy notes without editing cells"
	)


## Verifies HistoryManager.get_snapshot_at never moves _current_index or drops redo branch.
static func _test_history_non_destructive_read(check_fn: Callable) -> void:
	var hm: HistoryManagerCls = HistoryManagerCls.new()
	var tmp_id: String = "__smoke_diff_hist_tmp"
	hm.delete_for_project(tmp_id)
	hm.load_for_project(tmp_id, {"v": 0})
	hm.push_snapshot("v1", {"v": 1})
	hm.push_snapshot("v2", {"v": 2})
	hm.undo()
	var idx_before: int = hm.get_current_index()
	var redo_before: bool = hm.can_redo()
	var peek: Dictionary = hm.get_snapshot_at(0)
	check_fn.call(
		int(peek.get("v", -1)) == 0
		and hm.get_current_index() == idx_before
		and hm.can_redo() == redo_before,
		"HistoryManager.get_snapshot_at is non-destructive and preserves redo branch"
	)
	hm.delete_for_project(tmp_id)


## Verifies ScreenplayModel.renumber_chapter_seqs preserves locked seq_codes without collisions.
static func _test_renumber_locked_seqs(check_fn: Callable) -> void:
	var ch: Dictionary = ProjectSchemaCls.create_chapter(1, "Lock Test", 2, 3, 2)
	var mat: Dictionary = ch["matrix"]
	var cells: Dictionary = mat["cells"]
	cells["a0_r0_c0"] = {
		"beat_uid": "b1", "seq_code": "0199", "custom_title": "U1", "beat_ids": [1],
		"notes": "", "locked": false
	}
	cells["a0_r0_c1"] = {
		"beat_uid": "b2", "seq_code": "1010", "custom_title": "L1", "beat_ids": [2],
		"notes": "", "locked": true
	}
	cells["a0_r0_c2"] = {
		"beat_uid": "b3", "seq_code": "0155", "custom_title": "U2", "beat_ids": [3],
		"notes": "", "locked": false
	}
	cells["a0_r1_c0"] = {
		"beat_uid": "b4", "seq_code": "1025", "custom_title": "L2", "beat_ids": [4],
		"notes": "", "locked": true
	}
	ScreenplayModelCls.renumber_chapter_seqs(ch)
	var s0: String = str((cells["a0_r0_c0"] as Dictionary).get("seq_code", ""))
	var s1: String = str((cells["a0_r0_c1"] as Dictionary).get("seq_code", ""))
	var s2: String = str((cells["a0_r0_c2"] as Dictionary).get("seq_code", ""))
	var s3: String = str((cells["a0_r1_c0"] as Dictionary).get("seq_code", ""))
	check_fn.call(
		s1 == "1010" and s3 == "1025",
		"renumber_chapter_seqs preserves locked seq_codes (got %s, %s)" % [s1, s3]
	)
	check_fn.call(
		s0 == "1000" and s2 == "1020" and s0 != s1 and s2 != s1 and s2 != s3,
		"renumber_chapter_seqs assigns non-colliding unlocked codes (got %s, %s)" % [s0, s2]
	)


## Verifies BeatMatrixCell lock toggle button and BeatSlotDialog Lock SEQ checkbox.
static func _test_lock_ui_controls(root: Node, check_fn: Callable) -> void:
	var cell_gd: GDScript = ResourceLoader.load("res://scripts/ui/beat_matrix_cell.gd")
	var cell_ui: Control = cell_gd.new()
	root.add_child(cell_ui)
	cell_ui.call(&"setup", 0, 0, 0, {
		"beat_uid": "b1", "seq_code": "0100", "custom_title": "Intro",
		"beat_ids": [1], "notes": "Note", "locked": false
	}, false, false)
	var got_lock: Array[Variant] = ["", false]
	cell_ui.connect(&"lock_toggled", func(coord: String, locked: bool) -> void:
		got_lock[0] = coord
		got_lock[1] = locked
	)
	var lock_btn_var: Variant = cell_ui.get(&"_lock_btn")
	var lock_btn: Button = lock_btn_var as Button
	check_fn.call(lock_btn != null and lock_btn.visible, "BeatMatrixCell shows lock button")
	if lock_btn != null:
		lock_btn.button_pressed = true
	check_fn.call(
		str(got_lock[0]) == "a0_r0_c0" and bool(got_lock[1]),
		"BeatMatrixCell lock button emits lock_toggled(coord, true)"
	)
	root.remove_child(cell_ui)
	cell_ui.free()

	var dlg_gd: GDScript = ResourceLoader.load("res://scripts/ui/beat_slot_dialog.gd")
	var dlg: Window = dlg_gd.new()
	root.add_child(dlg)
	var saved_cell: Array[Dictionary] = []
	dlg.connect(&"slot_saved", func(_c: String, d: Dictionary) -> void: saved_cell.append(d))
	dlg.call(&"open_for_cell", "a0_r0_c0", {
		"beat_uid": "b1", "seq_code": "0100", "custom_title": "Intro",
		"beat_ids": [1], "notes": "Body", "locked": false
	}, "0100")
	var chk_var: Variant = dlg.get(&"_lock_check")
	var chk: CheckBox = chk_var as CheckBox
	check_fn.call(chk != null and not chk.button_pressed, "BeatSlotDialog has _lock_check")
	if chk != null:
		chk.button_pressed = true
	dlg.call(&"_on_confirmed")
	check_fn.call(
		not saved_cell.is_empty() and bool(saved_cell[0].get("locked", false)),
		"BeatSlotDialog persists checkbox locked=true in slot_saved payload"
	)
	root.remove_child(dlg)
	dlg.free()


## Verifies HistoryTab preview-on-click, selective beat/chapter/script restore, and Undo rollback.
static func _test_history_tab_and_selective_restore(
	root: Node,
	data_store: Node,
	check_fn: Callable
) -> void:
	var prev_active: String = str(data_store.get(&"active_project_id"))
	var created: Dictionary = data_store.call(&"create_project", "Diff Test Proj", 2, 2, 2)
	var pid: String = str(created.get("id", ""))
	if pid.is_empty():
		check_fn.call(false, "Diff test project created")
		return
	var p1: Dictionary = data_store.call(&"load_project", pid)
	var ch1: Dictionary = (p1["chapters"] as Array)[0]
	var cells1: Dictionary = (ch1["matrix"] as Dictionary)["cells"]
	cells1["a0_r0_c0"] = {
		"beat_uid": "b_1", "seq_code": "0100", "custom_title": "Opening",
		"beat_ids": [1], "synopsis": "OLD BEAT 1 SYNOPSIS", "notes": "OLD BEAT 1 LINE",
		"locked": true
	}
	cells1["a0_r0_c1"] = {
		"beat_uid": "b_2", "seq_code": "0110", "custom_title": "Chase",
		"beat_ids": [2], "synopsis": "OLD BEAT 2 SYNOPSIS", "notes": "OLD BEAT 2 LINE",
		"locked": false
	}
	(p1["bible"] as Dictionary)["world"] = "World V1"
	(ch1["ref_board"] as Dictionary)["zoom"] = 1.0
	(p1["script"] as Dictionary)["beat_scripts"] = {
		"ch_1::b_1": "OLD BEAT 1 LINE", "ch_1::b_2": "OLD BEAT 2 LINE"
	}
	data_store.call(&"save_project", pid, p1, "", "")
	data_store.call(&"set_active_project", pid)

	var p2: Dictionary = data_store.call(&"load_project", pid)
	var ch2: Dictionary = (p2["chapters"] as Array)[0]
	var cells2: Dictionary = (ch2["matrix"] as Dictionary)["cells"]
	(cells2["a0_r0_c0"] as Dictionary)["synopsis"] = "NEW BEAT 1 SYNOPSIS"
	(cells2["a0_r0_c1"] as Dictionary)["synopsis"] = "NEW BEAT 2 SYNOPSIS"
	(p2["bible"] as Dictionary)["world"] = "World V2"
	(ch2["ref_board"] as Dictionary)["zoom"] = 2.5
	(p2["script"] as Dictionary)["beat_scripts"] = {
		"ch_1::b_1": "NEW BEAT 1 LINE", "ch_1::b_2": "NEW BEAT 2 LINE"
	}
	data_store.call(&"save_project", pid, p2, "Rewrite beats", "test")

	var packed: PackedScene = ResourceLoader.load("res://scenes/tabs/history_tab.tscn")
	var htab: Node = packed.instantiate()
	root.add_child(htab)
	htab.call(&"select_snapshot_for_preview", 0)
	var after_preview: Dictionary = data_store.call(&"load_project", pid)
	var after_bs: Dictionary = (after_preview["script"] as Dictionary)["beat_scripts"]
	check_fn.call(
		str(after_bs.get("ch_1::b_1", "")) == "NEW BEAT 1 LINE",
		"HistoryTab preview click does not modify active project on disk"
	)
	var rich: RichTextLabel = htab.find_child("DiffRichText", true, false) as RichTextLabel
	var confirm_dlg: ConfirmationDialog = (
		htab.find_child("FullRestoreConfirmDialog", true, false) as ConfirmationDialog
	)
	check_fn.call(
		rich != null and rich.text.contains("#60A5FA") and rich.text.contains("[s]"),
		"HistoryTab diff inspector renders blue additions and red strikethrough deletions"
	)
	check_fn.call(confirm_dlg != null, "HistoryTab has FullRestoreConfirmDialog")

	var beat_ok: bool = bool(data_store.call(&"restore_beat_from_history", 0, "ch_1", "b_1"))
	var after_beat: Dictionary = data_store.call(&"load_project", pid)
	var ab_ch: Dictionary = (after_beat["chapters"] as Array)[0]
	var ab_c1: Dictionary = ((ab_ch["matrix"] as Dictionary)["cells"] as Dictionary)["a0_r0_c0"]
	var ab_bs: Dictionary = (after_beat["script"] as Dictionary)["beat_scripts"]
	check_fn.call(
		beat_ok
		and str(ab_bs.get("ch_1::b_1", "")) == "OLD BEAT 1 LINE"
		and str(ab_c1.get("synopsis", "")) == "OLD BEAT 1 SYNOPSIS"
		and str(ab_bs.get("ch_1::b_2", "")) == "NEW BEAT 2 LINE"
		and str((after_beat["bible"] as Dictionary).get("world", "")) == "World V2"
		and absf(float((ab_ch["ref_board"] as Dictionary).get("zoom", 0.0)) - 2.5) < 0.01
		and bool(ab_c1.get("locked", false)),
		"Selective beat restore updates beat_scripts+synopsis and preserves Bible, RefBoard, lock"
	)

	var full_ok: bool = bool(data_store.call(&"restore_full_from_history", 0))
	var after_full: Dictionary = data_store.call(&"load_project", pid)
	var undo_ok: bool = bool(data_store.call(&"undo_project"))
	var after_undo: Dictionary = data_store.call(&"load_project", pid)
	check_fn.call(
		full_ok and undo_ok
		and str((after_full["bible"] as Dictionary).get("world", "")) == "World V1"
		and str((after_undo["bible"] as Dictionary).get("world", "")) == "World V2",
		"Full-project rollback is reversible via Undo"
	)

	root.remove_child(htab)
	htab.free()
	data_store.call(&"delete_project", pid)
	data_store.call(&"set_active_project", prev_active)


## Verifies hidden HistoryTab defers edits/language, flushes on show, and coalesces visible signals.
static func _test_history_tab_hidden_deferral_and_coalescing(
	root: Node,
	data_store: Node,
	check_fn: Callable
) -> void:
	var prev_active: String = str(data_store.get(&"active_project_id"))
	var prev_lang: String = str(data_store.get(&"language"))
	var c1: Dictionary = data_store.call(&"create_project", "Hist Defer A", 1, 2, 2)
	var c2: Dictionary = data_store.call(&"create_project", "Hist Defer B", 1, 2, 2)
	var pid_a: String = str(c1.get("id", ""))
	var pid_b: String = str(c2.get("id", ""))
	if pid_a.is_empty() or pid_b.is_empty():
		check_fn.call(false, "HistoryTab deferral test projects created")
		return

	var pa: Dictionary = data_store.call(&"load_project", pid_a)
	var ch_a: Dictionary = (pa["chapters"] as Array)[0]
	((ch_a["matrix"] as Dictionary)["cells"] as Dictionary)["a0_r0_c0"] = {
		"beat_uid": "b_1", "seq_code": "0100", "custom_title": "Opening",
		"beat_ids": [1], "notes": "INITIAL_LINE", "locked": false
	}
	(pa["script"] as Dictionary)["beat_scripts"] = {"ch_1::b_1": "INITIAL_LINE"}
	data_store.call(&"save_project", pid_a, pa, "", "")
	data_store.call(&"set_active_project", pid_a)

	var tab_container: TabContainer = TabContainer.new()
	var other_tab: Control = Control.new()
	other_tab.name = "Editor"
	var packed: PackedScene = ResourceLoader.load("res://scenes/tabs/history_tab.tscn")
	var htab: Control = packed.instantiate() as Control
	htab.name = "History"
	tab_container.add_child(other_tab)
	tab_container.add_child(htab)
	root.add_child(tab_container)

	check_fn.call(
		int(htab.get(&"_refresh_count")) == 0 and bool(htab.get(&"_timeline_dirty")),
		"HistoryTab mounted hidden skips initial _refresh_timeline and marks _timeline_dirty"
	)

	tab_container.current_tab = 1
	var rc_after_first_show: int = int(htab.get(&"_refresh_count"))
	check_fn.call(
		rc_after_first_show == 1 and not bool(htab.get(&"_timeline_dirty")),
		"HistoryTab flushes initial dirty state once when first shown"
	)

	htab.call(&"select_snapshot_for_preview", 0)
	tab_container.current_tab = 0

	var timeline_list: VBoxContainer = (
		htab.find_child("TimelineList", true, false) as VBoxContainer
	)
	var rich: RichTextLabel = htab.find_child("DiffRichText", true, false) as RichTextLabel
	var title_lbl: Label = htab.find_child("TitleLabel", true, false) as Label
	var undo_btn: Button = htab.find_child("UndoBtn", true, false) as Button
	var clear_btn: Button = htab.find_child("ClearBtn", true, false) as Button
	var compare_opt: OptionButton = (
		htab.find_child("CompareTargetOption", true, false) as OptionButton
	)
	var row_ids_before: Array[int] = []
	if timeline_list != null:
		for child: Node in timeline_list.get_children():
			if not child.is_queued_for_deletion():
				row_ids_before.append(child.get_instance_id())
	var title_before: String = title_lbl.text if title_lbl != null else ""

	for i: int in range(1, 4):
		var pa_edit: Dictionary = data_store.call(&"load_project", pid_a)
		(pa_edit["script"] as Dictionary)["beat_scripts"] = {
			"ch_1::b_1": "HIDDEN_EDIT_MARKER_%d" % i
		}
		data_store.call(&"save_project", pid_a, pa_edit, "Hidden Edit %d" % i, "test")

	var rows_untouched: bool = timeline_list != null
	if timeline_list != null:
		var live_ids: Array[int] = []
		for child: Node in timeline_list.get_children():
			if not child.is_queued_for_deletion():
				live_ids.append(child.get_instance_id())
		rows_untouched = (live_ids == row_ids_before)

	check_fn.call(
		int(htab.get(&"_refresh_count")) == rc_after_first_show
		and bool(htab.get(&"_timeline_dirty"))
		and rows_untouched
		and rich != null and not rich.text.contains("HIDDEN_EDIT_MARKER_"),
		"Hidden HistoryTab skips timeline rebuilds and diffing during saved edits"
	)

	var alt_lang: String = "ru" if prev_lang != "ru" else "en"
	data_store.set(&"language", alt_lang)
	var ev: Node = root.get_node_or_null("Events")
	if ev != null:
		ev.emit_signal(&"language_changed", alt_lang)
	check_fn.call(
		bool(htab.get(&"_localization_dirty"))
		and bool(htab.get(&"_timeline_dirty"))
		and int(htab.get(&"_refresh_count")) == rc_after_first_show
		and title_lbl != null and title_lbl.text == title_before,
		"Hidden HistoryTab defers language_changed until visible"
	)

	tab_container.current_tab = 1
	var rc_after_reshow: int = int(htab.get(&"_refresh_count"))
	var loc_script: GDScript = ResourceLoader.load("res://scripts/ui/loc.gd")
	var expected_title: String = str(loc_script.call(&"t", "history_hdr", alt_lang))
	check_fn.call(
		rc_after_reshow == rc_after_first_show + 1
		and not bool(htab.get(&"_timeline_dirty"))
		and not bool(htab.get(&"_localization_dirty"))
		and title_lbl != null and title_lbl.text == expected_title
		and rich != null and rich.text.contains("HIDDEN_EDIT_MARKER_3")
		and compare_opt != null and compare_opt.item_count >= 4
		and undo_btn != null and not undo_btn.disabled
		and clear_btn != null and not clear_btn.disabled,
		"Showing HistoryTab flushes pending localization and timeline/diff in one pass"
	)

	data_store.call(&"set_active_project", pid_b)
	var queued_on_switch: bool = (
		bool(htab.get(&"_refresh_queued"))
		and bool(htab.get(&"_timeline_dirty"))
		and int(htab.get(&"_refresh_count")) == rc_after_reshow
	)
	htab.call(&"_flush_pending_refresh")
	check_fn.call(
		queued_on_switch
		and not bool(htab.get(&"_refresh_queued"))
		and not bool(htab.get(&"_timeline_dirty"))
		and int(htab.get(&"_refresh_count")) == rc_after_reshow + 1,
		"Visible set_active_project coalesces project_opened + history_changed into 1 refresh"
	)

	root.remove_child(tab_container)
	tab_container.free()
	data_store.set(&"language", prev_lang)
	if ev != null:
		ev.emit_signal(&"language_changed", prev_lang)
	data_store.call(&"delete_project", pid_a)
	data_store.call(&"delete_project", pid_b)
	data_store.call(&"set_active_project", prev_active)


## Verifies ScreenplayTab flushes pending dirty edits when flush_pending_edits_requested fires.
static func _test_screenplay_dirty_flush(
	root: Node,
	data_store: Node,
	check_fn: Callable
) -> void:
	var prev_active: String = str(data_store.get(&"active_project_id"))
	var created: Dictionary = data_store.call(&"create_project", "Flush Test Proj", 1, 2, 2)
	var pid: String = str(created.get("id", ""))
	var p1: Dictionary = data_store.call(&"load_project", pid)
	var ch1: Dictionary = (p1["chapters"] as Array)[0]
	((ch1["matrix"] as Dictionary)["cells"] as Dictionary)["a0_r0_c0"] = {
		"beat_uid": "b_1", "seq_code": "0100", "custom_title": "Scene 1",
		"beat_ids": [1], "notes": "INITIAL TEXT", "locked": false
	}
	data_store.call(&"save_project", pid, p1, "", "")
	data_store.call(&"set_active_project", pid)

	var packed: PackedScene = ResourceLoader.load("res://scenes/tabs/screenplay_tab.tscn")
	var stab: Node = packed.instantiate()
	root.add_child(stab)
	var undo_btn: Button = stab.find_child("HistoryUndoBtn", true, false) as Button
	check_fn.call(undo_btn != null, "ScreenplayTab exposes explicit HistoryUndoBtn")
	var edit: TextEdit = stab.find_child("ScriptEdit", true, false) as TextEdit
	if edit != null:
		edit.text = "UNSAVED DIRTY TEXT"
		stab.call(&"_mark_dirty", 3)
	var ev: Node = root.get_node_or_null("Events")
	if ev != null:
		ev.emit_signal(&"flush_pending_edits_requested")
	var reloaded: Dictionary = data_store.call(&"load_project", pid)
	var bs: Dictionary = (reloaded["script"] as Dictionary)["beat_scripts"]
	check_fn.call(
		str(bs.get("ch_1::b_1", "")) == "UNSAVED DIRTY TEXT",
		"ScreenplayTab flushes pending dirty beat edits on flush_pending_edits_requested"
	)

	root.remove_child(stab)
	stab.free()
	data_store.call(&"delete_project", pid)
	data_store.call(&"set_active_project", prev_active)


## Verifies all new EN and RU localization keys exist in Loc.t.
static func _test_new_localization_keys(check_fn: Callable) -> void:
	var loc_script: GDScript = ResourceLoader.load("res://scripts/ui/loc.gd")
	var all_ok: bool = true
	for key: String in NEW_LOC_KEYS:
		var en_v: String = str(loc_script.call(&"t", key, "en"))
		var ru_v: String = str(loc_script.call(&"t", key, "ru"))
		if en_v.is_empty() or en_v == key or ru_v.is_empty() or ru_v == en_v:
			all_ok = false
			break
	check_fn.call(all_ok, "All %d new EN/RU Loc.t keys verified" % NEW_LOC_KEYS.size())


## Verifies ScriptDiff handles chapter treatments, structure, Game Bible, and beat structure.
static func _test_treatment_structure_and_bible_diffs(check_fn: Callable) -> void:
	var base: Dictionary = ProjectSchemaCls.create_game_project("p_diff", "Diff Check")
	var target: Dictionary = base.duplicate(true)
	var empty_diff: Dictionary = ScriptDiffCls.diff_projects(base, target)
	check_fn.call(
		int(empty_diff.get("total_change_count", -1)) == 0
		and ScriptDiffCls.format_project_diff_bbcode(empty_diff, "en").contains(
			"No changes between these snapshots."
		)
		and ScriptDiffCls.format_project_diff_bbcode(empty_diff, "ru").contains(
			"Изменений между этими снимками нет."
		),
		"ScriptDiff reports zero changes with EN/RU empty message for identical snapshots"
	)

	var ch_b: Dictionary = (base["chapters"] as Array)[0]
	var ch_t: Dictionary = (target["chapters"] as Array)[0]
	ch_b["story_text"] = "Old treatment [v1]"
	ch_t["story_text"] = "New treatment [v2]"
	ch_b["prompt_text"] = "Prompt A"
	ch_t["prompt_text"] = "Prompt B"
	ch_b["mission"] = "Mission 1"
	ch_t["mission"] = "Mission 2"
	ch_b["framework_id"] = "campbell"
	ch_t["framework_id"] = "propp"
	ch_b["subtype"] = "hero"
	ch_t["subtype"] = "quest"
	ch_b["craft_lens_id"] = "none"
	ch_t["craft_lens_id"] = "shklovsky"
	ch_b["propp"] = {"formula_string": "A B C", "moves": [], "tokens": []}
	ch_t["propp"] = {"formula_string": "A B C D", "moves": [], "tokens": []}
	ch_b["include_beat_examples"] = false
	ch_t["include_beat_examples"] = true
	ch_b["backtracking_mods"] = ["31A"]
	ch_t["backtracking_mods"] = ["31A", "31B"]
	ch_b["beat_bank"] = [{"custom_title": "Bank Old", "beat_ids": [1], "synopsis": "S1"}]
	ch_t["beat_bank"] = [{"custom_title": "Bank New", "beat_ids": [2], "synopsis": "S2"}]

	var ch_diff: Dictionary = ScriptDiffCls.diff_projects(base, target)
	var ch_bb_en: String = ScriptDiffCls.format_project_diff_bbcode(ch_diff, "en")
	var ch_bb_ru: String = ScriptDiffCls.format_project_diff_bbcode(ch_diff, "ru")
	var affected: Array = ch_diff.get("chapters_affected", [])
	check_fn.call(
		int(ch_diff.get("changed_chapter_count", 0)) == 1
		and int(ch_diff.get("changed_beat_count", 0)) == 0
		and int(ch_diff.get("total_change_count", 0)) == 1
		and int(ch_diff.get("added_lines", 0)) > 0
		and int(ch_diff.get("removed_lines", 0)) > 0
		and affected.size() == 1 and str(affected[0]) == "ch_1",
		"ScriptDiff detects chapter treatment/framework/Propp/bank edits and marks chapter affected"
	)
	check_fn.call(
		ch_bb_en.contains("+ New treatment [lb]v2]")
		and ch_bb_en.contains("- Old treatment [lb]v1]")
		and ch_bb_en.contains("Macro Framework") and ch_bb_en.contains("campbell")
		and ch_bb_en.contains("propp") and ch_bb_en.contains("shklovsky")
		and ch_bb_en.contains("A B C D") and ch_bb_ru.contains("Сюжетная разработка ИИ")
		and ch_bb_ru.contains("Формула Проппа"),
		"ScriptDiff formats chapter treatment/metadata diffs in EN/RU with safe [lb] escaping"
	)

	var b_base: Dictionary = ProjectSchemaCls.create_game_project("p_bible", "Bible Check")
	var b_targ: Dictionary = b_base.duplicate(true)
	var bb_b: Dictionary = b_base["bible"]
	var bb_t: Dictionary = b_targ["bible"]
	bb_b["world"] = "Old World [1]"
	bb_t["world"] = "New World [2]"
	bb_b["strict_user_lore"] = true
	bb_t["strict_user_lore"] = false
	bb_t["entities"] = [{
		"id": "ent_1", "slug": "detective", "type": "character",
		"display_name": "Detective", "role": "Lead", "aliases": ["Det"],
		"summary": "Investigates [clues]", "is_protagonist": true
	}]
	(bb_t["propp_archetypes"] as Dictionary)["hero"] = "Detective"
	var bible_res: Dictionary = ScriptDiffCls.diff_projects(b_base, b_targ)
	var bible_bb_en: String = ScriptDiffCls.format_project_diff_bbcode(bible_res, "en")
	var bible_bb_ru: String = ScriptDiffCls.format_project_diff_bbcode(bible_res, "ru")
	check_fn.call(
		bool(bible_res.get("has_bible_changes", false))
		and (bible_res.get("chapters_affected", []) as Array).is_empty()
		and bible_bb_en.contains("Game Bible")
		and bible_bb_en.contains("+ New World [lb]2]")
		and bible_bb_en.contains("Strict User Lore")
		and bible_bb_en.contains("Detective")
		and bible_bb_en.contains("[lb]clues]")
		and bible_bb_ru.contains("Библия игры"),
		"ScriptDiff detects Game Bible prose, strict_user_lore, entities, and Propp archetypes"
	)

	var s_base: Dictionary = ProjectSchemaCls.create_game_project("p_beat", "Beat Struct Check")
	var s_ch: Dictionary = (s_base["chapters"] as Array)[0]
	((s_ch["matrix"] as Dictionary)["cells"] as Dictionary)["a0_r0_c0"] = {
		"beat_uid": "b_1", "seq_code": "0100", "custom_title": "Scene",
		"beat_ids": [1], "notes": "SAME SCRIPT", "synopsis": "Old synopsis",
		"tags": ["stealth"], "links": [{"target": "b_2", "label": "Next", "condition": ""}],
		"entity_tags": {
			"character_ids": ["ent_1"], "location_ids": [], "item_ids": [], "enemy_ids": []
		}
	}
	(s_base["script"] as Dictionary)["beat_scripts"] = {"ch_1::b_1": "SAME SCRIPT"}
	var s_targ: Dictionary = s_base.duplicate(true)
	var s_cell_t: Dictionary = (
		(((s_targ["chapters"] as Array)[0] as Dictionary)["matrix"] as Dictionary)["cells"]
		as Dictionary
	)["a0_r0_c0"]
	s_cell_t["synopsis"] = "Updated synopsis"
	s_cell_t["beat_ids"] = [1, 7]
	s_cell_t["tags"] = ["stealth", "boss"]
	s_cell_t["links"] = [{"target": "b_3", "label": "Alt", "condition": "key"}]
	s_cell_t["entity_tags"] = {
		"character_ids": ["ent_1", "ent_2"], "location_ids": ["ent_3"],
		"item_ids": [], "enemy_ids": []
	}
	var beat_res: Dictionary = ScriptDiffCls.diff_projects(s_base, s_targ)
	var beat_bb: String = ScriptDiffCls.format_project_diff_bbcode(beat_res, "en")
	check_fn.call(
		int(beat_res.get("changed_beat_count", 0)) == 1
		and beat_bb.contains("Synopsis") and beat_bb.contains("+ Updated synopsis")
		and beat_bb.contains("Beat IDs") and beat_bb.contains("#1, #7")
		and beat_bb.contains("Tags") and beat_bb.contains("boss")
		and beat_bb.contains("Links") and beat_bb.contains("b_3")
		and beat_bb.contains("Entity Tags") and beat_bb.contains("ent_3"),
		"ScriptDiff detects beat structural edits (synopsis, beat_ids, tags, links, entity_tags)"
	)


## Verifies HistoryTab unified sections and chapter restore gating for treatment/structure diffs.
static func _test_history_tab_treatment_and_chapter_restore(
	root: Node,
	data_store: Node,
	check_fn: Callable
) -> void:
	var prev_active: String = str(data_store.get(&"active_project_id"))
	var created: Dictionary = data_store.call(&"create_project", "Treatment Restore Proj", 2, 2, 2)
	var pid: String = str(created.get("id", ""))
	if pid.is_empty():
		check_fn.call(false, "Treatment restore test project created")
		return
	var p1: Dictionary = data_store.call(&"load_project", pid)
	var ch1: Dictionary = (p1["chapters"] as Array)[0]
	var ch2: Dictionary = ProjectSchemaCls.create_chapter(2, "Chapter 2", 2, 2, 2, "", "ch_2")
	(p1["chapters"] as Array).append(ch2)
	ch1["story_text"] = "Treatment V1 [alpha]"
	ch1["prompt_text"] = "Prompt V1"
	ch1["framework_id"] = "campbell"
	ch1["craft_lens_id"] = "shklovsky"
	ch1["propp"] = {"formula_string": "A B C", "moves": [], "tokens": []}
	(ch1["ref_board"] as Dictionary)["zoom"] = 1.0
	ch2["story_text"] = "Chapter 2 V1"
	(p1["bible"] as Dictionary)["world"] = "World V1"
	data_store.call(&"save_project", pid, p1, "", "")
	data_store.call(&"set_active_project", pid)

	var p2: Dictionary = data_store.call(&"load_project", pid)
	var p2_ch1: Dictionary = (p2["chapters"] as Array)[0]
	var p2_ch2: Dictionary = (p2["chapters"] as Array)[1]
	p2_ch1["story_text"] = "Treatment V2 [beta]"
	p2_ch1["prompt_text"] = "Prompt V2"
	p2_ch1["framework_id"] = "propp"
	p2_ch1["propp"] = {"formula_string": "A B C D", "moves": [], "tokens": []}
	(p2_ch1["ref_board"] as Dictionary)["zoom"] = 2.0
	p2_ch2["story_text"] = "Chapter 2 V2"
	(p2["bible"] as Dictionary)["world"] = "World V2"
	data_store.call(&"save_project", pid, p2, "AI story generation", "test")

	var packed: PackedScene = ResourceLoader.load("res://scenes/tabs/history_tab.tscn")
	var htab: Node = packed.instantiate()
	root.add_child(htab)
	htab.call(&"select_snapshot_for_preview", 0)

	var list: ItemList = htab.find_child("ChangedBeatsList", true, false) as ItemList
	var summary: Label = htab.find_child("DiffSummaryLabel", true, false) as Label
	var rich: RichTextLabel = htab.find_child("DiffRichText", true, false) as RichTextLabel
	var ch_btn: Button = htab.find_child("RestoreChapterBtn", true, false) as Button
	var beat_btn: Button = htab.find_child("RestoreBeatBtn", true, false) as Button

	check_fn.call(
		list != null and list.item_count == 4
		and summary != null and summary.text.contains("3"),
		"HistoryTab lists All Changes, Game Bible, and both modified chapters with summary count"
	)
	check_fn.call(
		rich != null and rich.text.contains("[lb]alpha]") and rich.text.contains("[lb]beta]")
		and ch_btn != null and not ch_btn.disabled,
		"HistoryTab renders escaped treatment diffs and enables Restore Chapter for non-beat edits"
	)

	htab.call(&"_on_changed_beat_selected", 1)
	check_fn.call(
		ch_btn != null and ch_btn.disabled and beat_btn != null and beat_btn.disabled,
		"HistoryTab disables Restore Chapter and Restore Beat when Game Bible section is selected"
	)

	htab.call(&"_on_changed_beat_selected", 2)
	check_fn.call(
		ch_btn != null and not ch_btn.disabled and beat_btn != null and beat_btn.disabled,
		"HistoryTab enables Restore Chapter when Chapter 1 treatment/structure section is selected"
	)

	htab.call(&"_on_restore_chapter_pressed")
	var after: Dictionary = data_store.call(&"load_project", pid)
	var a_ch1: Dictionary = (after["chapters"] as Array)[0]
	var a_ch2: Dictionary = (after["chapters"] as Array)[1]
	check_fn.call(
		str(a_ch1.get("story_text", "")) == "Treatment V1 [alpha]"
		and str(a_ch1.get("framework_id", "")) == "campbell"
		and str((a_ch1["propp"] as Dictionary).get("formula_string", "")) == "A B C"
		and absf(float((a_ch1["ref_board"] as Dictionary).get("zoom", 0.0)) - 2.0) < 0.01
		and str(a_ch2.get("story_text", "")) == "Chapter 2 V2"
		and str((after["bible"] as Dictionary).get("world", "")) == "World V2",
		"HistoryTab Restore Chapter restores Ch1 treatment+structure and preserves Bible, RefBoard, Ch2"
	)

	root.remove_child(htab)
	htab.free()
	data_store.call(&"delete_project", pid)
	data_store.call(&"set_active_project", prev_active)


## Verifies ScriptDiff compares script.title_page keys and beat coord, color_tag, and locked.
static func _test_title_page_and_beat_meta_diffs(check_fn: Callable) -> void:
	var base: Dictionary = ProjectSchemaCls.create_game_project("p_tp", "Title Diff")
	var target: Dictionary = base.duplicate(true)
	var tp_t: Dictionary = (target["script"] as Dictionary)["title_page"]
	tp_t["title"] = "Revised Title"
	tp_t["credit"] = "Created by"
	tp_t["author"] = "Ada"
	tp_t["screenplay_by"] = "Ada"
	tp_t["story_by"] = "Grace"
	tp_t["based_on"] = "Novel"
	tp_t["draft_date"] = "2026-12-25"
	tp_t["source"] = "Original"
	tp_t["contact"] = "ada@example.com"
	tp_t["copyright"] = "2026"
	tp_t["notes"] = "Line 1 [draft]\nLine 2"

	var tp_res: Dictionary = ScriptDiffCls.diff_projects(base, target)
	var tp_bb_en: String = ScriptDiffCls.format_project_diff_bbcode(tp_res, "en")
	var tp_bb_ru: String = ScriptDiffCls.format_project_diff_bbcode(tp_res, "ru")
	check_fn.call(
		bool(tp_res.get("has_title_page_changes", false))
		and int(tp_res.get("total_change_count", 0)) == 1
		and (tp_res.get("chapters_affected", []) as Array).is_empty()
		and tp_bb_en.contains("Title Page")
		and tp_bb_en.contains("Screenplay By")
		and tp_bb_en.contains("Draft Date")
		and tp_bb_en.contains("[lb]draft]")
		and tp_bb_ru.contains("Титульный лист")
		and tp_bb_ru.contains("Сценарий")
		and tp_bb_ru.contains("Дата черновика"),
		"ScriptDiff detects and formats all script.title_page edits in EN/RU"
	)

	var bm_base: Dictionary = ProjectSchemaCls.create_game_project("p_bm", "Beat Meta Diff")
	var bm_ch: Dictionary = (bm_base["chapters"] as Array)[0]
	((bm_ch["matrix"] as Dictionary)["cells"] as Dictionary)["a0_r0_c0"] = {
		"beat_uid": "b_1", "seq_code": "0100", "custom_title": "Scene",
		"beat_ids": [1], "notes": "SAME TEXT", "color_tag": "", "locked": false
	}
	(bm_base["script"] as Dictionary)["beat_scripts"] = {"ch_1::b_1": "SAME TEXT"}
	var bm_targ: Dictionary = bm_base.duplicate(true)
	var bm_cells_t: Dictionary = (
		((bm_targ["chapters"] as Array)[0] as Dictionary)["matrix"] as Dictionary
	)["cells"]
	var moved: Dictionary = (bm_cells_t["a0_r0_c0"] as Dictionary).duplicate(true)
	bm_cells_t.erase("a0_r0_c0")
	moved["color_tag"] = "#EF4444"
	moved["locked"] = true
	bm_cells_t["a0_r0_c1"] = moved

	var bm_res: Dictionary = ScriptDiffCls.diff_projects(bm_base, bm_targ)
	var bm_bb_en: String = ScriptDiffCls.format_project_diff_bbcode(bm_res, "en")
	var bm_bb_ru: String = ScriptDiffCls.format_project_diff_bbcode(bm_res, "ru")
	check_fn.call(
		int(bm_res.get("changed_beat_count", 0)) == 1
		and bm_bb_en.contains("Matrix Slot")
		and bm_bb_en.contains("a0_r0_c0") and bm_bb_en.contains("a0_r0_c1")
		and bm_bb_en.contains("Color Tag") and bm_bb_en.contains("#EF4444")
		and bm_bb_en.contains("Locked SEQ") and bm_bb_en.contains("true")
		and bm_bb_ru.contains("Ячейка матрицы")
		and bm_bb_ru.contains("Цветовой тег")
		and bm_bb_ru.contains("Закреплён SEQ"),
		"ScriptDiff detects and formats beat coord, color_tag, and locked changes in EN/RU"
	)


## Verifies apply_beat_restore handles full metadata restore, added-beat removal, and collisions.
static func _test_beat_restore_collision_metadata_and_added_removal(check_fn: Callable) -> void:
	var snap: Dictionary = ProjectSchemaCls.create_game_project(
		"p_br", "Beat Restore", "", 2, 2, 1
	)
	var snap_ch: Dictionary = (snap["chapters"] as Array)[0]
	var snap_cells: Dictionary = (snap_ch["matrix"] as Dictionary)["cells"]
	snap_cells["a0_r0_c0"] = {
		"beat_uid": "b_1", "seq_code": "1000", "custom_title": "Snap Title",
		"beat_ids": [1, 3], "synopsis": "Snap syn", "tags": ["intro"],
		"links": [{"target": "b_2", "label": "Next", "condition": ""}],
		"color_tag": "#22C55E", "locked": true, "notes": "SNAP SCRIPT",
		"entity_tags": {
			"character_ids": ["ent_1"], "location_ids": [], "item_ids": [], "enemy_ids": []
		}
	}
	(snap["script"] as Dictionary)["beat_scripts"] = {"ch_1::b_1": "SNAP SCRIPT"}

	var active: Dictionary = snap.duplicate(true)
	var act_ch: Dictionary = (active["chapters"] as Array)[0]
	var act_cells: Dictionary = (act_ch["matrix"] as Dictionary)["cells"]
	act_cells["a0_r0_c0"] = {
		"beat_uid": "b_1", "seq_code": "1099", "custom_title": "Edited Title",
		"beat_ids": [9], "synopsis": "Edited syn", "tags": ["boss"],
		"links": [], "color_tag": "#EF4444", "locked": false, "notes": "EDITED SCRIPT",
		"entity_tags": {
			"character_ids": [], "location_ids": ["ent_2"], "item_ids": [], "enemy_ids": []
		}
	}
	act_cells["a0_r0_c1"] = {
		"beat_uid": "b_added", "seq_code": "1010", "custom_title": "Added Card",
		"beat_ids": [5], "notes": "ADDED SCRIPT", "locked": false
	}
	(active["script"] as Dictionary)["beat_scripts"] = {
		"ch_1::b_1": "EDITED SCRIPT", "ch_1::b_added": "ADDED SCRIPT"
	}

	var restored_meta: Dictionary = ScriptDiffCls.apply_beat_restore(active, snap, "ch_1", "b_1")
	var rm_ch: Dictionary = (restored_meta["chapters"] as Array)[0]
	var rm_c0: Dictionary = ((rm_ch["matrix"] as Dictionary)["cells"] as Dictionary)["a0_r0_c0"]
	var rm_bs: Dictionary = (restored_meta["script"] as Dictionary)["beat_scripts"]
	check_fn.call(
		str(rm_c0.get("seq_code", "")) == "1000"
		and str(rm_c0.get("custom_title", "")) == "Snap Title"
		and str(rm_c0.get("synopsis", "")) == "Snap syn"
		and str(rm_c0.get("color_tag", "")) == "#22C55E"
		and bool(rm_c0.get("locked", false))
		and (rm_c0.get("beat_ids", []) as Array) == [1, 3]
		and str(rm_c0.get("notes", "")) == "SNAP SCRIPT"
		and str(rm_bs.get("ch_1::b_1", "")) == "SNAP SCRIPT",
		"apply_beat_restore restores full beat cell metadata and syncs notes + beat_scripts"
	)

	var removed_added: Dictionary = ScriptDiffCls.apply_beat_restore(
		active, snap, "ch_1", "b_added"
	)
	var ra_cells: Dictionary = (
		((removed_added["chapters"] as Array)[0] as Dictionary)["matrix"] as Dictionary
	)["cells"]
	var ra_bs: Dictionary = (removed_added["script"] as Dictionary)["beat_scripts"]
	check_fn.call(
		not ra_cells.has("a0_r0_c1") and not ra_bs.has("ch_1::b_added"),
		"apply_beat_restore removes newly added beat from matrix.cells and beat_scripts"
	)

	var occ_free: Dictionary = ProjectSchemaCls.create_game_project(
		"p_occ1", "Occ Free", "", 2, 2, 1
	)
	var of_cells: Dictionary = (
		((occ_free["chapters"] as Array)[0] as Dictionary)["matrix"] as Dictionary
	)["cells"]
	of_cells["a0_r0_c0"] = {
		"beat_uid": "b_other", "seq_code": "1050", "custom_title": "Occupant",
		"beat_ids": [4], "notes": "KEEP ME", "locked": false
	}
	var res_free: Dictionary = ScriptDiffCls.apply_beat_restore(occ_free, snap, "ch_1", "b_1")
	var rf_cells: Dictionary = (
		((res_free["chapters"] as Array)[0] as Dictionary)["matrix"] as Dictionary
	)["cells"]
	var rf_bs: Dictionary = (res_free["script"] as Dictionary)["beat_scripts"]
	check_fn.call(
		str((rf_cells["a0_r0_c0"] as Dictionary).get("beat_uid", "")) == "b_other"
		and rf_cells.has("a0_r0_c1")
		and str((rf_cells["a0_r0_c1"] as Dictionary).get("beat_uid", "")) == "b_1"
		and str(rf_bs.get("ch_1::b_1", "")) == "SNAP SCRIPT",
		"apply_beat_restore places deleted beat into first empty act slot without overwrite"
	)

	var occ_full: Dictionary = occ_free.duplicate(true)
	var full_mat: Dictionary = ((occ_full["chapters"] as Array)[0] as Dictionary)["matrix"]
	var full_cells: Dictionary = full_mat["cells"]
	full_cells["a0_r0_c1"] = {
		"beat_uid": "b_other2", "seq_code": "1060", "custom_title": "Occupant 2",
		"beat_ids": [6], "notes": "KEEP ME TOO", "locked": false
	}
	var res_full: Dictionary = ScriptDiffCls.apply_beat_restore(occ_full, snap, "ch_1", "b_1")
	var rfull_mat: Dictionary = ((res_full["chapters"] as Array)[0] as Dictionary)["matrix"]
	var rfull_cells: Dictionary = rfull_mat["cells"]
	var rfull_counts: Array = rfull_mat.get("act_slot_counts", [])
	check_fn.call(
		str((rfull_cells["a0_r0_c0"] as Dictionary).get("beat_uid", "")) == "b_other"
		and str((rfull_cells["a0_r0_c1"] as Dictionary).get("beat_uid", "")) == "b_other2"
		and rfull_cells.has("a0_r1_c0")
		and str((rfull_cells["a0_r1_c0"] as Dictionary).get("beat_uid", "")) == "b_1"
		and rfull_counts.size() >= 1 and int(rfull_counts[0]) == 3,
		"apply_beat_restore appends slot via BeatMatrixOps.add_slot_to_act when act is full"
	)

	var snap_far: Dictionary = ProjectSchemaCls.create_game_project(
		"p_far", "Far Slot", "", 2, 2, 1
	)
	var far_cells: Dictionary = (
		((snap_far["chapters"] as Array)[0] as Dictionary)["matrix"] as Dictionary
	)["cells"]
	far_cells["a0_r2_c1"] = {
		"beat_uid": "b_far", "seq_code": "1080", "custom_title": "Far Beat",
		"beat_ids": [8], "notes": "FAR TEXT", "locked": false
	}
	(snap_far["script"] as Dictionary)["beat_scripts"] = {"ch_1::b_far": "FAR TEXT"}
	var small_active: Dictionary = ProjectSchemaCls.create_game_project(
		"p_small", "Small Act", "", 2, 2, 1
	)
	var res_far: Dictionary = ScriptDiffCls.apply_beat_restore(
		small_active, snap_far, "ch_1", "b_far"
	)
	var rfar_mat: Dictionary = ((res_far["chapters"] as Array)[0] as Dictionary)["matrix"]
	var rfar_counts: Array = rfar_mat.get("act_slot_counts", [])
	check_fn.call(
		(rfar_mat["cells"] as Dictionary).has("a0_r2_c1")
		and rfar_counts.size() >= 1 and int(rfar_counts[0]) >= 6,
		"apply_beat_restore expands act_slot_counts when restored coord exceeds current slots"
	)


## Verifies HistoryTab displays title_page sections and flushes dirty editor edits before diffing.
static func _test_history_tab_title_page_and_active_flush(
	root: Node,
	data_store: Node,
	check_fn: Callable
) -> void:
	var prev_active: String = str(data_store.get(&"active_project_id"))
	var created: Dictionary = data_store.call(&"create_project", "TP Flush Proj", 1, 2, 2)
	var pid: String = str(created.get("id", ""))
	if pid.is_empty():
		check_fn.call(false, "Title page flush test project created")
		return
	var p1: Dictionary = data_store.call(&"load_project", pid)
	var ch1: Dictionary = (p1["chapters"] as Array)[0]
	((ch1["matrix"] as Dictionary)["cells"] as Dictionary)["a0_r0_c0"] = {
		"beat_uid": "b_1", "seq_code": "0100", "custom_title": "Opening",
		"beat_ids": [1], "notes": "BASE LINE", "locked": false
	}
	(p1["script"] as Dictionary)["beat_scripts"] = {"ch_1::b_1": "BASE LINE"}
	data_store.call(&"save_project", pid, p1, "", "")
	data_store.call(&"set_active_project", pid)

	var p2: Dictionary = data_store.call(&"load_project", pid)
	((p2["script"] as Dictionary)["title_page"] as Dictionary)["author"] = "Jane Writer"
	data_store.call(&"save_project", pid, p2, "Edit title page", "test")

	var stab_packed: PackedScene = ResourceLoader.load("res://scenes/tabs/screenplay_tab.tscn")
	var stab: Node = stab_packed.instantiate()
	var htab_packed: PackedScene = ResourceLoader.load("res://scenes/tabs/history_tab.tscn")
	var htab: Node = htab_packed.instantiate()
	root.add_child(stab)
	root.add_child(htab)

	htab.call(&"select_snapshot_for_preview", 0)
	var list: ItemList = htab.find_child("ChangedBeatsList", true, false) as ItemList
	var rich: RichTextLabel = htab.find_child("DiffRichText", true, false) as RichTextLabel
	var ch_btn: Button = htab.find_child("RestoreChapterBtn", true, false) as Button
	var beat_btn: Button = htab.find_child("RestoreBeatBtn", true, false) as Button
	var script_btn: Button = htab.find_child("RestoreScriptBtn", true, false) as Button
	check_fn.call(
		list != null and list.item_count == 2
		and rich != null and rich.text.contains("Jane Writer"),
		"HistoryTab lists Title Page section and renders title_page diff"
	)
	htab.call(&"_on_changed_beat_selected", 1)
	check_fn.call(
		ch_btn != null and ch_btn.disabled
		and beat_btn != null and beat_btn.disabled
		and script_btn != null and not script_btn.disabled,
		"HistoryTab disables Restore Chapter/Beat and keeps Restore Screenplay on Title Page"
	)

	var edit: TextEdit = stab.find_child("ScriptEdit", true, false) as TextEdit
	if edit != null:
		edit.text = "UNFLUSHED_ACTIVE_DIFF_LINE"
		stab.call(&"_mark_dirty", 3)
	htab.call(&"select_snapshot_for_preview", 0)
	var saw_flushed: bool = rich != null and rich.text.contains("UNFLUSHED_ACTIVE_DIFF_LINE")
	htab.call(&"_flush_pending_refresh")
	var no_loop: bool = not bool(htab.get(&"_refresh_queued"))
	check_fn.call(
		saw_flushed and no_loop,
		"HistoryTab._refresh_inspector flushes pending edits before active diff without looping"
	)

	root.remove_child(htab)
	htab.free()
	root.remove_child(stab)
	stab.free()
	data_store.call(&"delete_project", pid)
	data_store.call(&"set_active_project", prev_active)
