## Unit tests and performance benchmarks for BeatLinksEditor.
extends SceneTree

const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")

var _ran: bool = false
var _passes: int = 0
var _failures: int = 0


func _process(_delta: float) -> bool:
	if _ran:
		return true
	_ran = true
	print("=== BeatLinksEditor Performance & Regression Test Suite ===")
	_test_canonicalize_target_and_first_match()
	_test_filter_debounce_and_dropdown_edge_cases()
	_test_collapse_expand_and_deferred_filter()
	_test_incremental_mutations_and_dynamic_indices()
	_test_deferred_zero_link_indexing_and_lazy_materialization()
	_test_dialog_single_pass_localization_and_language_switching()
	_bench_200_beats_15_links()
	_bench_dialog_open_200_beats()
	print("=== Summary: %d passed, %d failed ===" % [_passes, _failures])
	quit(0 if _failures == 0 else 1)
	return true


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passes += 1
		print("[PASS] %s" % msg)
	else:
		_failures += 1
		print("[FAIL] %s" % msg)


func _new_editor() -> VBoxContainer:
	var ed_gd: GDScript = ResourceLoader.load("res://scripts/ui/beat_links_editor.gd") as GDScript
	return ed_gd.new() as VBoxContainer


func _new_dialog() -> ConfirmationDialog:
	var dlg_gd: GDScript = ResourceLoader.load("res://scripts/ui/beat_slot_dialog.gd") as GDScript
	return dlg_gd.new() as ConfirmationDialog


## Verifies O(1) target canonicalization preserves exact, local, and first-match shorthand rules.
func _test_canonicalize_target_and_first_match() -> void:
	var proj: Dictionary = _make_multi_chapter_project()
	var ed: VBoxContainer = _new_editor()
	root.add_child(ed)

	var raw_links: Array[Dictionary] = [
		{"target": "ch_2::b_dup", "label": "Exact", "condition": ""},
		{"target": "b_local", "label": "Local", "condition": ""},
		{"target": "b_dup", "label": "LocalDup", "condition": ""},
		{"target": "0010", "label": "FirstSeq", "condition": ""},
		{"target": "b_only_ch2", "label": "CrossUid", "condition": ""},
		{"target": "ch_9::ghost", "label": "Missing", "condition": ""}
	]
	ed.call(&"setup", proj, "ch_1", "b_start", raw_links)
	var links: Array = ed.call(&"get_links")
	_check(links.size() == 6, "setup() preserves all 6 non-empty links")
	_check(
		str((links[0] as Dictionary).get("target", "")) == "ch_2::b_dup"
		and str((links[1] as Dictionary).get("target", "")) == "ch_1::b_local"
		and str((links[2] as Dictionary).get("target", "")) == "ch_1::b_dup"
		and str((links[3] as Dictionary).get("target", "")) == "ch_1::b_start"
		and str((links[4] as Dictionary).get("target", "")) == "ch_2::b_only_ch2"
		and str((links[5] as Dictionary).get("target", "")) == "ch_9::ghost",
		"_canonicalize_target resolves exact, local, first-match seq/uid, and keeps unknown keys"
	)

	# Verify shared StyleBoxFlat instances across rows.
	var entries: Array = ed.get(&"_row_entries") as Array
	var card0: PanelContainer = (entries[0] as Dictionary)["card"] as PanelContainer
	var card1: PanelContainer = (entries[1] as Dictionary)["card"] as PanelContainer
	var rm0: Button = (entries[0] as Dictionary)["rm_btn"] as Button
	var rm1: Button = (entries[1] as Dictionary)["rm_btn"] as Button
	_check(
		is_same(card0.get_theme_stylebox(&"panel"), card1.get_theme_stylebox(&"panel"))
		and is_same(rm0.get_theme_stylebox(&"normal"), rm1.get_theme_stylebox(&"normal"))
		and is_same(rm0.get_theme_stylebox(&"hover"), rm1.get_theme_stylebox(&"hover"))
		and is_same(rm0.get_theme_stylebox(&"focus"), rm1.get_theme_stylebox(&"focus")),
		"Link rows reuse cached panel and remove-button StyleBoxFlat resources"
	)

	root.remove_child(ed)
	ed.free()


## Verifies filter debouncing, setup() timer cancellation, out-of-tree fallback, and edge items.
func _test_filter_debounce_and_dropdown_edge_cases() -> void:
	var proj: Dictionary = _make_project_fixture(40)
	var ed: VBoxContainer = _new_editor()
	root.add_child(ed)

	var timer: Timer = ed.get(&"_filter_debounce_timer") as Timer
	_check(
		timer != null and timer.one_shot and is_equal_approx(timer.wait_time, 0.15),
		"BeatLinksEditor configures one-shot 0.15s _filter_debounce_timer"
	)

	var links: Array[Dictionary] = [
		{"target": "ch_1::b_5", "label": "Valid", "condition": ""},
		{"target": "ch_1::b_missing", "label": "Broken", "condition": ""}
	]
	ed.call(&"setup", proj, "ch_1", "b_0", links)
	var builds_after_setup: int = int(ed.get(&"_row_build_count"))
	var filter_edit: LineEdit = ed.get(&"_filter_edit") as LineEdit

	# Type 10 rapid keystrokes; timer should debounce without rebuilding rows.
	var seq_queries: Array[String] = [
		"b", "be", "bea", "beat", "beat ", "beat 3", "beat 35", "beat 3", "beat 39", "beat 39"
	]
	for q: String in seq_queries:
		filter_edit.text = q
		ed.call(&"_on_filter_changed", q)

	_check(
		not timer.is_stopped() and bool(ed.get(&"_filter_pending")),
		"_on_filter_changed starts debounce timer and marks filter pending"
	)
	_check(
		int(ed.get(&"_row_build_count")) == builds_after_setup,
		"10 filter keystrokes trigger zero row rebuilds"
	)

	# Commit debounce timeout and check dropdown contents.
	ed.call(&"_on_filter_debounce_timeout")
	_check(
		int(ed.get(&"_row_build_count")) == builds_after_setup
		and not bool(ed.get(&"_filter_pending")),
		"Filter debounce commit refreshes dropdowns in place with zero row rebuilds"
	)

	var entries: Array = ed.get(&"_row_entries") as Array
	var opt0: OptionButton = (entries[0] as Dictionary)["target_opt"] as OptionButton
	var opt1: OptionButton = (entries[1] as Dictionary)["target_opt"] as OptionButton
	var sel0_meta: String = str(opt0.get_item_metadata(opt0.selected))
	var sel0_text: String = opt0.get_item_text(opt0.selected)
	var sel1_meta: String = str(opt1.get_item_metadata(opt1.selected))
	var sel1_text: String = opt1.get_item_text(opt1.selected)
	_check(
		sel0_meta == "ch_1::b_5" and not sel0_text.begins_with("⚠"),
		"Out-of-filter valid target remains selected without missing-target warning"
	)
	_check(
		sel1_meta == "ch_1::b_missing" and sel1_text.begins_with("⚠"),
		"Missing target remains selected with missing-target warning item"
	)

	# Calling setup() while debounce timer is active must cancel timer and clear filter query.
	filter_edit.text = "beat 12"
	ed.call(&"_on_filter_changed", "beat 12")
	_check(not timer.is_stopped(), "Timer active before setup() reset check")
	ed.call(&"setup", proj, "ch_1", "b_1", links)
	_check(
		timer.is_stopped()
		and not bool(ed.get(&"_filter_pending"))
		and str(ed.get(&"_filter_query")).is_empty()
		and filter_edit.text.is_empty(),
		"setup() stops active debounce timer and clears _filter_query"
	)

	# Out-of-tree fallback applies filter immediately with zero row rebuilds.
	root.remove_child(ed)
	var builds_oob: int = int(ed.get(&"_row_build_count"))
	filter_edit.text = "beat 20"
	ed.call(&"_on_filter_changed", "beat 20")
	_check(
		str(ed.get(&"_filter_query")) == "beat 20"
		and int(ed.get(&"_row_build_count")) == builds_oob,
		"Out-of-tree _on_filter_changed applies filter immediately with zero row rebuilds"
	)
	ed.free()


## Verifies collapsing/expanding triggers zero row rebuilds and defers dropdown refreshes.
func _test_collapse_expand_and_deferred_filter() -> void:
	var proj: Dictionary = _make_project_fixture(30)
	var ed: VBoxContainer = _new_editor()
	root.add_child(ed)

	var links: Array[Dictionary] = [
		{"target": "ch_1::b_2", "label": "A", "condition": ""},
		{"target": "ch_1::b_3", "label": "B", "condition": ""}
	]
	ed.call(&"setup", proj, "ch_1", "b_0", links)
	var builds_before: int = int(ed.get(&"_row_build_count"))
	var body: VBoxContainer = ed.get(&"_body_vbox") as VBoxContainer

	ed.call(&"_on_toggle_pressed")
	_check(
		not body.visible and int(ed.get(&"_row_build_count")) == builds_before,
		"Collapsing hides body with zero row rebuilds"
	)

	# Commit a filter while collapsed; dropdown refresh should defer until expand.
	var filter_edit: LineEdit = ed.get(&"_filter_edit") as LineEdit
	filter_edit.text = "beat 25"
	ed.call(&"_on_filter_debounce_timeout")
	_check(
		bool(ed.get(&"_rows_dropdowns_dirty"))
		and int(ed.get(&"_row_build_count")) == builds_before,
		"Filter commit while collapsed marks dropdowns dirty with zero row rebuilds"
	)

	ed.call(&"_on_toggle_pressed")
	_check(
		body.visible
		and not bool(ed.get(&"_rows_dropdowns_dirty"))
		and int(ed.get(&"_row_build_count")) == builds_before,
		"Expanding refreshes dirty dropdowns in place with zero row rebuilds"
	)

	root.remove_child(ed)
	ed.free()


## Verifies incremental add/remove/move/update and dynamic button indices after reorder/remove.
func _test_incremental_mutations_and_dynamic_indices() -> void:
	var proj: Dictionary = _make_project_fixture(20)
	var ed: VBoxContainer = _new_editor()
	root.add_child(ed)

	var links: Array[Dictionary] = [
		{"target": "ch_1::b_1", "label": "First", "condition": "c1"},
		{"target": "ch_1::b_2", "label": "Second", "condition": "c2"},
		{"target": "ch_1::b_3", "label": "Third", "condition": "c3"}
	]
	ed.call(&"setup", proj, "ch_1", "b_0", links)
	var builds0: int = int(ed.get(&"_row_build_count"))

	# add_link builds exactly 1 row.
	ed.call(&"add_link", "ch_1::b_4", "Fourth", "c4")
	_check(
		int(ed.get(&"_row_build_count")) == builds0 + 1
		and (ed.call(&"get_links") as Array).size() == 4,
		"add_link() appends exactly 1 row without rebuilding existing rows"
	)

	# move_link builds 0 rows and syncs up/down disabled flags.
	var builds1: int = int(ed.get(&"_row_build_count"))
	ed.call(&"move_link", 0, 2)
	var entries_moved: Array = ed.get(&"_row_entries") as Array
	var up0: Button = (entries_moved[0] as Dictionary)["up_btn"] as Button
	var dn0: Button = (entries_moved[0] as Dictionary)["down_btn"] as Button
	var up_last: Button = (entries_moved[3] as Dictionary)["up_btn"] as Button
	var dn_last: Button = (entries_moved[3] as Dictionary)["down_btn"] as Button
	_check(
		int(ed.get(&"_row_build_count")) == builds1
		and up0.disabled and not dn0.disabled and not up_last.disabled and dn_last.disabled,
		"move_link() triggers zero row rebuilds and syncs reorder button disabled states"
	)

	# Simulate clicking the moved row's up_btn (now at index 2 -> moves to index 1).
	var moved_up: Button = (entries_moved[2] as Dictionary)["up_btn"] as Button
	moved_up.emit_signal(&"pressed")
	var after_btn_move: Array = ed.call(&"get_links")
	_check(
		str((after_btn_move[1] as Dictionary).get("label", "")) == "First"
		and int(ed.get(&"_row_build_count")) == builds1,
		"Clicking up_btn after move_link() resolves dynamic row index cleanly"
	)

	# Simulate editing moved row's label_edit (at index 1).
	var entries_e: Array = ed.get(&"_row_entries") as Array
	var lbl1: LineEdit = (entries_e[1] as Dictionary)["label_edit"] as LineEdit
	lbl1.text = "First Edited"
	lbl1.emit_signal(&"text_changed", "First Edited")
	var after_lbl: Array = ed.call(&"get_links")
	_check(
		str((after_lbl[1] as Dictionary).get("label", "")) == "First Edited",
		"Editing label_edit on moved row updates current index in _links"
	)

	# update_link_at builds 0 rows and updates widgets in place.
	ed.call(&"update_link_at", 1, "ch_1::b_10", "Updated", "c_upd")
	var lbl1_after: LineEdit = (entries_e[1] as Dictionary)["label_edit"] as LineEdit
	var cond1_after: LineEdit = (entries_e[1] as Dictionary)["cond_edit"] as LineEdit
	var opt1_after: OptionButton = (entries_e[1] as Dictionary)["target_opt"] as OptionButton
	_check(
		int(ed.get(&"_row_build_count")) == builds1
		and lbl1_after.text == "Updated"
		and cond1_after.text == "c_upd"
		and str(opt1_after.get_item_metadata(opt1_after.selected)) == "ch_1::b_10",
		"update_link_at() updates row controls in place with zero row rebuilds"
	)

	# remove_link_at builds 0 rows; then clicking rm_btn on shifted row removes right entry.
	ed.call(&"remove_link_at", 0)
	_check(
		int(ed.get(&"_row_build_count")) == builds1
		and (ed.call(&"get_links") as Array).size() == 3,
		"remove_link_at() triggers zero row rebuilds"
	)
	var entries_r: Array = ed.get(&"_row_entries") as Array
	# Row 0 is now the "Updated" link (previously index 1); click its rm_btn.
	var rm_btn0: Button = (entries_r[0] as Dictionary)["rm_btn"] as Button
	rm_btn0.emit_signal(&"pressed")
	var after_rm_click: Array = ed.call(&"get_links")
	_check(
		after_rm_click.size() == 2
		and str((after_rm_click[0] as Dictionary).get("label", "")) == "Third"
		and str((after_rm_click[1] as Dictionary).get("label", "")) == "Fourth",
		"Clicking rm_btn after remove_link_at() removes the shifted row without stale indices"
	)

	root.remove_child(ed)
	ed.free()


## Benchmarks 200 beats and 15 outgoing links across setup, 10 filter keys, toggles, and edits.
func _bench_200_beats_15_links() -> void:
	var proj: Dictionary = _make_project_fixture(200)
	var links: Array[Dictionary] = []
	for i: int in range(15):
		links.append({
			"target": "b_%d" % ((i + 1) * 10),
			"label": "Choice %d" % i,
			"condition": "flag_%d" % i
		})

	var ed: VBoxContainer = _new_editor()
	root.add_child(ed)

	var t0: int = Time.get_ticks_usec()
	ed.call(&"setup", proj, "ch_1", "b_0", links)
	var setup_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	var setup_builds: int = int(ed.get(&"_row_build_count"))

	var filter_edit: LineEdit = ed.get(&"_filter_edit") as LineEdit
	var queries: Array[String] = [
		"b", "be", "bea", "beat", "beat ", "beat 1", "beat 10", "beat 1", "beat 10", "beat 10"
	]
	var t1: int = Time.get_ticks_usec()
	for q: String in queries:
		filter_edit.text = q
		ed.call(&"_on_filter_changed", q)
	ed.call(&"_on_filter_debounce_timeout")
	var filter_ms: float = float(Time.get_ticks_usec() - t1) / 1000.0
	var filter_builds: int = int(ed.get(&"_row_build_count")) - setup_builds

	var b_pre_toggle: int = int(ed.get(&"_row_build_count"))
	var t2: int = Time.get_ticks_usec()
	for _i: int in range(6):
		ed.call(&"_on_toggle_pressed")
	var toggle_ms: float = float(Time.get_ticks_usec() - t2) / 1000.0
	var toggle_builds: int = int(ed.get(&"_row_build_count")) - b_pre_toggle

	var b_pre_mut: int = int(ed.get(&"_row_build_count"))
	var t3: int = Time.get_ticks_usec()
	ed.call(&"add_link", "ch_1::b_50", "Added", "cond_add")
	ed.call(&"move_link", 0, 5)
	ed.call(&"update_link_at", 3, "ch_1::b_75", "Updated", "cond_upd")
	ed.call(&"remove_link_at", 15)
	var mut_ms: float = float(Time.get_ticks_usec() - t3) / 1000.0
	var mut_builds: int = int(ed.get(&"_row_build_count")) - b_pre_mut

	print(
		"[BENCH] setup(200 beats, 15 links): %.2f ms | row_builds=%d" % [setup_ms, setup_builds]
	)
	print(
		"[BENCH] 10 filter keystrokes + commit: %.2f ms | row_builds=%d"
		% [filter_ms, filter_builds]
	)
	print(
		"[BENCH] 6 collapse/expand toggles: %.2f ms | row_builds=%d" % [toggle_ms, toggle_builds]
	)
	print(
		"[BENCH] 4 single-link mutations: %.2f ms | row_builds=%d" % [mut_ms, mut_builds]
	)

	_check(setup_builds == 15, "Benchmark setup builds exactly 15 rows")
	_check(filter_builds == 0, "Benchmark 10 filter keystrokes + commit trigger 0 row builds")
	_check(toggle_builds == 0, "Benchmark 6 collapse/expand toggles trigger 0 row builds")
	_check(
		mut_builds == 1,
		"Benchmark add/move/update/remove builds only 1 row (for add_link)"
	)

	root.remove_child(ed)
	ed.free()


## Verifies zero-link setup defers beat indexing and lazy demand matches eager results.
func _test_deferred_zero_link_indexing_and_lazy_materialization() -> void:
	var proj: Dictionary = _make_multi_chapter_project()
	var ch1: Dictionary = (proj["chapters"] as Array)[0]
	var c1: Dictionary = (ch1["matrix"] as Dictionary)["cells"]
	var cell_start: Dictionary = (c1["a0_r0_c0"] as Dictionary).duplicate(true)

	# Eager reference from a linked editor for exact parity comparison.
	var eager_ed: VBoxContainer = _new_editor()
	root.add_child(eager_ed)
	eager_ed.call(
		&"setup", proj, "ch_1", "b_start",
		[{"target": "ch_1::b_local", "label": "Ref", "condition": ""}]
	)
	var expected_opts: Array = eager_ed.call(&"get_target_options")
	root.remove_child(eager_ed)
	eager_ed.free()

	# 1. Opening BeatSlotDialog for a zero-link beat does 0 scans, 0 label passes, 0 dropdowns.
	var dlg: ConfirmationDialog = _new_dialog()
	root.add_child(dlg)
	var ed: VBoxContainer = dlg.get(&"_links_editor") as VBoxContainer
	var col_before: int = ScreenplayModelCls._collect_project_beats_calls
	var lbl_before: int = int(ed.get(&"_label_refresh_count"))
	var pop_before: int = int(ed.get(&"_dropdown_populate_count"))
	var bld_before: int = int(ed.get(&"_row_build_count"))

	dlg.call(&"open_for_cell", "a0_r0_c0", cell_start, "0010", [], ch1, proj)
	_check(
		ScreenplayModelCls._collect_project_beats_calls == col_before
		and int(ed.get(&"_label_refresh_count")) == lbl_before
		and int(ed.get(&"_dropdown_populate_count")) == pop_before
		and int(ed.get(&"_row_build_count")) == bld_before
		and bool(ed.get(&"_target_options_dirty")),
		"Opening BeatSlotDialog for a zero-link beat runs 0 scans, 0 label passes, 0 dropdowns"
	)

	# 2. Expanding collapsed links section materializes target options exactly once.
	ed.call(&"_on_toggle_pressed")
	var opts_after_expand: Array = ed.call(&"get_target_options")
	_check(
		ScreenplayModelCls._collect_project_beats_calls == col_before + 1
		and int(ed.get(&"_label_refresh_count")) == lbl_before + 1
		and not bool(ed.get(&"_target_options_dirty"))
		and opts_after_expand == expected_opts,
		"Expanding collapsed zero-link section lazily indexes once and matches eager options"
	)

	# 3. Calling get_target_options() on a fresh zero-link setup lazily indexes once.
	dlg.call(&"open_for_cell", "a0_r0_c0", cell_start, "0010", [], ch1, proj)
	var col_get: int = ScreenplayModelCls._collect_project_beats_calls
	var lbl_get: int = int(ed.get(&"_label_refresh_count"))
	var opts_first: Array = ed.call(&"get_target_options")
	var opts_second: Array = ed.call(&"get_target_options")
	_check(
		ScreenplayModelCls._collect_project_beats_calls == col_get + 1
		and int(ed.get(&"_label_refresh_count")) == lbl_get + 1
		and opts_first == expected_opts
		and opts_second == expected_opts,
		"get_target_options() lazily indexes once on zero-link beat and matches eager options"
	)

	# 4. Calling add_link() with empty target lazily indexes once and picks default next beat.
	dlg.call(&"open_for_cell", "a0_r0_c0", cell_start, "0010", [], ch1, proj)
	var col_add: int = ScreenplayModelCls._collect_project_beats_calls
	var lbl_add: int = int(ed.get(&"_label_refresh_count"))
	var pop_add: int = int(ed.get(&"_dropdown_populate_count"))
	ed.call(&"add_link")
	var added_links: Array = ed.call(&"get_links")
	_check(
		ScreenplayModelCls._collect_project_beats_calls == col_add + 1
		and int(ed.get(&"_label_refresh_count")) == lbl_add + 1
		and int(ed.get(&"_dropdown_populate_count")) == pop_add + 1
		and added_links.size() == 1
		and str((added_links[0] as Dictionary).get("target", "")) == "ch_1::b_local",
		"add_link() on zero-link beat lazily indexes once, picks default target, populates 1 row"
	)

	# 5. Calling add_link() with shorthand seq_code canonicalizes identically to eager setup.
	dlg.call(&"open_for_cell", "a0_r0_c0", cell_start, "0010", [], ch1, proj)
	ed.call(&"add_link", "0020", "BySeq", "")
	var seq_links: Array = ed.call(&"get_links")
	_check(
		seq_links.size() == 1
		and str((seq_links[0] as Dictionary).get("target", "")) == "ch_1::b_local",
		"add_link() with shorthand on zero-link beat canonicalizes target after lazy indexing"
	)

	dlg.hide()
	root.remove_child(dlg)
	dlg.free()


## Verifies single-pass dialog open for linked beats and live/hidden EN<->RU language switching.
func _test_dialog_single_pass_localization_and_language_switching() -> void:
	var ds: Node = root.get_node_or_null("/root/DataStore")
	var prev_lang: String = str(ds.get(&"language")) if ds != null else "en"
	if ds != null:
		ds.set(&"language", "en")

	var proj: Dictionary = _make_multi_chapter_project()
	var ch1: Dictionary = (proj["chapters"] as Array)[0]
	var c1: Dictionary = (ch1["matrix"] as Dictionary)["cells"]
	var cell_linked: Dictionary = (c1["a0_r0_c0"] as Dictionary).duplicate(true)
	cell_linked["color_tag"] = "red"
	cell_linked["links"] = [
		{"target": "ch_1::b_local", "label": "One", "condition": ""},
		{"target": "ch_2::b_only_ch2", "label": "Two", "condition": ""},
		{"target": "0030", "label": "Three", "condition": ""}
	]

	var dlg: ConfirmationDialog = _new_dialog()
	root.add_child(dlg)
	var ed: VBoxContainer = dlg.get(&"_links_editor") as VBoxContainer
	var col_before: int = ScreenplayModelCls._collect_project_beats_calls
	var lbl_before: int = int(ed.get(&"_label_refresh_count"))
	var pop_before: int = int(ed.get(&"_dropdown_populate_count"))
	var bld_before: int = int(ed.get(&"_row_build_count"))

	dlg.call(&"open_for_cell", "a0_r0_c0", cell_linked, "0010", [], ch1, proj)
	_check(
		ScreenplayModelCls._collect_project_beats_calls == col_before + 1
		and int(ed.get(&"_label_refresh_count")) == lbl_before + 1
		and int(ed.get(&"_dropdown_populate_count")) == pop_before + 3
		and int(ed.get(&"_row_build_count")) == bld_before + 3,
		"open_for_cell(3 links) runs 1 scan, 1 label pass, 3 dropdown populates, 3 row builds"
	)

	# Repeated apply_localization() with unchanged language skips label and dropdown rebuilds.
	var lbl_same: int = int(ed.get(&"_label_refresh_count"))
	var pop_same: int = int(ed.get(&"_dropdown_populate_count"))
	ed.call(&"apply_localization")
	_check(
		int(ed.get(&"_label_refresh_count")) == lbl_same
		and int(ed.get(&"_dropdown_populate_count")) == pop_same,
		"apply_localization() with unchanged locale skips label reformatting and dropdown rebuilds"
	)

	# Live EN -> RU switch while dialog is visible updates dialog, color option, and links editor.
	var en_title: String = dlg.title
	var color_opt: OptionButton = dlg.get(&"_color_option") as OptionButton
	var en_color_lbl: String = color_opt.get_item_text(color_opt.selected)
	var entries_en: Array = ed.get(&"_row_entries") as Array
	var opt0: OptionButton = (entries_en[0] as Dictionary)["target_opt"] as OptionButton
	var en_target_lbl: String = opt0.get_item_text(opt0.selected)
	var lbl_pre_ru: int = int(ed.get(&"_label_refresh_count"))
	var pop_pre_ru: int = int(ed.get(&"_dropdown_populate_count"))

	if ds != null:
		ds.set(&"language", "ru")
	dlg.call(&"_on_language_changed", "ru")
	var ru_title: String = dlg.title
	var ru_color_lbl: String = color_opt.get_item_text(color_opt.selected)
	var ru_target_lbl: String = opt0.get_item_text(opt0.selected)
	_check(
		ru_title != en_title
		and ru_color_lbl != en_color_lbl
		and en_target_lbl.begins_with("Ch 1 · ")
		and ru_target_lbl.begins_with("Гл. 1 · ")
		and int(ed.get(&"_label_refresh_count")) == lbl_pre_ru + 1
		and int(ed.get(&"_dropdown_populate_count")) == pop_pre_ru + 3,
		"Live EN->RU switch updates visible BeatSlotDialog, color dropdown, and BeatLinksEditor"
	)

	# Language switch while hidden marks dirty without redundant work and refreshes on next open.
	dlg.hide()
	var lbl_pre_hidden: int = int(ed.get(&"_label_refresh_count"))
	var pop_pre_hidden: int = int(ed.get(&"_dropdown_populate_count"))
	if ds != null:
		ds.set(&"language", "en")
	dlg.call(&"_on_language_changed", "en")
	_check(
		bool(dlg.get(&"_localization_dirty"))
		and int(ed.get(&"_label_refresh_count")) == lbl_pre_hidden
		and int(ed.get(&"_dropdown_populate_count")) == pop_pre_hidden,
		"Language switch while dialog is hidden marks _localization_dirty with zero child work"
	)

	var col_reopen: int = ScreenplayModelCls._collect_project_beats_calls
	var lbl_reopen: int = int(ed.get(&"_label_refresh_count"))
	var pop_reopen: int = int(ed.get(&"_dropdown_populate_count"))
	dlg.call(&"open_for_cell", "a0_r0_c0", cell_linked, "0010", [], ch1, proj)
	var entries_reopen: Array = ed.get(&"_row_entries") as Array
	var opt0_reopen: OptionButton = (entries_reopen[0] as Dictionary)["target_opt"] as OptionButton
	_check(
		not bool(dlg.get(&"_localization_dirty"))
		and dlg.title == en_title
		and opt0_reopen.get_item_text(opt0_reopen.selected).begins_with("Ch 1 · ")
		and ScreenplayModelCls._collect_project_beats_calls == col_reopen + 1
		and int(ed.get(&"_label_refresh_count")) == lbl_reopen + 1
		and int(ed.get(&"_dropdown_populate_count")) == pop_reopen + 3,
		"Next open_for_cell after hidden switch refreshes cleanly in single pass"
	)

	if ds != null:
		ds.set(&"language", prev_lang)
	dlg.hide()
	root.remove_child(dlg)
	dlg.free()


## Benchmarks BeatSlotDialog.open_for_cell on a 200-beat project for 0 links and 15 links.
func _bench_dialog_open_200_beats() -> void:
	var proj: Dictionary = _make_project_fixture(200)
	var ch0: Dictionary = (proj["chapters"] as Array)[0]
	var cells: Dictionary = (ch0["matrix"] as Dictionary)["cells"]
	var cell_zero: Dictionary = (cells["a0_r0_c0"] as Dictionary).duplicate(true)
	var cell_linked: Dictionary = (cells["a0_r0_c0"] as Dictionary).duplicate(true)
	var links15: Array[Dictionary] = []
	for i: int in range(15):
		links15.append({
			"target": "b_%d" % ((i + 1) * 10),
			"label": "Choice %d" % i,
			"condition": "flag_%d" % i
		})
	cell_linked["links"] = links15

	var dlg: ConfirmationDialog = _new_dialog()
	root.add_child(dlg)
	var ed: VBoxContainer = dlg.get(&"_links_editor") as VBoxContainer

	var c0: int = ScreenplayModelCls._collect_project_beats_calls
	var l0: int = int(ed.get(&"_label_refresh_count"))
	var p0: int = int(ed.get(&"_dropdown_populate_count"))
	var t0: int = Time.get_ticks_usec()
	dlg.call(&"open_for_cell", "a0_r0_c0", cell_zero, "0010", [], ch0, proj)
	var open0_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	var cols0: int = ScreenplayModelCls._collect_project_beats_calls - c0
	var lbls0: int = int(ed.get(&"_label_refresh_count")) - l0
	var pops0: int = int(ed.get(&"_dropdown_populate_count")) - p0

	var c1: int = ScreenplayModelCls._collect_project_beats_calls
	var l1: int = int(ed.get(&"_label_refresh_count"))
	var p1: int = int(ed.get(&"_dropdown_populate_count"))
	var t1: int = Time.get_ticks_usec()
	dlg.call(&"open_for_cell", "a0_r0_c0", cell_linked, "0010", [], ch0, proj)
	var open15_ms: float = float(Time.get_ticks_usec() - t1) / 1000.0
	var cols15: int = ScreenplayModelCls._collect_project_beats_calls - c1
	var lbls15: int = int(ed.get(&"_label_refresh_count")) - l1
	var pops15: int = int(ed.get(&"_dropdown_populate_count")) - p1

	print(
		"[BENCH] open_for_cell(200 beats, 0 links): %.2f ms | collects=%d | labels=%d | pops=%d"
		% [open0_ms, cols0, lbls0, pops0]
	)
	print(
		"[BENCH] open_for_cell(200 beats, 15 links): %.2f ms | collects=%d | labels=%d | pops=%d"
		% [open15_ms, cols15, lbls15, pops15]
	)
	_check(
		cols0 == 0 and lbls0 == 0 and pops0 == 0,
		"200-beat open_for_cell(0 links): 0 collects, 0 label passes, 0 dropdown populates"
	)
	_check(
		cols15 == 1 and lbls15 == 1 and pops15 == 15,
		"200-beat open_for_cell(15 links): 1 collect, 1 label pass, 15 dropdown populates"
	)

	dlg.hide()
	root.remove_child(dlg)
	dlg.free()


func _make_project_fixture(beat_count: int) -> Dictionary:
	var proj: Dictionary = ProjectSchemaCls.create_game_project(
		"bl_perf_%d" % beat_count, "BeatLinks Perf", "Ch 1"
	)
	var ch0: Dictionary = (proj["chapters"] as Array)[0]
	var cells: Dictionary = (ch0["matrix"] as Dictionary)["cells"]
	for i: int in range(beat_count):
		var uid: String = "b_%d" % i
		var coord: String = "a0_r%d_c%d" % [i / 12, i % 12]
		cells[coord] = {
			"beat_uid": uid,
			"seq_code": "%04d" % ((i + 1) * 10),
			"custom_title": "Beat %d" % i,
			"beat_ids": [1]
		}
	return proj


func _make_multi_chapter_project() -> Dictionary:
	var proj: Dictionary = ProjectSchemaCls.create_game_project(
		"bl_multi", "BeatLinks Multi", "Ch 1"
	)
	var ch1: Dictionary = (proj["chapters"] as Array)[0]
	var c1: Dictionary = (ch1["matrix"] as Dictionary)["cells"]
	c1["a0_r0_c0"] = {
		"beat_uid": "b_start", "seq_code": "0010", "custom_title": "Start", "beat_ids": [1]
	}
	c1["a0_r0_c1"] = {
		"beat_uid": "b_local", "seq_code": "0020", "custom_title": "Local", "beat_ids": [1]
	}
	c1["a0_r0_c2"] = {
		"beat_uid": "b_dup", "seq_code": "0030", "custom_title": "Dup Ch1", "beat_ids": [1]
	}
	var ch2: Dictionary = ProjectSchemaCls.create_chapter(2, "Ch 2")
	ch2["id"] = "ch_2"
	var c2: Dictionary = (ch2["matrix"] as Dictionary)["cells"]
	c2["a0_r0_c0"] = {
		"beat_uid": "b_dup", "seq_code": "0010", "custom_title": "Dup Ch2", "beat_ids": [1]
	}
	c2["a0_r0_c1"] = {
		"beat_uid": "b_only_ch2", "seq_code": "0040", "custom_title": "Ch2 Only", "beat_ids": [1]
	}
	(proj["chapters"] as Array).append(ch2)
	return proj
