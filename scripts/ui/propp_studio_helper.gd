## Stage 2 Propp archetypes UI, formula summary, and Beat Bank card helpers for Beat Studio.
class_name ProppStudioHelper
extends RefCounted

## Preloaded helpers (acyclic).
const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")
const EntityRegistryCls = preload("res://scripts/data/entity_registry.gd")
const ProppArchetypeLinksCls = preload("res://scripts/data/propp_archetype_links.gd")

## Mapping from canonical Propp archetype key to localization label key.
const ARCHETYPE_LOC_KEYS: Dictionary = {
	"hero": "propp_role_hero",
	"villain": "propp_role_villain",
	"donor": "propp_role_donor",
	"helper": "propp_role_helper",
	"princess": "propp_role_princess",
	"dispatcher": "propp_role_dispatcher",
	"false_hero": "propp_role_false_hero"
}

## Minimum panel width in pixels required for two-column Propp archetypes layout.
const PROPP_TWO_COL_MIN_WIDTH: float = 660.0


## Builds compact Propp Archetypes editor in Stage 2 Game Bible and formula summary in MacroPanel.
static func build_stage2_propp_ui(
	stage2_form: VBoxContainer,
	macro_vbox: VBoxContainer,
	on_arch_committed: Callable,
	on_use_protag: Callable = Callable()
) -> Dictionary:
	var arch_panel: PanelContainer = PanelContainer.new()
	arch_panel.name = "ProppArchetypesPanel"
	arch_panel.clip_contents = true
	arch_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	arch_panel.add_theme_stylebox_override(
		&"panel",
		ThemeBuilder.make_flat_box(ThemeBuilder.BG_ELEVATED, ThemeBuilder.BORDER, 4, 10, 8)
	)
	var arch_vbox: VBoxContainer = VBoxContainer.new()
	arch_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	arch_vbox.add_theme_constant_override(&"separation", 6)
	arch_panel.add_child(arch_vbox)

	var hdr_row: HBoxContainer = HBoxContainer.new()
	hdr_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr_row.add_theme_constant_override(&"separation", 8)
	arch_vbox.add_child(hdr_row)

	var arch_hdr: Label = Label.new()
	arch_hdr.name = "ProppArchetypesHeader"
	arch_hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	arch_hdr.clip_text = true
	arch_hdr.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	arch_hdr.add_theme_font_size_override(&"font_size", 14)
	hdr_row.add_child(arch_hdr)

	var auto_hero_btn: Button = Button.new()
	auto_hero_btn.name = "ProppAutoHeroBtn"
	auto_hero_btn.add_theme_font_size_override(&"font_size", 11)
	if on_use_protag.is_valid():
		auto_hero_btn.pressed.connect(on_use_protag)
	hdr_row.add_child(auto_hero_btn)

	var grid: GridContainer = GridContainer.new()
	grid.name = "ProppArchetypesGrid"
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override(&"h_separation", 12)
	grid.add_theme_constant_override(&"v_separation", 6)
	arch_vbox.add_child(grid)

	var role_labels: Dictionary = {}
	var role_pickers: Dictionary = {}
	var role_edits: Dictionary = {}
	for key: String in ProjectSchemaCls.PROPP_ARCHETYPE_KEYS:
		var row: HBoxContainer = HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_constant_override(&"separation", 6)
		var lbl: Label = Label.new()
		lbl.custom_minimum_size = Vector2(110, 0)
		lbl.clip_text = true
		lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		lbl.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		lbl.add_theme_font_size_override(&"font_size", 12)
		row.add_child(lbl)

		var picker: OptionButton = OptionButton.new()
		picker.name = "ProppArchetypePicker_%s" % key
		picker.custom_minimum_size = Vector2(100, 0)
		picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		picker.clip_text = true
		picker.fit_to_longest_item = false
		picker.add_theme_font_size_override(&"font_size", 12)
		picker.add_item("", 0)
		picker.set_item_metadata(0, "")
		ThemeBuilder.bind_option_tooltip(picker)
		row.add_child(picker)

		var edit: LineEdit = LineEdit.new()
		edit.name = "ProppArchetype_%s" % key
		edit.custom_minimum_size = Vector2(80, 0)
		edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		edit.add_theme_font_size_override(&"font_size", 12)
		row.add_child(edit)

		picker.item_selected.connect(
			_on_picker_item_selected.bind(key, picker, edit, on_arch_committed)
		)
		edit.focus_exited.connect(_on_edit_committed.bind(key, on_arch_committed))
		edit.text_submitted.connect(_on_edit_submitted.bind(key, on_arch_committed))

		grid.add_child(row)
		role_labels[key] = lbl
		role_pickers[key] = picker
		role_edits[key] = edit

	arch_panel.resized.connect(_update_propp_grid_columns.bind(arch_panel, grid))

	stage2_form.add_child(arch_panel)
	var lore_grid: Node = stage2_form.get_node_or_null("LoreGrid")
	if lore_grid != null:
		stage2_form.move_child(arch_panel, lore_grid.get_index() + 1)

	var sum_panel: PanelContainer = PanelContainer.new()
	sum_panel.name = "ProppFormulaSummaryPanel"
	sum_panel.visible = false
	sum_panel.clip_contents = true
	sum_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sum_panel.add_theme_stylebox_override(
		&"panel",
		ThemeBuilder.make_flat_box(ThemeBuilder.BG_ELEVATED, ThemeBuilder.ACCENT, 4, 8, 6)
	)
	var sum_lbl: Label = Label.new()
	sum_lbl.name = "ProppFormulaSummaryLabel"
	sum_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sum_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sum_lbl.add_theme_font_size_override(&"font_size", 12)
	sum_panel.add_child(sum_lbl)
	macro_vbox.add_child(sum_panel)

	return {
		"panel": arch_panel,
		"grid": grid,
		"header": arch_hdr,
		"auto_hero_btn": auto_hero_btn,
		"labels": role_labels,
		"pickers": role_pickers,
		"edits": role_edits,
		"summary_panel": sum_panel,
		"summary_label": sum_lbl
	}


## Switches Propp archetype grid between 1 and 2 columns at the 660px panel width threshold.
static func _update_propp_grid_columns(
	arch_panel: PanelContainer,
	grid: GridContainer
) -> void:
	if not is_instance_valid(arch_panel) or not is_instance_valid(grid):
		return
	var avail_w: float = arch_panel.size.x
	if avail_w <= 0.0:
		return
	var target_cols: int = 1 if avail_w < PROPP_TWO_COL_MIN_WIDTH else 2
	if grid.columns != target_cols:
		grid.columns = target_cols


## Handles picker selection by toggling fallback editability and notifying commit callback.
static func _on_picker_item_selected(
	idx: int,
	role_key: String,
	picker: OptionButton,
	edit: LineEdit,
	on_arch_committed: Callable
) -> void:
	var eid: String = str(picker.get_item_metadata(idx)) if idx >= 0 else ""
	if not eid.is_empty():
		var ent_name: String = str(picker.get_meta("ent_name_" + eid, "")).strip_edges()
		if not ent_name.is_empty():
			edit.text = ent_name
		edit.editable = false
	else:
		edit.editable = true
	if on_arch_committed.is_valid():
		on_arch_committed.call(role_key)


## Forwards LineEdit focus-out commit to `on_arch_committed`.
static func _on_edit_committed(role_key: String, on_arch_committed: Callable) -> void:
	if on_arch_committed.is_valid():
		on_arch_committed.call(role_key)


## Forwards LineEdit Enter submit to `on_arch_committed`.
static func _on_edit_submitted(
	_text: String,
	role_key: String,
	on_arch_committed: Callable
) -> void:
	if on_arch_committed.is_valid():
		on_arch_committed.call(role_key)


## Applies EN/RU labels, button text, and placeholders to the Stage 2 Propp Archetypes editor.
static func apply_localization(refs: Dictionary) -> void:
	var hdr: Label = refs.get("header") as Label
	if hdr != null:
		hdr.text = Loc.t("propp_archetypes_hdr")
		ThemeBuilder.set_label_tooltip(hdr, hdr.text)
	var auto_btn: Button = refs.get("auto_hero_btn") as Button
	if auto_btn != null:
		auto_btn.text = Loc.t("propp_use_protagonist_btn")
		auto_btn.tooltip_text = Loc.t("propp_use_protagonist_tip")
	var labels_var: Variant = refs.get("labels")
	var pickers_var: Variant = refs.get("pickers")
	var edits_var: Variant = refs.get("edits")
	var ph_text: String = Loc.t("propp_archetype_ph")
	var custom_opt: String = Loc.t("propp_archetype_custom_opt")
	if labels_var is Dictionary and edits_var is Dictionary:
		var labels: Dictionary = labels_var
		var edits: Dictionary = edits_var
		var pickers: Dictionary = pickers_var if pickers_var is Dictionary else {}
		for key: String in ProjectSchemaCls.PROPP_ARCHETYPE_KEYS:
			var lbl: Label = labels.get(key) as Label
			if lbl != null:
				lbl.text = Loc.t(str(ARCHETYPE_LOC_KEYS.get(key, key)))
				ThemeBuilder.set_label_tooltip(lbl, lbl.text)
			var picker: OptionButton = pickers.get(key) as OptionButton
			if picker != null and picker.item_count > 0:
				picker.set_item_text(0, custom_opt)
				ThemeBuilder.sync_option_tooltip(picker)
			var edit: LineEdit = edits.get(key) as LineEdit
			if edit != null:
				edit.placeholder_text = ph_text


## Defaults an empty `hero` archetype slot to the active protagonist entity if available.
static func default_empty_hero_to_protagonist(bible: Dictionary) -> bool:
	var arch: Dictionary = ProjectSchemaCls.normalize_propp_archetypes(
		bible.get("propp_archetypes")
	)
	var hero_parsed: Dictionary = ProppArchetypeLinksCls.parse_binding(arch.get("hero"))
	if (
		not str(hero_parsed.get("entity_id", "")).is_empty()
		or not str(hero_parsed.get("label", "")).is_empty()
	):
		return false
	var protags: Array[Dictionary] = EntityRegistryCls.get_protagonists(bible)
	if protags.is_empty():
		return false
	var first_p: Dictionary = protags[0]
	var eid: String = str(first_p.get("id", "")).strip_edges()
	var dname: String = str(first_p.get("display_name", "")).strip_edges()
	if eid.is_empty():
		return false
	arch["hero"] = ProppArchetypeLinksCls.make_binding(eid, dname)
	bible["propp_archetypes"] = arch
	return true


## Populates the 7 Propp archetype entity pickers and fallback LineEdits from `bible`.
static func apply_archetypes_to_ui(
	refs: Dictionary,
	bible: Dictionary,
	default_hero_to_protagonist: bool = false
) -> void:
	if default_hero_to_protagonist:
		default_empty_hero_to_protagonist(bible)
	var edits_var: Variant = refs.get("edits")
	if not (edits_var is Dictionary):
		return
	var edits: Dictionary = edits_var
	var pickers_var: Variant = refs.get("pickers")
	var pickers: Dictionary = pickers_var if pickers_var is Dictionary else {}
	var arch: Dictionary = ProjectSchemaCls.normalize_propp_archetypes(
		bible.get("propp_archetypes")
	)
	var ordered_ents: Array[Dictionary] = _collect_ordered_entities(bible)
	var entity_map: Dictionary = ProppArchetypeLinksCls.build_entity_map_from_array(
		bible.get("entities")
	)
	var custom_opt: String = Loc.t("propp_archetype_custom_opt")
	for key: String in ProjectSchemaCls.PROPP_ARCHETYPE_KEYS:
		var parsed: Dictionary = ProppArchetypeLinksCls.parse_binding(arch.get(key))
		var eid: String = str(parsed.get("entity_id", ""))
		var lbl_txt: String = ProppArchetypeLinksCls.resolve_display_name(
			arch.get(key), entity_map
		)
		var picker: OptionButton = pickers.get(key) as OptionButton
		var matched_entity: bool = false
		if picker != null:
			matched_entity = _populate_entity_picker(picker, ordered_ents, eid, custom_opt)
			ThemeBuilder.sync_option_tooltip(picker)
		var edit: LineEdit = edits.get(key) as LineEdit
		if edit != null:
			edit.text = lbl_txt
			edit.editable = not matched_entity


## Copies current UI archetype selections into `bible["propp_archetypes"]`.
static func sync_archetypes_from_ui(refs: Dictionary, bible: Dictionary) -> void:
	bible["propp_archetypes"] = collect_archetypes_from_ui(refs)


## Updates a single Propp archetype key in `bible` from UI controls; returns true if changed.
static func commit_archetype_control(
	bible: Dictionary,
	refs: Dictionary,
	role_key: String
) -> bool:
	var arch: Dictionary = ProjectSchemaCls.normalize_propp_archetypes(
		bible.get("propp_archetypes")
	)
	var next_val: Variant = _read_role_value_from_ui(refs, role_key)
	var prev_parsed: Dictionary = ProppArchetypeLinksCls.parse_binding(arch.get(role_key))
	var next_parsed: Dictionary = ProppArchetypeLinksCls.parse_binding(next_val)
	if (
		str(prev_parsed.get("entity_id", "")) == str(next_parsed.get("entity_id", ""))
		and str(prev_parsed.get("label", "")) == str(next_parsed.get("label", ""))
	):
		return false
	arch[role_key] = next_val
	bible["propp_archetypes"] = arch
	return true


## Collects normalized 7-key Propp archetype dictionary from UI pickers and fallback LineEdits.
static func collect_archetypes_from_ui(refs: Dictionary) -> Dictionary:
	var out: Dictionary = ProjectSchemaCls.make_default_propp_archetypes()
	for key: String in ProjectSchemaCls.PROPP_ARCHETYPE_KEYS:
		out[key] = _read_role_value_from_ui(refs, key)
	return out


## Reads a single archetype slot value from picker + fallback LineEdit.
static func _read_role_value_from_ui(refs: Dictionary, role_key: String) -> Variant:
	var pickers_var: Variant = refs.get("pickers")
	var edits_var: Variant = refs.get("edits")
	var eid: String = ""
	var ent_name: String = ""
	if pickers_var is Dictionary:
		var picker: OptionButton = (pickers_var as Dictionary).get(role_key) as OptionButton
		if picker != null and picker.selected >= 0:
			eid = str(picker.get_item_metadata(picker.selected)).strip_edges()
			if not eid.is_empty():
				ent_name = str(picker.get_meta("ent_name_" + eid, "")).strip_edges()
	var edit_txt: String = ""
	if edits_var is Dictionary:
		var edit: LineEdit = (edits_var as Dictionary).get(role_key) as LineEdit
		if edit != null:
			edit_txt = edit.text.strip_edges()
	if not eid.is_empty():
		var final_lbl: String = ent_name if not ent_name.is_empty() else edit_txt
		return ProppArchetypeLinksCls.make_binding(eid, final_lbl)
	return edit_txt


## Returns entities ordered with protagonists first, then characters/enemies, then other types.
static func _collect_ordered_entities(bible: Dictionary) -> Array[Dictionary]:
	var ents_var: Variant = bible.get("entities")
	if not (ents_var is Array):
		return []
	var protags: Array[Dictionary] = []
	var actors: Array[Dictionary] = []
	var others: Array[Dictionary] = []
	for item_var: Variant in ents_var as Array:
		if not (item_var is Dictionary):
			continue
		var ent: Dictionary = item_var
		var etype: String = str(ent.get("type", "character")).to_lower()
		if etype == "character" and bool(ent.get("is_protagonist", false)):
			protags.append(ent)
		elif etype == "character" or etype == "enemy":
			actors.append(ent)
		else:
			others.append(ent)
	protags.append_array(actors)
	protags.append_array(others)
	return protags


## Populates `picker` with Custom option + `entities`, selecting `target_eid`; returns if matched.
static func _populate_entity_picker(
	picker: OptionButton,
	entities: Array[Dictionary],
	target_eid: String,
	custom_opt_label: String
) -> bool:
	picker.clear()
	picker.add_item(custom_opt_label, 0)
	picker.set_item_metadata(0, "")
	var sel_idx: int = 0
	var matched: bool = false
	for i: int in range(entities.size()):
		var ent: Dictionary = entities[i]
		var eid: String = str(ent.get("id", "")).strip_edges()
		if eid.is_empty():
			continue
		var dname: String = str(ent.get("display_name", eid)).strip_edges()
		var role: String = str(ent.get("role", "")).strip_edges()
		var etype: String = str(ent.get("type", "character")).to_lower()
		var is_protag: bool = (etype == "character" and bool(ent.get("is_protagonist", false)))
		var prefix: String = "★ " if is_protag else ""
		var item_lbl: String = "%s%s" % [prefix, dname]
		if not role.is_empty():
			item_lbl += " [%s]" % role
		var item_idx: int = picker.item_count
		picker.add_item(item_lbl, item_idx)
		picker.set_item_metadata(item_idx, eid)
		picker.set_meta("ent_name_" + eid, dname)
		if not target_eid.is_empty() and eid == target_eid:
			sel_idx = item_idx
			matched = true
	picker.select(sel_idx)
	return matched


## Updates the active chapter Propp formula summary banner in Stage 2 MacroPanel.
static func refresh_formula_summary(refs: Dictionary, ch: Dictionary) -> void:
	var panel: PanelContainer = refs.get("summary_panel") as PanelContainer
	var lbl: Label = refs.get("summary_label") as Label
	if panel == null or lbl == null:
		return
	var propp: Dictionary = ProjectSchemaCls.normalize_chapter_propp(ch.get("propp"))
	var formula_str: String = str(propp.get("formula_string", "")).strip_edges()
	var moves_var: Variant = propp.get("moves")
	var toks_var: Variant = propp.get("tokens")
	var move_cnt: int = (moves_var as Array).size() if moves_var is Array else 0
	var tok_cnt: int = (toks_var as Array).size() if toks_var is Array else 0
	if not formula_str.is_empty():
		panel.visible = true
		var tmpl: String = Loc.t("propp_formula_summary_fmt")
		lbl.text = tmpl % [move_cnt, tok_cnt, formula_str]
	elif str(ch.get("framework_id", "")).to_lower() == "propp":
		panel.visible = true
		lbl.text = Loc.t("propp_formula_empty_hint")
	else:
		panel.visible = false
		lbl.text = ""


## Appends ordered Beat Bank cards with immutable `framework_meta` and sphere `entity_tags`.
static func append_formula_cards_to_bank(
	bank: Array,
	beats: Array[int],
	propp_payload: Dictionary,
	next_uid_fn: Callable,
	bible: Dictionary = {}
) -> void:
	var norm_propp: Dictionary = ProjectSchemaCls.normalize_chapter_propp(propp_payload)
	var toks_var: Variant = norm_propp.get("tokens")
	var toks: Array = toks_var if toks_var is Array else []
	if toks.is_empty():
		for beat_id: int in beats:
			bank.append({
				"uid": str(next_uid_fn.call()),
				"beat_ids": [clampi(beat_id, 1, 55)],
				"notes": "",
				"locked": false
			})
		return
	for tok_var: Variant in toks:
		if not (tok_var is Dictionary):
			continue
		var tok: Dictionary = tok_var
		var card_beats: Array[int] = []
		var b_var: Variant = tok.get("beats")
		if b_var is Array:
			for bid_v: Variant in b_var:
				var bid: int = clampi(int(bid_v), 1, 55)
				if not card_beats.has(bid):
					card_beats.append(bid)
		var sym: String = str(tok.get("symbol", "")).strip_edges()
		var raw_s: String = str(tok.get("raw", "")).strip_edges()
		var fn_num: int = ProppArchetypeLinksCls.get_symbol_number(sym)
		var stage_id: String = "propp_%d" % fn_num if fn_num >= 0 else sym
		var fw_meta: Dictionary = ProppArchetypeLinksCls.normalize_framework_meta({
			"framework_id": "propp",
			"stage_id": stage_id,
			"propp_symbol": sym,
			"propp_subtype": raw_s if raw_s != sym else "",
			"move_index": int(tok.get("move_index", 0)),
			"move_label": str(tok.get("move_label", "")).strip_edges(),
			"repeat": maxi(1, int(tok.get("repeat", 1)))
		})
		var sphere_tags: Dictionary = ProppArchetypeLinksCls.build_sphere_entity_tags(sym, bible)
		var note_str: String = _format_token_card_note(tok)
		bank.append({
			"uid": str(next_uid_fn.call()),
			"beat_ids": card_beats,
			"synopsis": note_str,
			"notes": note_str,
			"locked": false,
			"entity_tags": sphere_tags,
			"framework_meta": fw_meta
		})


## Formats a concise Beat Bank card note containing move, Propp symbol, name, subtype, and repeat.
static func _format_token_card_note(tok: Dictionary) -> String:
	var mv_lbl: String = str(tok.get("move_label", "")).strip_edges()
	var raw_s: String = str(tok.get("raw", "")).strip_edges()
	var fn_name: String = str(tok.get("name", "")).strip_edges()
	var sub_desc: String = str(tok.get("subtype_desc", "")).strip_edges()
	var rep: int = int(tok.get("repeat", 1))
	var prefix: String = "[%s] " % mv_lbl if not mv_lbl.is_empty() else ""
	var rep_tag: String = " (×%d)" % rep if rep > 1 else ""
	if not sub_desc.is_empty():
		return "%s%s%s — %s: %s" % [prefix, raw_s, rep_tag, fn_name, sub_desc]
	return "%s%s%s — %s" % [prefix, raw_s, rep_tag, fn_name]
