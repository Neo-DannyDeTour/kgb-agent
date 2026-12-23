## Headless verification checks for ScriptDiff, selective restore, undo flush, and locked SEQ.
extends RefCounted

const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")
const HistoryManagerCls = preload("res://scripts/data/history_manager.gd")
const ScriptDiffCls = preload("res://scripts/data/script_diff.gd")

const NEW_LOC_KEYS: Array[String] = [
	"history_inspector_hdr", "history_compare_lbl", "history_active_project",
	"history_all_changed_beats", "history_select_hint", "history_no_changes",
	"history_diff_summary_fmt", "history_restore_beat_btn", "history_restore_chapter_btn",
	"history_restore_script_btn", "history_restore_full_btn", "history_confirm_full_title",
	"history_confirm_full_body", "history_undo_action_btn", "history_undo_action_tip",
	"lock_seq_chk", "beat_lock_tip", "beat_unlock_tip"
]


## Runs all diff inspector, selective restore, undo coordination, and locked SEQ checks.
static func run_all(root: Node, data_store: Node, check_fn: Callable) -> void:
	_test_script_diff_and_bbcode(check_fn)
	_test_history_non_destructive_read(check_fn)
	_test_renumber_locked_seqs(check_fn)
	_test_lock_ui_controls(root, check_fn)
	_test_history_tab_and_selective_restore(root, data_store, check_fn)
	_test_history_tab_hidden_deferral_and_coalescing(root, data_store, check_fn)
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
		"beat_uid": "b2", "seq_code": "0110", "custom_title": "L1", "beat_ids": [2],
		"notes": "", "locked": true
	}
	cells["a0_r0_c2"] = {
		"beat_uid": "b3", "seq_code": "0155", "custom_title": "U2", "beat_ids": [3],
		"notes": "", "locked": false
	}
	cells["a0_r1_c0"] = {
		"beat_uid": "b4", "seq_code": "0125", "custom_title": "L2", "beat_ids": [4],
		"notes": "", "locked": true
	}
	ScreenplayModelCls.renumber_chapter_seqs(ch)
	var s0: String = str((cells["a0_r0_c0"] as Dictionary).get("seq_code", ""))
	var s1: String = str((cells["a0_r0_c1"] as Dictionary).get("seq_code", ""))
	var s2: String = str((cells["a0_r0_c2"] as Dictionary).get("seq_code", ""))
	var s3: String = str((cells["a0_r1_c0"] as Dictionary).get("seq_code", ""))
	check_fn.call(
		s1 == "0110" and s3 == "0125",
		"renumber_chapter_seqs preserves locked seq_codes (got %s, %s)" % [s1, s3]
	)
	check_fn.call(
		s0 == "0100" and s2 == "0120" and s0 != s1 and s2 != s1 and s2 != s3,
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
		"beat_ids": [1], "notes": "OLD BEAT 1 LINE", "locked": true
	}
	cells1["a0_r0_c1"] = {
		"beat_uid": "b_2", "seq_code": "0110", "custom_title": "Chase",
		"beat_ids": [2], "notes": "OLD BEAT 2 LINE", "locked": false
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
	(cells2["a0_r0_c0"] as Dictionary)["notes"] = "NEW BEAT 1 LINE"
	(cells2["a0_r0_c1"] as Dictionary)["notes"] = "NEW BEAT 2 LINE"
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
		and str(ab_c1.get("notes", "")) == "OLD BEAT 1 LINE"
		and str(ab_bs.get("ch_1::b_2", "")) == "NEW BEAT 2 LINE"
		and str((after_beat["bible"] as Dictionary).get("world", "")) == "World V2"
		and absf(float((ab_ch["ref_board"] as Dictionary).get("zoom", 0.0)) - 2.5) < 0.01
		and bool(ab_c1.get("locked", false)),
		"Selective beat restore updates beat_scripts+notes and preserves Bible, RefBoard, Beat 2, lock"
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
