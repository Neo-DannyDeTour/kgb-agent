## Wave 2D smoke checks: Propp Palette, Preview-Before-ADD, Subtype Decoding, and Full PD Tales.
extends RefCounted

const PROPP_LAB_SCENE_PATH: String = "res://scenes/tabs/propp_lab_tab.tscn"
const PALETTE_PANEL_PATH: String = "res://scripts/ui/propp_palette_panel.gd"
const ParserCls = preload("res://scripts/ui/propp_formula_parser.gd")


## Executes all Wave 2D Propp Lab verification checks against live autoloads.
static func run_all(root: Node, data_store: Node, events: Node, check_fn: Callable) -> void:
	var prev_lang: String = str(data_store.get(&"language"))
	data_store.set(&"language", "en")
	var propp_var: Variant = data_store.get(&"propp_data")
	var propp_d: Dictionary = propp_var if propp_var is Dictionary else {}
	var palette_cls: GDScript = ResourceLoader.load(PALETTE_PANEL_PATH) as GDScript
	_check_phase_colors(palette_cls, check_fn)
	_check_describe_token(propp_d, check_fn)
	_check_tab_layout_and_preview_add(root, data_store, events, check_fn)
	_check_linkifier_and_guide_cleanup(root, check_fn)
	_check_lazy_full_tales_and_clone(root, data_store, check_fn)
	data_store.set(&"language", prev_lang)


## Verifies all 8 canonical Propp phases are mapped with distinct non-default colors.
static func _check_phase_colors(palette_cls: GDScript, check_fn: Callable) -> void:
	if palette_cls == null:
		check_fn.call(false, "propp_palette_panel.gd failed to load")
		return
	var consts: Dictionary = palette_cls.get_script_constant_map()
	var order_var: Variant = consts.get("PHASE_ORDER")
	var colors_var: Variant = consts.get("PHASE_COLORS")
	var order_arr: Array = order_var if order_var is Array else []
	var colors_dict: Dictionary = colors_var if colors_var is Dictionary else {}
	var seen_hex: Dictionary = {}
	var all_distinct: bool = order_arr.size() == 8
	for phase_var: Variant in order_arr:
		var phase_en: String = str(phase_var)
		var has_key: bool = colors_dict.has(phase_en)
		var col_var: Variant = palette_cls.call(&"get_phase_color", phase_en)
		var col: Color = col_var if col_var is Color else Color.BLACK
		var hex: String = col.to_html(false)
		if not has_key or seen_hex.has(hex):
			all_distinct = false
		seen_hex[hex] = true
	check_fn.call(
		all_distinct and seen_hex.size() == 8,
		"ProppPalettePanel maps all 8 Propp phases to distinct colors"
	)


## Verifies `ProppFormulaParser.describe_token` decodes β³, I², T³, A^xvii in EN and RU.
static func _check_describe_token(propp_d: Dictionary, check_fn: Callable) -> void:
	var cases: Array[Array] = [
		["β³", "younger members", "младших"],
		["I²", "contest", "состязании"],
		["T³", "garments", "одежды"],
		["A^xvii", "cannibalism", "людоедства"],
		["Rs¹⁰", "trees", "дерева"],
		["W_*^*", "coronation", "коронация"],
		["W_neg*", "declined", "Отказ"]
	]
	var all_ok: bool = true
	var bad_msg: String = ""
	for row: Array in cases:
		var tok: String = str(row[0])
		var en_need: String = str(row[1]).to_lower()
		var ru_need: String = str(row[2]).to_lower()
		var en_out: String = ParserCls.describe_token(tok, {}, propp_d, "en")
		var ru_out: String = ParserCls.describe_token(tok, {}, propp_d, "ru")
		if not en_out.to_lower().contains(en_need) or not ru_out.to_lower().contains(ru_need):
			all_ok = false
			bad_msg = "%s -> EN='%s' RU='%s'" % [tok, en_out, ru_out]
			break
	check_fn.call(
		all_ok,
		"describe_token decodes β³, I², T³, A^xvii, Rs¹⁰, W_*^*, W_neg* in EN+RU (%s)" % bad_msg
	)
	var compound_en: String = ParserCls.describe_token("α β³ δ¹", {}, propp_d, "en")
	var compound_ok: bool = (
		compound_en.contains("younger members") and compound_en.split("\n").size() == 3
	)
	check_fn.call(compound_ok, "describe_token decodes compound segment tokens line by line")


## Verifies Tab 0 is Palette & 31 Functions and clicking symbols/subtypes never auto-appends.
static func _check_tab_layout_and_preview_add(
	root: Node,
	data_store: Node,
	events: Node,
	check_fn: Callable
) -> void:
	var packed: PackedScene = ResourceLoader.load(PROPP_LAB_SCENE_PATH) as PackedScene
	if packed == null:
		check_fn.call(false, "propp_lab_tab.tscn failed to load")
		return
	var lab: Node = packed.instantiate()
	root.add_child(lab)
	var sub_tabs: TabContainer = lab.get_node_or_null("MainVBox/SubViewTabs") as TabContainer
	var palette: Control = lab.call(&"get_palette_panel") as Control
	check_fn.call(
		sub_tabs != null and sub_tabs.current_tab == 0 and palette != null
		and sub_tabs.get_child(0) == palette,
		"ProppLabTab Tab 0 is Symbol Palette & 31 Functions"
	)
	check_fn.call(
		not bool(lab.call(&"is_full_tales_loaded")),
		"propp_tales_full.json is NOT loaded on ProppLabTab _ready()"
	)

	palette.call(&"set_formula", "α")
	for sym: String in ["I", "T", "β", "A", "C", "↑", "X"]:
		palette.call(&"select_symbol_preview", sym)
	check_fn.call(
		str(palette.call(&"get_formula")) == "α",
		"Clicking palette symbols never auto-appends to formula"
	)

	palette.call(&"select_symbol_preview", "β")
	palette.call(&"select_subtype_preview", "β³")
	var preview_lbl: RichTextLabel = palette.find_child(
		"SubtypePreviewRich", true, false
	) as RichTextLabel
	var preview_ok: bool = (
		preview_lbl != null
		and preview_lbl.text.to_lower().contains("younger members")
		and preview_lbl.text.contains("KGB Beats")
	)
	check_fn.call(
		preview_ok and str(palette.call(&"get_formula")) == "α",
		"Subtype preview shows full meaning + mapped beats without mutating formula"
	)

	palette.call(&"add_preview_to_formula")
	check_fn.call(
		str(palette.call(&"get_formula")) == "α β³",
		"Clicking + ADD to Formula appends previewed subtype β³"
	)
	palette.call(&"add_base_to_formula")
	check_fn.call(
		str(palette.call(&"get_formula")) == "α β³ β",
		"Clicking + ADD Base appends base symbol β"
	)

	var signal_state: Dictionary = {"fired": false, "payload_ok": false}
	var cb: Callable = func(
		beats: Array[int], fw_id: String, _note: String, payload: Dictionary
	) -> void:
		signal_state["fired"] = true
		signal_state["payload_ok"] = (
			not beats.is_empty() and fw_id == "propp"
			and payload.has("formula_string") and payload.has("tokens")
			and payload.has("moves") and payload.has("ordered_beats")
		)
	events.connect(&"send_formula_to_studio", cb)
	var send_btn: Button = palette.find_child("SendToStudioBtn", true, false) as Button
	if send_btn != null:
		send_btn.emit_signal(&"pressed")
	if events.is_connected(&"send_formula_to_studio", cb):
		events.disconnect(&"send_formula_to_studio", cb)
	check_fn.call(
		bool(signal_state["fired"]) and bool(signal_state["payload_ok"]),
		"Send to Beat Studio emits 4-arg structured Propp payload"
	)
	check_fn.call(
		int(palette.call(&"get_func_card_count")) == 32,
		"Tab 0 lists all 32 Propp entries (α + 31 functions)"
	)
	var left_pane: Control = palette.get_node_or_null("PaletteMainSplit/LeftPalettePane") as Control
	var right_pane: Control = palette.get_node_or_null(
		"PaletteMainSplit/RightFormulaPane"
	) as Control
	var outline_scroll: ScrollContainer = palette.get_node_or_null(
		"PaletteMainSplit/RightFormulaPane/OutlineScroll"
	) as ScrollContainer
	check_fn.call(
		left_pane != null and right_pane != null and outline_scroll != null
		and palette.get_node_or_null("PaletteMainSplit/RightFuncsPane") == null,
		"Tab 0 uses unified LeftPalettePane + RightFormulaPane/OutlineScroll layout"
	)
	var search_edit: LineEdit = palette.find_child("FuncSearchEdit", true, false) as LineEdit
	if search_edit != null:
		search_edit.text = "villainy"
		palette.call(&"_on_func_filter_changed", "villainy")
		palette.call(&"_on_func_search_debounce_timeout")
		var btn_a: Button = palette.call(&"get_palette_button", "A") as Button
		var btn_w: Button = palette.call(&"get_palette_button", "W") as Button
		check_fn.call(
			btn_a != null and btn_w != null
			and not btn_a.disabled and btn_a.focus_mode == Control.FOCUS_ALL
			and btn_w.disabled and btn_w.focus_mode == Control.FOCUS_NONE
			and is_equal_approx(btn_a.modulate.a, 1.0)
			and is_equal_approx(btn_w.modulate.a, 1.0)
			and str(palette.call(&"get_selected_symbol")) == "A",
			"Unified palette search disables non-matches with FOCUS_NONE and auto-selects match"
		)
		search_edit.text = ""
		palette.call(&"_on_func_filter_changed", "")
		palette.call(&"_on_func_search_debounce_timeout")
	root.remove_child(lab)
	lab.queue_free()
	data_store.set(&"language", "en")


## Verifies BBCode linkifier emits zero stray ']' for [Old #...] titles and Guide cleanup.
static func _check_linkifier_and_guide_cleanup(root: Node, check_fn: Callable) -> void:
	var packed: PackedScene = ResourceLoader.load(PROPP_LAB_SCENE_PATH) as PackedScene
	if packed == null:
		return
	var lab: Node = packed.instantiate()
	root.add_child(lab)
	var palette: Control = lab.call(&"get_palette_panel") as Control
	var sample: String = "In The Swan-Geese (Afanasyev #113) and Morozko (Afanasyev #95)"
	var linked: String = str(palette.call(&"_linkify_propp_example", sample))
	var rtl: RichTextLabel = RichTextLabel.new()
	rtl.bbcode_enabled = true
	rtl.text = linked
	var parsed: String = rtl.get_parsed_text()
	rtl.free()
	check_fn.call(
		linked.contains("[url=tale:t") and not linked.contains("[Old #")
		and not parsed.contains("]") and parsed == sample,
		"_linkify_propp_example emits safe tale IDs with zero stray ']' for [Old #...] titles"
	)

	var left_ref_base: String = "MainVBox/SubViewTabs/GuideView/LeftRefScroll/LeftRefVBox"
	var has_quickstart: bool = lab.get_node_or_null(left_ref_base + "/QuickStartPanel") != null
	var has_notation_hdr: bool = lab.get_node_or_null(left_ref_base + "/NotationHeader") != null
	var has_notation: bool = lab.get_node_or_null(left_ref_base + "/NotationRich") != null
	var has_archetypes: bool = lab.get_node_or_null(left_ref_base + "/ArchetypesRich") != null
	var has_guide: bool = lab.get_node_or_null(
		"MainVBox/SubViewTabs/GuideView/GuideScroll/GuideVBox/GuideRich"
	) != null
	check_fn.call(
		not has_quickstart and not has_notation_hdr and not has_notation
		and has_archetypes and has_guide,
		"GuideView removed QuickStartPanel/NotationRich while keeping Archetypes & Guide"
	)
	root.remove_child(lab)
	lab.queue_free()


## Verifies Tab 1 lazy-loads all 53 PD tales EN+RU, decodes tokens, and Clone switches to Tab 0.
static func _check_lazy_full_tales_and_clone(
	root: Node,
	data_store: Node,
	check_fn: Callable
) -> void:
	var packed: PackedScene = ResourceLoader.load(PROPP_LAB_SCENE_PATH) as PackedScene
	if packed == null:
		return
	var lab: Node = packed.instantiate()
	root.add_child(lab)
	lab.call(&"_switch_sub_view", 1)
	check_fn.call(
		not bool(lab.call(&"is_full_tales_loaded")),
		"Switching to Tab 1 keeps propp_tales_full.json unloaded"
	)
	var mixed_panel: Control = lab.get_node_or_null(
		"MainVBox/SubViewTabs/ExamplesView/MixedPanel"
	) as Control
	var mixed_rich: RichTextLabel = lab.get_node_or_null(
		"MainVBox/SubViewTabs/ExamplesView/MixedPanel/MixedVBox/MixedRich"
	) as RichTextLabel
	var ex_opt: OptionButton = lab.get_node_or_null(
		"MainVBox/SubViewTabs/ExamplesView/ExamplesTopRow/ExampleOption"
	) as OptionButton
	var witch_idx: int = -1
	if ex_opt != null:
		for i: int in range(ex_opt.item_count):
			if ex_opt.get_item_text(i).contains("The Witch and the Sun's Sister"):
				witch_idx = i
				break
	if witch_idx >= 0:
		ex_opt.select(witch_idx)
		lab.call(&"_on_example_selected", witch_idx)
	var mixed_en: String = mixed_rich.text if mixed_rich != null else ""
	var mixed_en_ok: bool = (
		int(lab.call(&"get_examples_view_mode")) == 0
		and mixed_panel != null and mixed_panel.visible
		and mixed_en.contains("(α) Initial Situation")
		and mixed_en.contains("In a distant country, a country far away")
		and mixed_en.contains("(A^xvii)")
	)
	data_store.set(&"language", "ru")
	lab.call(&"_on_language_changed", "ru")
	var mixed_ru: String = mixed_rich.text if mixed_rich != null else ""
	var mixed_ru_ok: bool = (
		mixed_ru.contains("(α) Исходная ситуация")
		and mixed_ru.contains("В некотором царстве")
		and mixed_ru.contains("(A^xvii)")
	)
	data_store.set(&"language", "en")
	lab.call(&"_on_language_changed", "en")
	check_fn.call(
		mixed_en_ok and mixed_ru_ok,
		"Tab 1 defaults to Mixed view with beat headers + Gutenberg text for Witch #93 (EN+RU)"
	)

	var form_vbox: VBoxContainer = lab.get_node_or_null(
		"MainVBox/SubViewTabs/ExamplesView/SplitView/FormulaSide/FormulaScroll/FormulaSegmentsVBox"
	) as VBoxContainer
	var has_decoded_btn: bool = false
	if form_vbox != null and form_vbox.get_child_count() > 0:
		var first_btn: Button = form_vbox.get_child(0) as Button
		has_decoded_btn = first_btn != null and first_btn.text.contains("—")
	check_fn.call(
		has_decoded_btn,
		"Tab 1 Worked Examples formula buttons display decoded subtype meanings"
	)

	var load_sig_state: Dictionary = {"count": 0}
	var on_loaded_cb: Callable = func() -> void:
		load_sig_state["count"] = int(load_sig_state["count"]) + 1
	lab.connect(&"full_tales_loaded", on_loaded_cb)
	lab.call(&"set_full_tale_mode", true)
	var first_task_id: int = int(lab.get(&"_full_tales_task_id"))
	var loading_before_wait: bool = bool(lab.get(&"_full_tales_loading"))
	var tale_rich: RichTextLabel = lab.get_node_or_null(
		"MainVBox/SubViewTabs/ExamplesView/FullTalePanel/FullTaleVBox/FullTaleRich"
	) as RichTextLabel
	var loading_text: String = tale_rich.text if tale_rich != null else ""
	lab.call(&"set_full_tale_mode", false)
	lab.call(&"set_full_tale_mode", true)
	var repeat_task_id: int = int(lab.get(&"_full_tales_task_id"))
	var expected_loading_en: String = "Loading full tale text..."
	check_fn.call(
		loading_before_wait and first_task_id != -1 and repeat_task_id == first_task_id
		and loading_text == expected_loading_en,
		"Repeated Full Tale toggles while loading reuse in-flight task and show loading notice"
	)
	lab.call(&"wait_for_full_tales_load")
	lab.call(&"wait_for_full_tales_load")
	var loaded: bool = bool(lab.call(&"is_full_tales_loaded"))
	var count: int = int(lab.call(&"get_full_tale_count"))
	check_fn.call(
		loaded and count == 53 and int(load_sig_state["count"]) == 1,
		"Full Tale Text toggle lazy-loads all 53 PD Afanasyev tales (got %d)" % count
	)
	lab.call(&"set_full_tale_mode", false)
	lab.call(&"set_full_tale_mode", true)
	check_fn.call(
		int(lab.get(&"_full_tales_task_id")) == -1 and not bool(lab.get(&"_full_tales_loading")),
		"Repeated Full Tale toggles after load do not spawn duplicate WorkerThreadPool tasks"
	)
	if lab.is_connected(&"full_tales_loaded", on_loaded_cb):
		lab.disconnect(&"full_tales_loaded", on_loaded_cb)

	var raw_txt: String = FileAccess.get_file_as_string("res://data/propp_tales_full.json")
	var parsed: Variant = JSON.parse_string(raw_txt)
	var all_bilingual: bool = (parsed is Dictionary)
	if parsed is Dictionary:
		var tales_d: Dictionary = parsed
		for k_var: Variant in tales_d.keys():
			var item_var: Variant = tales_d[k_var]
			if not (item_var is Dictionary):
				all_bilingual = false
				break
			var item: Dictionary = item_var
			var en_s: String = str(item.get("en", "")).strip_edges()
			var ru_s: String = str(item.get("ru", "")).strip_edges()
			if en_s.is_empty() or ru_s.is_empty():
				all_bilingual = false
				break
	check_fn.call(all_bilingual, "All 53 propp_tales_full.json entries have non-empty EN + RU text")

	var en_text: String = tale_rich.text if tale_rich != null else ""
	data_store.set(&"language", "ru")
	lab.call(&"_on_language_changed", "ru")
	var ru_text: String = tale_rich.text if tale_rich != null else ""
	check_fn.call(
		not en_text.is_empty() and not ru_text.is_empty() and en_text != ru_text
		and en_text != expected_loading_en,
		"Full Tale Text switches between EN and RU with DataStore.language"
	)
	data_store.set(&"language", "en")
	lab.call(&"_on_language_changed", "en")

	var clone_btn: Button = lab.get_node_or_null(
		"MainVBox/SubViewTabs/ExamplesView/ExamplesTopRow/CloneFormulaBtn"
	) as Button
	if clone_btn != null:
		clone_btn.emit_signal(&"pressed")
	var sub_tabs: TabContainer = lab.get_node_or_null("MainVBox/SubViewTabs") as TabContainer
	var palette: Control = lab.call(&"get_palette_panel") as Control
	check_fn.call(
		sub_tabs != null and sub_tabs.current_tab == 0
		and palette != null and not str(palette.call(&"get_formula")).is_empty(),
		"Clone Formula loads formula into ProppPalettePanel and switches to Tab 0"
	)
	root.remove_child(lab)
	lab.queue_free()
