## Headless regression test and benchmark for Propp parser caching and Propp Lab deduplication.
extends SceneTree

const ParserCls = preload("res://scripts/ui/propp_formula_parser.gd")
const PROPP_LAB_SCENE_PATH: String = "res://scenes/tabs/propp_lab_tab.tscn"
const SAMPLE_FORMULA: String = (
	"Move 1: α β³ γ¹ δ¹ A⁹ x3 B⁵ C ↑ D¹ E¹ F¹ H¹ I¹ K⁴ ↓ Pr¹ Rs¹ | "
	+ "Move 2: § M N Q T³ U W*"
)

var _data_store: Node = null
var _events: Node = null
var _ran: bool = false
var _passes: int = 0
var _failures: int = 0


func _initialize() -> void:
	_data_store = root.get_node_or_null("DataStore")
	_events = root.get_node_or_null("Events")


func _process(_delta: float) -> bool:
	if _ran:
		return true
	_ran = true
	if _data_store == null or _events == null:
		print("[ERROR] Required autoloads missing")
		quit(1)
		return true

	_run_regression_checks()
	_run_benchmarks()
	print("=== Propp Perf Summary: %d passed, %d failed ===" % [_passes, _failures])
	quit(0 if _failures == 0 else 1)
	return true


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passes += 1
		print("[PASS] %s" % msg)
	else:
		_failures += 1
		print("[FAIL] %s" % msg)


func _get_fallback_map() -> Dictionary:
	var ds_script: Variant = _data_store.get_script()
	if ds_script is GDScript:
		var consts: Dictionary = (ds_script as GDScript).get_script_constant_map()
		var fb_var: Variant = consts.get("PROPP_SYMBOL_FALLBACK")
		if fb_var is Dictionary:
			return fb_var as Dictionary
	return {}


func _run_regression_checks() -> void:
	print("=== Propp Parser & Propp Lab Regression Checks ===")
	var prev_lang: String = str(_data_store.get(&"language"))
	_data_store.set(&"language", "en")
	var propp_d: Dictionary = _data_store.get(&"propp_data") as Dictionary
	var fallback: Dictionary = _get_fallback_map()
	_check(fallback.size() == 41, "Resolved DataStore.PROPP_SYMBOL_FALLBACK (41 entries)")

	_check_tab_mount_and_regex_counts(propp_d, fallback)
	_check_cache_isolation_and_clear(propp_d, fallback)
	_check_worked_example_segment_dedupe()
	_check_formula_and_search_debounce()
	_check_func_card_cache_and_filter()
	_data_store.set(&"language", prev_lang)


## Verifies ProppLabTab mount invokes refresh_locale() once, builds tables once, and compiles 3 rx.
func _check_tab_mount_and_regex_counts(propp_d: Dictionary, fallback: Dictionary) -> void:
	ParserCls.clear_cache()
	var rx_before: int = ParserCls._regex_compile_count
	var lk_before: int = ParserCls._lookup_build_count
	var st_before: int = ParserCls._subtype_build_count

	var packed: PackedScene = ResourceLoader.load(PROPP_LAB_SCENE_PATH) as PackedScene
	var lab: Node = packed.instantiate()
	root.add_child(lab)

	var palette: Node = lab.call(&"get_palette_panel") as Node
	var refresh_cnt: int = int(palette.get(&"_refresh_locale_count"))
	var rx_delta: int = ParserCls._regex_compile_count - rx_before
	var lk_delta: int = ParserCls._lookup_build_count - lk_before
	var st_delta: int = ParserCls._subtype_build_count - st_before

	_check(
		refresh_cnt == 1,
		"ProppLabTab mount invokes ProppPalettePanel.refresh_locale() once (got %d)" % refresh_cnt
	)
	_check(
		lk_delta == 1 and st_delta == 1,
		"ProppLabTab mount builds lookup & subtype tables once (lk=%d, st=%d)" % [lk_delta, st_delta]
	)
	_check(
		ParserCls._regex_compile_count <= 3 and rx_delta <= 3,
		"ProppFormulaParser compiles at most 3 RegEx objects total (total=%d, delta=%d)" % [
			ParserCls._regex_compile_count, rx_delta
		]
	)

	# Repeated calls via DataStore.Tools.parse_propp_formula share the mount cache entry.
	var ds_script: GDScript = _data_store.get_script() as GDScript
	var tools_cls: GDScript = ds_script.get_script_constant_map().get("Tools") as GDScript
	var lk_mid: int = ParserCls._lookup_build_count
	var st_mid: int = ParserCls._subtype_build_count
	var rx_mid: int = ParserCls._regex_compile_count
	for _i: int in range(25):
		tools_cls.call(&"parse_propp_formula", SAMPLE_FORMULA, "en")
	_check(
		ParserCls._lookup_build_count == lk_mid
		and ParserCls._subtype_build_count == st_mid
		and ParserCls._regex_compile_count == rx_mid,
		"DataStore.Tools.parse_propp_formula reuses ProppLabTab cached tables and RegExes"
	)

	# Repeated direct parse()/describe_token() calls with matching inputs also hit cache.
	ParserCls.parse(SAMPLE_FORMULA, fallback, propp_d, "en")
	var lk_direct: int = ParserCls._lookup_build_count
	var st_direct: int = ParserCls._subtype_build_count
	var rx_direct: int = ParserCls._regex_compile_count
	for _i: int in range(25):
		ParserCls.parse(SAMPLE_FORMULA, fallback, propp_d, "en")
		ParserCls.describe_token("β³", fallback, propp_d, "en")
	_check(
		ParserCls._lookup_build_count == lk_direct
		and ParserCls._subtype_build_count == st_direct
		and ParserCls._regex_compile_count == rx_direct,
		"Repeated parse()/describe_token() calls reuse cached tables and RegExes"
	)

	root.remove_child(lab)
	lab.free()


## Verifies EN/RU switching, custom fallback/propp_data isolation, and clear_cache().
func _check_cache_isolation_and_clear(propp_d: Dictionary, fallback: Dictionary) -> void:
	ParserCls.clear_cache()
	var en_out: String = ParserCls.describe_token("A⁹", fallback, propp_d, "en")
	var ru_out: String = ParserCls.describe_token("A⁹", fallback, propp_d, "ru")
	_check(
		en_out.contains("Expulsion") and ru_out.contains("Изгнание") and en_out != ru_out,
		"Switching lang between EN and RU returns localized results without stale cache hits"
	)

	var custom_fb: Dictionary = {"A": {"name": "CustomVillainy", "beats": [7]}}
	var custom_pd: Dictionary = {
		"functions": [{
			"symbol": "A",
			"name": "CustomFnName",
			"name_ru": "ПользовательскаяФункция",
			"subtype_details": [{"code": "A⁹", "en": "CustomSubtypeEN", "ru": "СвойПодтипRU"}]
		}]
	}
	var custom_en: Dictionary = ParserCls.parse("A⁹", custom_fb, custom_pd, "en")
	var custom_ru: Dictionary = ParserCls.parse("A⁹", custom_fb, custom_pd, "ru")
	var c_en_lines: Array = custom_en.get("outline_lines", []) as Array
	var c_ru_lines: Array = custom_ru.get("outline_lines", []) as Array
	var c_en_txt: String = "\n".join(PackedStringArray(c_en_lines))
	var c_ru_txt: String = "\n".join(PackedStringArray(c_ru_lines))
	_check(
		c_en_txt.contains("CustomFnName") and c_en_txt.contains("CustomSubtypeEN")
		and c_ru_txt.contains("ПользовательскаяФункция") and c_ru_txt.contains("СвойПодтипRU"),
		"Custom fallback_map and propp_data bypass default cache entries cleanly"
	)

	var lk_before_clear: int = ParserCls._lookup_build_count
	var st_before_clear: int = ParserCls._subtype_build_count
	ParserCls.clear_cache()
	ParserCls.describe_token("A⁹", fallback, propp_d, "en")
	_check(
		ParserCls._lookup_build_count == lk_before_clear + 1
		and ParserCls._subtype_build_count == st_before_clear + 1,
		"ProppFormulaParser.clear_cache() resets cached lookup tables cleanly"
	)


## Verifies worked-example loading decodes each segment once and _highlight_segment reuses it.
func _check_worked_example_segment_dedupe() -> void:
	var packed: PackedScene = ResourceLoader.load(PROPP_LAB_SCENE_PATH) as PackedScene
	var lab: Node = packed.instantiate()
	root.add_child(lab)

	var calls_before: int = ParserCls._describe_token_call_count
	lab.call(&"_switch_sub_view", 1)
	var segs: Array = lab.get(&"_active_segments") as Array
	var calls_after_load: int = ParserCls._describe_token_call_count
	var load_calls: int = calls_after_load - calls_before
	_check(
		not segs.is_empty() and load_calls == segs.size(),
		"Loading worked example calls describe_token() once per segment (segs=%d, calls=%d)" % [
			segs.size(), load_calls
		]
	)

	var calls_before_hl: int = ParserCls._describe_token_call_count
	for i: int in range(segs.size()):
		lab.call(&"_highlight_segment", i)
	var hl_calls: int = ParserCls._describe_token_call_count - calls_before_hl
	_check(
		hl_calls == 0,
		"_highlight_segment() reuses cached decoded text with 0 describe_token() calls (got %d)"
		% hl_calls
	)

	var detail_rich: RichTextLabel = lab.get_node_or_null(
		"MainVBox/SubViewTabs/ExamplesView/SegmentDetailPanel/SegmentDetailRich"
	) as RichTextLabel
	var en_detail: String = detail_rich.text if detail_rich != null else ""

	_data_store.set(&"language", "ru")
	var calls_before_ru: int = ParserCls._describe_token_call_count
	lab.call(&"_on_language_changed", "ru")
	var ru_segs: Array = lab.get(&"_active_segments") as Array
	var ru_detail: String = detail_rich.text if detail_rich != null else ""
	var calls_before_ru_hl: int = ParserCls._describe_token_call_count
	for i: int in range(ru_segs.size()):
		lab.call(&"_highlight_segment", i)
	var ru_hl_calls: int = ParserCls._describe_token_call_count - calls_before_ru_hl
	_check(
		ru_hl_calls == 0 and not en_detail.is_empty() and not ru_detail.is_empty()
		and en_detail != ru_detail and ParserCls._describe_token_call_count > calls_before_ru,
		"Language switch re-decodes segments once in RU and _highlight_segment() reuses them"
	)

	_data_store.set(&"language", "en")
	root.remove_child(lab)
	lab.free()


## Verifies formula bar and worked-example search debounce timers and immediate programmatic flush.
func _check_formula_and_search_debounce() -> void:
	var packed: PackedScene = ResourceLoader.load(PROPP_LAB_SCENE_PATH) as PackedScene
	var lab: Node = packed.instantiate()
	root.add_child(lab)
	var palette: Node = lab.call(&"get_palette_panel") as Node

	var f_timer_v: Variant = palette.get(&"_formula_debounce_timer")
	var f_timer: Timer = f_timer_v as Timer
	_check(
		f_timer != null and f_timer.one_shot and f_timer.wait_time >= 0.12
		and f_timer.wait_time <= 0.15,
		"ProppPalettePanel configures 120-150ms one-shot formula debounce Timer"
	)

	palette.call(&"set_formula", "α")
	var formula_edit: LineEdit = palette.get(&"_formula_edit") as LineEdit
	formula_edit.text = "α A¹ W*"
	palette.call(&"_on_formula_text_changed", formula_edit.text)
	var res_during: Dictionary = palette.get(&"_last_parse_result") as Dictionary
	_check(
		str(res_during.get("formula_string", "")) == "α" and not f_timer.is_stopped(),
		"Formula keystroke debounces instead of immediately re-parsing"
	)

	# Send to Studio must flush pending debounced formula edits before emitting.
	var emitted: Dictionary = {"formula": ""}
	var cb: Callable = func(
		_beats: Array[int], _fw_id: String, _note: String, payload: Dictionary
	) -> void:
		emitted["formula"] = str(payload.get("formula_string", ""))
	_events.connect(&"send_formula_to_studio", cb)
	palette.call(&"_on_send_to_studio_pressed")
	if _events.is_connected(&"send_formula_to_studio", cb):
		_events.disconnect(&"send_formula_to_studio", cb)
	_check(
		str(emitted["formula"]) == "α A¹ W*" and f_timer.is_stopped(),
		"Send to Studio flushes pending formula debounce before emitting"
	)

	# Clear flushes immediately and cancels any pending debounce.
	formula_edit.text = "α B¹"
	palette.call(&"_on_formula_text_changed", formula_edit.text)
	palette.call(&"_on_clear_formula_pressed")
	var res_cleared: Dictionary = palette.get(&"_last_parse_result") as Dictionary
	_check(
		str(res_cleared.get("formula_string", "")) == "" and f_timer.is_stopped(),
		"Clear formula flushes immediately and cancels pending debounce"
	)

	# Worked-example search debounce and immediate dropdown selection.
	lab.call(&"_switch_sub_view", 1)
	var s_timer_v: Variant = lab.get(&"_example_search_debounce_timer")
	var s_timer: Timer = s_timer_v as Timer
	_check(
		s_timer != null and s_timer.one_shot and s_timer.wait_time >= 0.12
		and s_timer.wait_time <= 0.15,
		"ProppLabTab configures 120-150ms one-shot example search debounce Timer"
	)
	var search_edit: LineEdit = lab.get(&"_example_search_edit") as LineEdit
	var ex_opt: OptionButton = lab.get(&"_example_option") as OptionButton
	var initial_count: int = ex_opt.item_count
	search_edit.text = "zzzz_nonexistent_query"
	lab.call(&"_on_example_filter_changed", search_edit.text)
	_check(
		ex_opt.item_count == initial_count and not s_timer.is_stopped(),
		"Worked-example search keystroke debounces instead of immediately rebuilding"
	)
	lab.call(&"_on_example_search_debounce_timeout")
	_check(
		ex_opt.item_count == 0,
		"Worked-example search debounce timeout applies filter"
	)

	root.remove_child(lab)
	lab.free()


## Verifies ProppPalettePanel function card caching, shared StyleBoxFlats, debounce, and locale.
func _check_func_card_cache_and_filter() -> void:
	var packed: PackedScene = ResourceLoader.load(PROPP_LAB_SCENE_PATH) as PackedScene
	var lab: Node = packed.instantiate()
	root.add_child(lab)
	var palette: Node = lab.call(&"get_palette_panel") as Node
	var funcs_vbox: VBoxContainer = palette.get(&"_funcs_vbox") as VBoxContainer
	var search_edit: LineEdit = palette.get(&"_func_search_edit") as LineEdit
	var phase_opt: OptionButton = palette.get(&"_phase_option") as OptionButton
	var timer: Timer = palette.get(&"_func_search_debounce_timer") as Timer

	_check(
		timer != null and timer.one_shot and absf(timer.wait_time - 0.12) < 0.001,
		"ProppPalettePanel configures 120ms one-shot function search debounce Timer"
	)

	var initial_ids: Array[int] = _snapshot_child_ids(funcs_vbox)
	var init_vis: int = int(palette.call(&"get_func_card_count"))
	_check(
		initial_ids.size() == 32 and init_vis == 32,
		"ProppPalettePanel pre-builds all 32 visible function cards (total=%d, visible=%d)" % [
			initial_ids.size(), init_vis
		]
	)

	# Typing debounces at 120ms instead of applying synchronously.
	search_edit.text = "villain"
	palette.call(&"_on_func_filter_changed", search_edit.text)
	_check(
		int(palette.call(&"get_func_card_count")) == 32 and not timer.is_stopped(),
		"Function search keystroke debounces instead of immediately filtering"
	)

	# Debounce timeout toggles visibility without recreating card nodes.
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	palette.call(&"_on_func_search_debounce_timeout")
	var orphans_after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var villain_vis: int = int(palette.call(&"get_func_card_count"))
	var ids_after_search: Array[int] = _snapshot_child_ids(funcs_vbox)
	_check(
		villain_vis > 0 and villain_vis < 32 and ids_after_search == initial_ids
		and orphans_after == orphans_before,
		"Search filter reuses all 32 card instances with 0 node allocations (visible=%d)"
		% villain_vis
	)

	# Non-matching query yields 0 visible cards while keeping all 32 cached.
	search_edit.text = "zzzz_nonexistent_query"
	palette.call(&"_on_func_search_debounce_timeout")
	_check(
		int(palette.call(&"get_func_card_count")) == 0
		and _snapshot_child_ids(funcs_vbox) == initial_ids,
		"Non-matching search hides all cards (get_func_card_count == 0) while reusing nodes"
	)

	# Clear search and start a pending debounce, then verify phase dropdown stops timer immediately.
	search_edit.text = ""
	palette.call(&"_on_func_filter_changed", "")
	phase_opt.select(2)
	palette.call(&"_on_phase_selected", 2)
	var phase_vis: int = int(palette.call(&"get_func_card_count"))
	_check(
		timer.is_stopped() and phase_vis > 0 and phase_vis < 32
		and _snapshot_child_ids(funcs_vbox) == initial_ids,
		"Phase dropdown stops search timer and filters immediately reusing cards (visible=%d)"
		% phase_vis
	)

	# Legend phase toggle also stops a pending search timer and filters immediately.
	search_edit.text = "donor"
	palette.call(&"_on_func_filter_changed", "donor")
	palette.call(&"_on_legend_phase_pressed", "Donor Sequence")
	var legend_vis: int = int(palette.call(&"get_func_card_count"))
	_check(
		timer.is_stopped() and legend_vis > 0 and legend_vis < 32
		and _snapshot_child_ids(funcs_vbox) == initial_ids,
		"Legend phase chip stops search timer and filters immediately reusing cards (visible=%d)"
		% legend_vis
	)

	# Reset filters to verify shared cached StyleBoxFlat resources across same-phase cards.
	search_edit.text = ""
	palette.call(&"_on_legend_phase_pressed", "Donor Sequence")
	var func_cards: Dictionary = palette.get(&"_func_cards") as Dictionary
	var card_b: PanelContainer = func_cards.get("β") as PanelContainer
	var card_g: PanelContainer = func_cards.get("γ") as PanelContainer
	var norm_b: StyleBox = card_b.get_theme_stylebox(&"panel") if card_b != null else null
	var norm_g: StyleBox = card_g.get_theme_stylebox(&"panel") if card_g != null else null
	_check(
		norm_b != null and is_same(norm_b, norm_g),
		"Same-phase function cards share cached normal StyleBoxFlat instance"
	)

	palette.call(&"select_symbol_preview", "β")
	var act_b: StyleBox = card_b.get_theme_stylebox(&"panel")
	palette.call(&"select_symbol_preview", "γ")
	var act_g: StyleBox = card_g.get_theme_stylebox(&"panel")
	_check(
		act_b != null and is_same(act_b, act_g) and not is_same(act_b, norm_b)
		and is_same(card_b.get_theme_stylebox(&"panel"), norm_b),
		"Active and normal StyleBoxFlat styles are cached and reused across selections"
	)

	# Selecting a hidden card updates its style safely without scrolling a hidden node.
	search_edit.text = "zzzz_nonexistent_query"
	palette.call(&"_on_func_search_debounce_timeout")
	palette.call(&"select_symbol_preview", "β")
	_check(
		not card_b.visible and is_same(card_b.get_theme_stylebox(&"panel"), act_b),
		"select_symbol_preview safely styles a hidden card without errors"
	)

	# refresh_locale rebuilds localized text, re-applies active filters, and keeps selection style.
	search_edit.text = "villain"
	palette.call(&"_on_func_search_debounce_timeout")
	var en_header: String = _get_card_header_text(func_cards.get("A") as PanelContainer)
	var vis_before_loc: int = int(palette.call(&"get_func_card_count"))
	palette.call(&"select_symbol_preview", "A")
	_data_store.set(&"language", "ru")
	palette.call(&"refresh_locale")
	var ru_cards: Dictionary = palette.get(&"_func_cards") as Dictionary
	var ru_card_a: PanelContainer = ru_cards.get("A") as PanelContainer
	var ru_header: String = _get_card_header_text(ru_card_a)
	var vis_after_loc: int = int(palette.call(&"get_func_card_count"))
	var act_styles: Dictionary = palette.get(&"_func_card_active_styles") as Dictionary
	var comp_act: StyleBox = act_styles.get("Complication") as StyleBox
	_check(
		not en_header.is_empty() and not ru_header.is_empty() and en_header != ru_header
		and vis_after_loc == vis_before_loc and ru_card_a != null
		and is_same(ru_card_a.get_theme_stylebox(&"panel"), comp_act),
		"refresh_locale rebuilds RU card text, re-applies filter, and preserves selection highlight"
	)
	_data_store.set(&"language", "en")

	# Outside scene tree, _on_func_filter_changed applies synchronously.
	var palette_cls: GDScript = ResourceLoader.load(
		"res://scripts/ui/propp_palette_panel.gd"
	) as GDScript
	var detached: Node = palette_cls.new() as Node
	detached.call(&"refresh_locale")
	var det_search: LineEdit = detached.get(&"_func_search_edit") as LineEdit
	det_search.text = "villain"
	detached.call(&"_on_func_filter_changed", "villain")
	var det_vis: int = int(detached.call(&"get_func_card_count"))
	_check(
		det_vis > 0 and det_vis < 32,
		"Detached ProppPalettePanel applies _on_func_filter_changed synchronously (visible=%d)"
		% det_vis
	)
	detached.free()

	root.remove_child(lab)
	lab.free()


func _snapshot_child_ids(container: Node) -> Array[int]:
	var ids: Array[int] = []
	for child: Node in container.get_children():
		ids.append(child.get_instance_id())
	return ids


func _get_card_header_text(card: PanelContainer) -> String:
	if card == null or card.get_child_count() == 0:
		return ""
	var vbox: Node = card.get_child(0)
	if vbox == null or vbox.get_child_count() == 0:
		return ""
	var hdr: Label = vbox.get_child(0) as Label
	return hdr.text if hdr != null else ""


func _run_benchmarks() -> void:
	print("=== Propp Parser & Propp Lab Benchmark ===")
	var propp_d: Dictionary = _data_store.get(&"propp_data") as Dictionary
	var fallback: Dictionary = _get_fallback_map()
	ParserCls.clear_cache()

	var t_mount0: int = Time.get_ticks_usec()
	var packed: PackedScene = ResourceLoader.load(PROPP_LAB_SCENE_PATH) as PackedScene
	var lab: Node = packed.instantiate()
	root.add_child(lab)
	var mount_ms: float = float(Time.get_ticks_usec() - t_mount0) / 1000.0
	print("[BENCH] ProppLabTab mount (Tab 0): %.2f ms" % mount_ms)

	var t_tab1_0: int = Time.get_ticks_usec()
	lab.call(&"_switch_sub_view", 1)
	var tab1_ms: float = float(Time.get_ticks_usec() - t_tab1_0) / 1000.0
	print("[BENCH] ProppLabTab switch to Tab 1 (Worked Examples): %.2f ms" % tab1_ms)

	# Benchmark ProppPalettePanel function card filtering across 200 repeated queries.
	var palette: Node = lab.call(&"get_palette_panel") as Node
	var func_search: LineEdit = palette.get(&"_func_search_edit") as LineEdit
	var queries: Array[String] = [
		"", "v", "vi", "vil", "vill", "villain", "donor", "герой", "magic", ""
	]
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var objs_before: int = int(Performance.get_monitor(Performance.OBJECT_COUNT))
	var t_filt0: int = Time.get_ticks_usec()
	var vis_sum: int = 0
	for _r: int in range(20):
		for q: String in queries:
			func_search.text = q
			palette.call(&"_on_func_search_debounce_timeout")
			vis_sum += int(palette.call(&"get_func_card_count"))
	var filt_ms: float = float(Time.get_ticks_usec() - t_filt0) / 1000.0
	var orphan_delta: int = (
		int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) - orphans_before
	)
	var obj_delta: int = int(Performance.get_monitor(Performance.OBJECT_COUNT)) - objs_before
	var bench_fmt: String = (
		"[BENCH] ProppPalettePanel func filter x200: %.2f ms (%.3f ms/query, "
		+ "obj_delta=%d, orphan_nodes=%d, vis_sum=%d)"
	)
	print(bench_fmt % [filt_ms, filt_ms / 200.0, obj_delta, orphan_delta, vis_sum])

	root.remove_child(lab)
	lab.free()

	var t_parse0: int = Time.get_ticks_usec()
	var tok_sum: int = 0
	for i: int in range(200):
		var lang: String = "ru" if (i % 2 == 1) else "en"
		var res: Dictionary = ParserCls.parse(SAMPLE_FORMULA, fallback, propp_d, lang)
		tok_sum += (res.get("tokens", []) as Array).size()
	var parse_ms: float = float(Time.get_ticks_usec() - t_parse0) / 1000.0
	print("[BENCH] ProppFormulaParser.parse x200 (EN+RU): %.2f ms (tok_sum=%d)" % [
		parse_ms, tok_sum
	])

	var ex_arr: Array = propp_d.get("worked_examples", []) as Array
	var seg_tokens: Array[String] = []
	for ex_v: Variant in ex_arr:
		if ex_v is Dictionary:
			var segs: Array = (ex_v as Dictionary).get("segments", []) as Array
			for s_v: Variant in segs:
				if s_v is Dictionary:
					seg_tokens.append(str((s_v as Dictionary).get("formula_token", "")))
	var t_desc0: int = Time.get_ticks_usec()
	var char_sum: int = 0
	for tok: String in seg_tokens:
		char_sum += ParserCls.describe_token(tok, fallback, propp_d, "en").length()
	var desc_ms: float = float(Time.get_ticks_usec() - t_desc0) / 1000.0
	print("[BENCH] ProppFormulaParser.describe_token x%d (all 55 worked examples): %.2f ms (chars=%d)"
		% [seg_tokens.size(), desc_ms, char_sum])
