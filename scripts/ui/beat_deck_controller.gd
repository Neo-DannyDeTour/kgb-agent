## Deck source controller for Beat Studio (KGB 55, Custom 70 Scenes, and all 10 frameworks).
class_name BeatDeckController
extends RefCounted

## Ordered deck source identifiers exposed in Beat Studio Stage 1.
const DECK_SOURCES: Array[String] = [
	"kgb", "custom", "campbell", "propp",
	"harmon", "save_the_cat", "act_structures", "booker",
	"vonnegut", "polti", "aristotle", "borges"
]

## Localization keys for each deck source dropdown item.
const DECK_LOC_KEYS: Dictionary = {
	"kgb": "deck_kgb",
	"custom": "deck_custom",
	"campbell": "deck_campbell",
	"propp": "deck_propp",
	"harmon": "deck_harmon",
	"save_the_cat": "deck_save_the_cat",
	"act_structures": "deck_act_structures",
	"booker": "deck_booker",
	"vonnegut": "deck_vonnegut",
	"polti": "deck_polti",
	"aristotle": "deck_aristotle",
	"borges": "deck_borges"
}

## Localization keys for helper hints reminding users about custom index cards.
const DECK_HINT_KEYS: Dictionary = {
	"kgb": "deck_hint_kgb",
	"custom": "deck_hint_custom",
	"campbell": "deck_hint_campbell",
	"propp": "deck_hint_propp",
	"harmon": "deck_hint_harmon",
	"save_the_cat": "deck_hint_save_the_cat",
	"act_structures": "deck_hint_act_structures",
	"booker": "deck_hint_booker",
	"vonnegut": "deck_hint_vonnegut",
	"polti": "deck_hint_polti",
	"aristotle": "deck_hint_aristotle",
	"borges": "deck_hint_borges"
}

## Primary array keys in `data/frameworks.json` for data-driven framework decks.
const FRAMEWORK_LIST_KEYS: Dictionary = {
	"harmon": "steps",
	"save_the_cat": "beats",
	"act_structures": "structures",
	"booker": "plots",
	"vonnegut": "shapes",
	"polti": "situations",
	"aristotle": "elements",
	"borges": "cycles"
}

## Ordered structural phase color tags assigned across data-driven framework cards.
const PHASE_COLORS: Array[String] = ["blue", "teal", "amber", "red", "purple", "green"]

## Default scene count preset applied when switching to the Custom index card deck.
const CUSTOM_DEFAULT_SCENES: int = 70

## Allowed bounds for adjustable target scene count.
const MIN_SCENE_TARGET: int = 1
const MAX_SCENE_TARGET: int = 200

## Preloaded helpers kept acyclic so headless tests run cleanly without class cache warm-up.
const BeatCardColorsCls = preload("res://scripts/ui/beat_card_colors.gd")
const BeatMatrixCellCls = preload("res://scripts/ui/beat_matrix_cell.gd")
const BeatMatrixOpsCls = preload("res://scripts/ui/beat_matrix_ops.gd")
const FocusLifecycleCls = preload("res://scripts/ui/focus_lifecycle.gd")
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")
const ProppArchetypeLinksCls = preload("res://scripts/data/propp_archetype_links.gd")

## Classic 12-stage Hero's Journey (Campbell / Vogler) index card definitions.
const CAMPBELL_12_STAGES: Array[Dictionary] = [
	{
		"num": 1, "color": "blue",
		"title_en": "Ordinary World", "title_ru": "Обычный мир",
		"syn_en": "Establish hero, routine, and flaw before disruption.",
		"syn_ru": "Показать героя, привычный уклад и уязвимость до перемен."
	},
	{
		"num": 2, "color": "blue",
		"title_en": "Call to Adventure", "title_ru": "Зов к приключению",
		"syn_en": "Inciting disruption presents the core problem or quest.",
		"syn_ru": "Завязка ставит перед героем проблему или цель."
	},
	{
		"num": 3, "color": "blue",
		"title_en": "Refusal of the Call", "title_ru": "Отказ от зова",
		"syn_en": "Fear, duty, or doubt forces hesitation before committing.",
		"syn_ru": "Страх, долг или сомнения заставляют героя колебаться."
	},
	{
		"num": 4, "color": "teal",
		"title_en": "Meeting the Mentor", "title_ru": "Встреча с наставником",
		"syn_en": "Gain advice, tool, training, or confidence to cross over.",
		"syn_ru": "Герой получает совет, инструмент или знание для старта."
	},
	{
		"num": 5, "color": "teal",
		"title_en": "Crossing the First Threshold", "title_ru": "Пересечение первого порога",
		"syn_en": "Commit fully to the special world with no easy return.",
		"syn_ru": "Точка невозврата: герой входит в особый мир."
	},
	{
		"num": 6, "color": "amber",
		"title_en": "Tests, Allies, and Enemies", "title_ru": "Испытания, союзники и враги",
		"syn_en": "Learn new rules, forge bonds, and identify rivals.",
		"syn_ru": "Освоение правил нового мира, первые союзы и угрозы."
	},
	{
		"num": 7, "color": "amber",
		"title_en": "Approach to the Inmost Cave", "title_ru": "Приближение к сокровенной пещере",
		"syn_en": "Prepare and escalate tension before the central ordeal.",
		"syn_ru": "Подготовка и рост напряжения перед главным испытанием."
	},
	{
		"num": 8, "color": "red",
		"title_en": "The Ordeal", "title_ru": "Главное испытание",
		"syn_en": "Midpoint crisis facing greatest fear or symbolic death.",
		"syn_ru": "Кризис: встреча с главным страхом или символическая смерть."
	},
	{
		"num": 9, "color": "green",
		"title_en": "Reward (Seizing the Sword)", "title_ru": "Награда (Меч)",
		"syn_en": "Claim the prize, truth, or power after surviving crisis.",
		"syn_ru": "Герой обретает трофей, правду или силу после кризиса."
	},
	{
		"num": 10, "color": "purple",
		"title_en": "The Road Back", "title_ru": "Дорога назад",
		"syn_en": "Consequences strike; chase or urgency drives the return.",
		"syn_ru": "Последствия дают о себе знать; погоня и спешка к развязке."
	},
	{
		"num": 11, "color": "red",
		"title_en": "The Resurrection", "title_ru": "Воскресение",
		"syn_en": "Final climax test demanding total transformation.",
		"syn_ru": "Финальная кульминация, требующая полного преображения."
	},
	{
		"num": 12, "color": "green",
		"title_en": "Return with the Elixir", "title_ru": "Возвращение с эликсиром",
		"syn_en": "Bring wisdom, cure, or change back to the ordinary world.",
		"syn_ru": "Герой приносит знание или перемену обратно в обычный мир."
	}
]


## Normalizes a deck source string to one of [constant DECK_SOURCES], defaulting to `"kgb"`.
static func normalize_deck_source(raw: Variant) -> String:
	var clean: String = str(raw).strip_edges().to_lower()
	return clean if DECK_SOURCES.has(clean) else "kgb"


## Returns `true` when `raw` matches a supported Stage 1 deck source identifier.
static func is_supported_deck_source(raw: Variant) -> bool:
	var clean: String = str(raw).strip_edges().to_lower()
	return DECK_SOURCES.has(clean)


## Returns `true` when `deck_source` is one of the ten structured framework decks.
static func is_structured_framework_deck(deck_source: String) -> bool:
	var src: String = normalize_deck_source(deck_source)
	return src != "kgb" and src != "custom"


## Normalizes a chapter's target scene count (`0` means unset, `1..200` explicit target).
static func normalize_target_scene_count(raw: Variant) -> int:
	var val: int = int(raw)
	if val <= 0:
		return 0
	return clampi(val, MIN_SCENE_TARGET, MAX_SCENE_TARGET)


## Distributes `target_count` slots evenly across Acts without erasing or overwriting filled cells.
static func apply_scene_target_preset(matrix: Dictionary, target_count: int) -> Dictionary:
	var safe_target: int = clampi(target_count, MIN_SCENE_TARGET, MAX_SCENE_TARGET)
	var act_count: int = clampi(int(matrix.get("act_count", 3)), 1, 5)
	var cols: int = clampi(int(matrix.get("cols_per_act", 3)), 1, 6)
	var min_slots: Array[int] = _compute_min_slots_per_act(matrix, act_count, cols)
	var base_slots: int = safe_target / act_count
	var rem_slots: int = safe_target % act_count
	var next_counts: Array[int] = []
	var total_slots: int = 0
	var max_rows: int = 1
	for act_idx: int in range(act_count):
		var desired: int = base_slots + (1 if act_idx < rem_slots else 0)
		var slot_cnt: int = maxi(1, maxi(desired, min_slots[act_idx]))
		next_counts.append(slot_cnt)
		total_slots += slot_cnt
		max_rows = maxi(max_rows, int(ceil(float(slot_cnt) / float(cols))))
	matrix["act_slot_counts"] = next_counts
	matrix["rows"] = max_rows
	matrix["target_scene_count"] = safe_target
	return {
		"target": safe_target,
		"total_slots": total_slots,
		"act_slot_counts": next_counts,
		"preserved_filled": count_filled_cells(matrix)
	}


## Adjusts `matrix["target_scene_count"]` by `delta` when the user adds or deletes a slot.
static func adjust_target_on_slot_delta(matrix: Dictionary, delta: int) -> void:
	var cur: int = int(matrix.get("target_scene_count", 0))
	if cur <= 0:
		return
	matrix["target_scene_count"] = clampi(cur + delta, MIN_SCENE_TARGET, MAX_SCENE_TARGET)


## Creates a pure custom index card dictionary with zero forced KGB beat IDs.
static func create_custom_card(
	uid: String,
	title: String,
	synopsis: String = "",
	color_tag: String = "",
	framework_meta: Dictionary = {}
) -> Dictionary:
	var empty_beats: Array[int] = []
	var card: Dictionary = {
		"uid": uid,
		"beat_ids": empty_beats,
		"custom_title": title.strip_edges(),
		"synopsis": synopsis.strip_edges(),
		"notes": "",
		"color_tag": BeatCardColorsCls.normalize_tag(color_tag),
		"locked": false,
		"is_custom": true
	}
	var norm_meta: Dictionary = ProppArchetypeLinksCls.normalize_framework_meta(framework_meta)
	if not norm_meta.is_empty():
		card["framework_meta"] = norm_meta
	return card


## Generates Beat Bank card dictionaries tailored to the active `deck_source`.
static func generate_bank_cards(
	deck_source: String,
	count: int,
	merge_pct: float,
	next_uid_fn: Callable,
	full_deck: bool = false,
	start_offset: int = 0,
	lang: String = ""
) -> Array[Dictionary]:
	var src: String = normalize_deck_source(deck_source)
	var use_lang: String = _resolve_lang(lang)
	if src == "custom":
		return _build_custom_scene_cards(maxi(1, count), start_offset, next_uid_fn, use_lang)
	if src == "campbell":
		return _build_campbell_cards(count, full_deck, start_offset, next_uid_fn, use_lang)
	if src == "propp":
		return _build_propp_cards(count, full_deck, start_offset, next_uid_fn, use_lang)
	if FRAMEWORK_LIST_KEYS.has(src):
		return _build_framework_cards(src, count, full_deck, start_offset, next_uid_fn, use_lang)
	return _build_kgb_rolled_cards(maxi(1, count), merge_pct, next_uid_fn)


## Returns the localized helper hint reminding users they can add custom index cards anytime.
static func get_deck_hint(deck_source: String) -> String:
	var src: String = normalize_deck_source(deck_source)
	return Loc.t(str(DECK_HINT_KEYS.get(src, "deck_hint_kgb")))


## Returns the dropdown item index corresponding to `deck_source`.
static func get_deck_option_index(deck_source: String) -> int:
	var idx: int = DECK_SOURCES.find(normalize_deck_source(deck_source))
	return maxi(0, idx)


## Returns effective scene target (`target_scene_count` when set, else total matrix slots).
static func get_effective_target(matrix: Dictionary) -> int:
	var target: int = normalize_target_scene_count(matrix.get("target_scene_count", 0))
	return target if target > 0 else count_total_slots(matrix)


## Counts filled beat cells inside `matrix["cells"]`.
static func count_filled_cells(matrix: Dictionary) -> int:
	var cells_var: Variant = matrix.get("cells")
	if not (cells_var is Dictionary):
		return 0
	var cells: Dictionary = cells_var
	var filled: int = 0
	for c_var: Variant in cells.values():
		if c_var is Dictionary and BeatMatrixCellCls.is_cell_filled_dict(c_var):
			filled += 1
	return filled


## Sums per-Act slot counts inside `matrix`.
static func count_total_slots(matrix: Dictionary) -> int:
	var counts: Array[int] = BeatMatrixOpsCls.ensure_act_slot_counts(matrix)
	var total: int = 0
	for slot_cnt: int in counts:
		total += slot_cnt
	return total


## Formats the live `filled / target` badge label string.
static func format_scene_badge(matrix: Dictionary) -> String:
	var filled: int = count_filled_cells(matrix)
	var target: int = get_effective_target(matrix)
	var tmpl: String = Loc.t("scene_badge_fmt")
	if tmpl == "scene_badge_fmt":
		return "%d / %d" % [filled, target]
	return tmpl % [filled, target]


## Populates the Beat Studio Stage 1 deck source dropdown preserving active selection.
static func populate_deck_option(opt: OptionButton, selected_source: String) -> void:
	if opt == null:
		return
	var norm: String = normalize_deck_source(selected_source)
	opt.clear()
	var sel_idx: int = 0
	for i: int in range(DECK_SOURCES.size()):
		var src: String = DECK_SOURCES[i]
		opt.add_item(Loc.t(str(DECK_LOC_KEYS.get(src, src))), i)
		opt.set_item_metadata(i, src)
		if src == norm:
			sel_idx = i
	opt.select(sel_idx)


## Applies EN/RU localization to all deck selector, target spin, badge, and hint widgets.
static func apply_localization(
	deck_opt: OptionButton,
	target_spin: SpinBox,
	custom_btn: Button,
	roll_btn: Button,
	hint_lbl: Label,
	badge_lbl: Label,
	matrix: Dictionary
) -> void:
	var src: String = normalize_deck_source(matrix.get("deck_source", "kgb"))
	populate_deck_option(deck_opt, src)
	if deck_opt != null:
		deck_opt.tooltip_text = Loc.t("deck_tooltip")
	if target_spin != null:
		target_spin.tooltip_text = Loc.t("scene_target_tip")
	if custom_btn != null:
		custom_btn.text = Loc.t("custom_card_btn")
	sync_controls(deck_opt, target_spin, badge_lbl, hint_lbl, roll_btn, matrix)


## Syncs Stage 1 deck selector, target scene spinner, badge, roll button text, and hint label.
static func sync_controls(
	deck_opt: OptionButton,
	target_spin: SpinBox,
	badge_lbl: Label,
	hint_lbl: Label,
	roll_btn: Button,
	matrix: Dictionary
) -> void:
	var src: String = normalize_deck_source(matrix.get("deck_source", "kgb"))
	if deck_opt != null and deck_opt.item_count == DECK_SOURCES.size():
		deck_opt.select(get_deck_option_index(src))
	if target_spin != null:
		target_spin.set_value_no_signal(float(get_effective_target(matrix)))
	if badge_lbl != null:
		badge_lbl.text = format_scene_badge(matrix)
	if hint_lbl != null:
		hint_lbl.text = get_deck_hint(src)
	if roll_btn != null:
		roll_btn.text = Loc.t("roll_to_bank_btn") if src == "kgb" else Loc.t("roll_deck_btn")


## Builds a lightweight modal dialog for creating a pure custom index card (title, synopsis, color).
static func create_custom_card_dialog(parent: Node, on_created: Callable) -> Dictionary:
	var dlg: ConfirmationDialog = ConfirmationDialog.new()
	dlg.initial_position = Window.WINDOW_INITIAL_POSITION_CENTER_MAIN_WINDOW_SCREEN
	dlg.size = Vector2i(460, 290)
	var root: VBoxContainer = VBoxContainer.new()
	root.add_theme_constant_override(&"separation", 6)
	dlg.add_child(root)
	var title_lbl: Label = Label.new()
	root.add_child(title_lbl)
	var title_edit: LineEdit = LineEdit.new()
	title_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(title_edit)
	dlg.register_text_enter(title_edit)
	var syn_lbl: Label = Label.new()
	root.add_child(syn_lbl)
	var syn_edit: TextEdit = TextEdit.new()
	syn_edit.custom_minimum_size = Vector2(0, 96)
	syn_edit.size_flags_vertical = Control.SIZE_EXPAND_FILL
	syn_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	root.add_child(syn_edit)
	var color_row: HBoxContainer = HBoxContainer.new()
	color_row.add_theme_constant_override(&"separation", 8)
	root.add_child(color_row)
	var color_lbl: Label = Label.new()
	color_row.add_child(color_lbl)
	var color_opt: OptionButton = OptionButton.new()
	color_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	color_row.add_child(color_opt)
	var err_lbl: Label = Label.new()
	err_lbl.visible = false
	err_lbl.add_theme_color_override(&"font_color", ThemeBuilder.STATUS_ERR)
	root.add_child(err_lbl)
	var refs: Dictionary = {
		"dialog": dlg, "title_lbl": title_lbl, "title_edit": title_edit,
		"syn_lbl": syn_lbl, "syn_edit": syn_edit, "color_lbl": color_lbl,
		"color_opt": color_opt, "err_lbl": err_lbl
	}
	dlg.confirmed.connect(func() -> void:
		var t_str: String = title_edit.text.strip_edges()
		var s_str: String = syn_edit.text.strip_edges()
		if t_str.is_empty() and s_str.is_empty():
			err_lbl.text = Loc.t("custom_card_err_empty")
			err_lbl.visible = true
			if dlg.is_inside_tree():
				dlg.popup_centered(dlg.size)
				title_edit.grab_focus()
			return
		var tag: String = (
			BeatCardColorsCls.normalize_tag(color_opt.get_item_metadata(color_opt.selected))
			if color_opt.selected >= 0 else ""
		)
		if on_created.is_valid():
			on_created.call(t_str, s_str, tag)
	)
	parent.add_child(dlg)
	return refs


## Opens and localizes the custom index card creation dialog.
static func open_custom_card_dialog(refs: Dictionary) -> void:
	var dlg: ConfirmationDialog = refs.get("dialog") as ConfirmationDialog
	var title_edit: LineEdit = refs.get("title_edit") as LineEdit
	var syn_edit: TextEdit = refs.get("syn_edit") as TextEdit
	var color_opt: OptionButton = refs.get("color_opt") as OptionButton
	var err_lbl: Label = refs.get("err_lbl") as Label
	if dlg == null or title_edit == null or syn_edit == null:
		return
	dlg.title = Loc.t("custom_card_dlg_title")
	(refs.get("title_lbl") as Label).text = Loc.t("custom_card_title_lbl")
	title_edit.placeholder_text = Loc.t("custom_card_title_ph")
	title_edit.text = ""
	(refs.get("syn_lbl") as Label).text = Loc.t("card_synopsis_lbl")
	syn_edit.placeholder_text = Loc.t("synopsis_ph")
	syn_edit.text = ""
	(refs.get("color_lbl") as Label).text = Loc.t("color_tag_lbl")
	BeatCardColorsCls.populate_color_option(color_opt, false, "")
	if err_lbl != null:
		err_lbl.visible = false
	FocusLifecycleCls.open_modal(dlg, title_edit, null, dlg.size)


## Computes minimum slot count per Act required to preserve all existing filled cells.
static func _compute_min_slots_per_act(
	matrix: Dictionary,
	act_count: int,
	cols: int
) -> Array[int]:
	var mins: Array[int] = []
	for _i: int in range(act_count):
		mins.append(0)
	var cells_var: Variant = matrix.get("cells")
	if not (cells_var is Dictionary):
		return mins
	var cells: Dictionary = cells_var
	for key_var: Variant in cells.keys():
		var c_var: Variant = cells.get(key_var)
		if not (c_var is Dictionary) or not BeatMatrixCellCls.is_cell_filled_dict(c_var):
			continue
		var pos: Vector3i = ScreenplayModelCls.parse_coord(str(key_var))
		if pos.x >= 0 and pos.x < act_count and pos.y >= 0 and pos.z >= 0:
			var slot_idx: int = pos.y * cols + pos.z
			mins[pos.x] = maxi(mins[pos.x], slot_idx + 1)
	return mins


## Builds KGB rolled beat cards via `DataStore.Tools.roll_beat_sequence`.
static func _build_kgb_rolled_cards(
	count: int,
	merge_pct: float,
	next_uid_fn: Callable
) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var rolled: Array[Dictionary] = DataStore.Tools.roll_beat_sequence(count, merge_pct)
	for row: Dictionary in rolled:
		out.append({
			"uid": str(next_uid_fn.call()),
			"beat_ids": BeatMatrixCellCls.extract_beat_ids(row),
			"synopsis": "",
			"notes": "",
			"locked": false
		})
	return out


## Builds numbered blank custom index cards with zero forced KGB beat IDs.
static func _build_custom_scene_cards(
	count: int,
	start_offset: int,
	next_uid_fn: Callable,
	lang: String
) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var tmpl: String = Loc.t("custom_scene_fmt", lang)
	if tmpl == "custom_scene_fmt":
		tmpl = "Scene %d"
	for i: int in range(count):
		var num: int = start_offset + i + 1
		out.append(create_custom_card(str(next_uid_fn.call()), tmpl % num, "", ""))
	return out


## Builds Campbell 12-stage Hero's Journey index cards without forced KGB beat IDs.
static func _build_campbell_cards(
	count: int,
	full_deck: bool,
	start_offset: int,
	next_uid_fn: Callable,
	lang: String
) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var is_ru: bool = (lang == "ru")
	var total: int = CAMPBELL_12_STAGES.size()
	var take: int = total if full_deck else maxi(1, count)
	for i: int in range(take):
		var stage_idx: int = (start_offset + i) % total
		var stage: Dictionary = CAMPBELL_12_STAGES[stage_idx]
		var stage_num: int = int(stage.get("num", stage_idx + 1))
		var title_s: String = "%d. %s" % [
			stage_num,
			str(stage.get("title_ru" if is_ru else "title_en", ""))
		]
		var syn_s: String = str(stage.get("syn_ru" if is_ru else "syn_en", ""))
		var fw_meta: Dictionary = {
			"framework_id": "campbell",
			"stage_id": "campbell_%d" % stage_num,
			"propp_symbol": "",
			"propp_subtype": "",
			"move_index": 0,
			"move_label": "",
			"repeat": 1
		}
		out.append(create_custom_card(
			str(next_uid_fn.call()), title_s, syn_s, str(stage.get("color", "blue")), fw_meta
		))
	return out


## Builds Propp 31-function index cards (numbers 1..31, excluding α=0) with empty `beat_ids`.
static func _build_propp_cards(
	count: int,
	full_deck: bool,
	start_offset: int,
	next_uid_fn: Callable,
	lang: String
) -> Array[Dictionary]:
	var funcs: Array[Dictionary] = _collect_propp_31_functions()
	var out: Array[Dictionary] = []
	if funcs.is_empty():
		return _build_custom_scene_cards(maxi(1, count), start_offset, next_uid_fn, lang)
	var is_ru: bool = (lang == "ru")
	var total: int = funcs.size()
	var take: int = total if full_deck else maxi(1, count)
	for i: int in range(take):
		var fn_d: Dictionary = funcs[(start_offset + i) % total]
		var sym: String = str(fn_d.get("symbol", "")).strip_edges()
		var name_s: String = str(fn_d.get("name_ru" if is_ru else "name", "")).strip_edges()
		if name_s.is_empty():
			name_s = str(fn_d.get("name", ""))
		var title_s: String = "%s %s" % [sym, name_s] if not sym.is_empty() else name_s
		var syn_s: String = str(
			fn_d.get("description_ru" if is_ru else "description", "")
		).strip_edges()
		if syn_s.is_empty():
			syn_s = str(fn_d.get("description", "")).strip_edges()
		var fn_num: int = int(fn_d.get("number", 1))
		var fw_meta: Dictionary = {
			"framework_id": "propp",
			"stage_id": "propp_%d" % fn_num,
			"propp_symbol": sym,
			"propp_subtype": "",
			"move_index": 0,
			"move_label": "",
			"repeat": 1
		}
		out.append(create_custom_card(
			str(next_uid_fn.call()), title_s, syn_s, _propp_color_for_num(fn_num), fw_meta
		))
	return out


## Reads Propp's 31 narrative functions (`number` 1..31) from `DataStore.propp_data`.
static func _collect_propp_31_functions() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var ds_var: Variant = Engine.get_main_loop()
	if not (ds_var is SceneTree):
		return out
	var tree: SceneTree = ds_var
	var ds: Node = tree.root.get_node_or_null("DataStore")
	if ds == null:
		return out
	var propp_var: Variant = ds.get(&"propp_data")
	if not (propp_var is Dictionary):
		return out
	var propp_d: Dictionary = propp_var
	var funcs_var: Variant = propp_d.get("functions")
	if not (funcs_var is Array):
		return out
	for item_var: Variant in funcs_var as Array:
		if item_var is Dictionary:
			var fn_d: Dictionary = item_var
			var num: int = int(fn_d.get("number", 0))
			if num >= 1 and num <= 31:
				out.append(fn_d)
	return out


## Assigns a subtle structural phase color tag to a Propp function number (`1..31`).
static func _propp_color_for_num(num: int) -> String:
	if num <= 7:
		return "blue"
	if num <= 11:
		return "teal"
	if num <= 15:
		return "amber"
	if num <= 19:
		return "red"
	if num <= 24:
		return "purple"
	return "green"


## Builds data-driven framework index cards from `DataStore.frameworks_data` with empty `beat_ids`.
static func _build_framework_cards(
	framework_id: String,
	count: int,
	full_deck: bool,
	start_offset: int,
	next_uid_fn: Callable,
	lang: String
) -> Array[Dictionary]:
	var items: Array[Dictionary] = _collect_framework_items(framework_id)
	if items.is_empty():
		return _build_custom_scene_cards(maxi(1, count), start_offset, next_uid_fn, lang)
	var out: Array[Dictionary] = []
	var is_ru: bool = (lang == "ru")
	var total: int = items.size()
	var take: int = total if full_deck else maxi(1, count)
	for i: int in range(take):
		var item_idx: int = (start_offset + i) % total
		var item: Dictionary = items[item_idx]
		var stage_num: int = _extract_framework_item_num(item, item_idx + 1)
		var title_s: String = _extract_framework_item_title(item, stage_num, is_ru)
		var syn_s: String = _extract_framework_item_synopsis(item, is_ru)
		var color_tag: String = _phase_color_for_ratio(item_idx, total)
		var fw_meta: Dictionary = {
			"framework_id": framework_id,
			"stage_id": "%s_%d" % [framework_id, stage_num],
			"propp_symbol": "",
			"propp_subtype": "",
			"move_index": 0,
			"move_label": "",
			"repeat": 1
		}
		out.append(create_custom_card(
			str(next_uid_fn.call()), title_s, syn_s, color_tag, fw_meta
		))
	return out


## Reads ordered stage/item dictionaries for `framework_id` from `DataStore.frameworks_data`.
static func _collect_framework_items(framework_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var list_key: String = str(FRAMEWORK_LIST_KEYS.get(framework_id, ""))
	if list_key.is_empty():
		return out
	var loop: MainLoop = Engine.get_main_loop()
	if not (loop is SceneTree):
		return out
	var ds: Node = (loop as SceneTree).root.get_node_or_null("DataStore")
	if ds == null:
		return out
	var fw_all_var: Variant = ds.get(&"frameworks_data")
	if not (fw_all_var is Dictionary):
		return out
	var fw_var: Variant = (fw_all_var as Dictionary).get(framework_id)
	if not (fw_var is Dictionary):
		return out
	var items_var: Variant = (fw_var as Dictionary).get(list_key)
	if not (items_var is Array):
		return out
	for item_var: Variant in items_var as Array:
		if item_var is Dictionary:
			out.append(item_var as Dictionary)
	return out


## Resolves the 1-based ordinal number for a heterogeneous framework item dictionary.
static func _extract_framework_item_num(item: Dictionary, fallback_num: int) -> int:
	for key: String in ["step", "num", "rank", "stage"]:
		if item.has(key):
			var val: int = int(item.get(key, 0))
			if val > 0:
				return val
	return maxi(1, fallback_num)


## Formats a localized card title for a framework item, falling back to English if RU is missing.
static func _extract_framework_item_title(item: Dictionary, stage_num: int, is_ru: bool) -> String:
	var base_title: String = _loc_dict_field(item, "title", is_ru)
	if base_title.is_empty():
		base_title = str(item.get("id", "")).strip_edges().capitalize()
	var pct_s: String = str(item.get("pct", "")).strip_edges()
	if not pct_s.is_empty():
		return "%d. %s (%s)" % [stage_num, base_title, pct_s]
	return "%d. %s" % [stage_num, base_title]


## Resolves a localized synopsis across heterogeneous fields (`summary`, `arc`, `dynamic`).
static func _extract_framework_item_synopsis(item: Dictionary, is_ru: bool) -> String:
	for base_key: String in ["summary", "arc", "dynamic", "description"]:
		var text: String = _loc_dict_field(item, base_key, is_ru)
		if not text.is_empty():
			return text
	return ""


## Reads `<key>_ru` when `is_ru` is true and falls back to English `<key>` when missing or empty.
static func _loc_dict_field(item: Dictionary, base_key: String, is_ru: bool) -> String:
	if is_ru:
		var ru_val: String = str(item.get("%s_ru" % base_key, "")).strip_edges()
		if not ru_val.is_empty():
			return ru_val
	return str(item.get(base_key, "")).strip_edges()


## Maps an item's normalized position (`index / total`) onto [constant PHASE_COLORS].
static func _phase_color_for_ratio(index: int, total: int) -> String:
	if total <= 1:
		return PHASE_COLORS[0]
	var bucket: int = int(floor(float(index) * float(PHASE_COLORS.size()) / float(total)))
	return PHASE_COLORS[clampi(bucket, 0, PHASE_COLORS.size() - 1)]


## Resolves explicit `lang` argument or falls back to `DataStore.language`.
static func _resolve_lang(lang: String) -> String:
	var clean: String = lang.strip_edges().to_lower()
	if clean == "en" or clean == "ru":
		return clean
	var loop: MainLoop = Engine.get_main_loop()
	if loop is SceneTree:
		var ds: Node = (loop as SceneTree).root.get_node_or_null("DataStore")
		if ds != null:
			var ds_lang: String = str(ds.get(&"language")).strip_edges().to_lower()
			if ds_lang == "ru":
				return "ru"
	return "en"
