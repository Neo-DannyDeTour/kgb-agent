## Stage 2 Propp archetypes UI, formula summary, and Beat Bank card helpers for Beat Studio.
class_name ProppStudioHelper
extends RefCounted

## Preloaded project schema helper (acyclic).
const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")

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


## Builds compact Propp Archetypes editor in Stage 2 Game Bible and formula summary in MacroPanel.
static func build_stage2_propp_ui(
	stage2_form: VBoxContainer,
	macro_vbox: VBoxContainer,
	on_arch_committed: Callable
) -> Dictionary:
	var arch_panel: PanelContainer = PanelContainer.new()
	arch_panel.name = "ProppArchetypesPanel"
	arch_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	arch_panel.add_theme_stylebox_override(
		&"panel",
		ThemeBuilder.make_flat_box(ThemeBuilder.BG_ELEVATED, ThemeBuilder.BORDER, 4, 10, 8)
	)
	var arch_vbox: VBoxContainer = VBoxContainer.new()
	arch_vbox.add_theme_constant_override(&"separation", 6)
	arch_panel.add_child(arch_vbox)

	var arch_hdr: Label = Label.new()
	arch_hdr.name = "ProppArchetypesHeader"
	arch_hdr.add_theme_font_size_override(&"font_size", 14)
	arch_vbox.add_child(arch_hdr)

	var grid: GridContainer = GridContainer.new()
	grid.name = "ProppArchetypesGrid"
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override(&"h_separation", 12)
	grid.add_theme_constant_override(&"v_separation", 6)
	arch_vbox.add_child(grid)

	var role_labels: Dictionary = {}
	var role_edits: Dictionary = {}
	for key: String in ProjectSchemaCls.PROPP_ARCHETYPE_KEYS:
		var row: HBoxContainer = HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_constant_override(&"separation", 6)
		var lbl: Label = Label.new()
		lbl.custom_minimum_size = Vector2(140, 0)
		lbl.add_theme_font_size_override(&"font_size", 12)
		row.add_child(lbl)
		var edit: LineEdit = LineEdit.new()
		edit.name = "ProppArchetype_%s" % key
		edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		edit.focus_exited.connect(on_arch_committed.bind(key, edit))
		edit.text_submitted.connect(func(_t: String) -> void: on_arch_committed.call(key, edit))
		row.add_child(edit)
		grid.add_child(row)
		role_labels[key] = lbl
		role_edits[key] = edit

	stage2_form.add_child(arch_panel)
	var lore_grid: Node = stage2_form.get_node_or_null("LoreGrid")
	if lore_grid != null:
		stage2_form.move_child(arch_panel, lore_grid.get_index() + 1)

	var sum_panel: PanelContainer = PanelContainer.new()
	sum_panel.name = "ProppFormulaSummaryPanel"
	sum_panel.visible = false
	sum_panel.add_theme_stylebox_override(
		&"panel",
		ThemeBuilder.make_flat_box(ThemeBuilder.BG_ELEVATED, ThemeBuilder.ACCENT, 4, 8, 6)
	)
	var sum_lbl: Label = Label.new()
	sum_lbl.name = "ProppFormulaSummaryLabel"
	sum_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sum_lbl.add_theme_font_size_override(&"font_size", 12)
	sum_panel.add_child(sum_lbl)
	macro_vbox.add_child(sum_panel)

	return {
		"panel": arch_panel,
		"header": arch_hdr,
		"labels": role_labels,
		"edits": role_edits,
		"summary_panel": sum_panel,
		"summary_label": sum_lbl
	}


## Applies EN/RU labels and placeholders to the Stage 2 Propp Archetypes editor.
static func apply_localization(refs: Dictionary) -> void:
	var hdr: Label = refs.get("header") as Label
	if hdr != null:
		hdr.text = Loc.t("propp_archetypes_hdr")
	var labels_var: Variant = refs.get("labels")
	var edits_var: Variant = refs.get("edits")
	var ph_text: String = Loc.t("propp_archetype_ph")
	if labels_var is Dictionary and edits_var is Dictionary:
		var labels: Dictionary = labels_var
		var edits: Dictionary = edits_var
		for key: String in ProjectSchemaCls.PROPP_ARCHETYPE_KEYS:
			var lbl: Label = labels.get(key) as Label
			if lbl != null:
				lbl.text = Loc.t(str(ARCHETYPE_LOC_KEYS.get(key, key)))
			var edit: LineEdit = edits.get(key) as LineEdit
			if edit != null:
				edit.placeholder_text = ph_text


## Populates the 7 Propp archetype LineEdits from `bible["propp_archetypes"]`.
static func apply_archetypes_to_ui(refs: Dictionary, bible: Dictionary) -> void:
	var edits_var: Variant = refs.get("edits")
	if not (edits_var is Dictionary):
		return
	var edits: Dictionary = edits_var
	var arch: Dictionary = ProjectSchemaCls.normalize_propp_archetypes(
		bible.get("propp_archetypes")
	)
	for key: String in ProjectSchemaCls.PROPP_ARCHETYPE_KEYS:
		var edit: LineEdit = edits.get(key) as LineEdit
		if edit != null:
			edit.text = str(arch.get(key, ""))


## Copies current UI archetype LineEdit values into `bible["propp_archetypes"]`.
static func sync_archetypes_from_ui(refs: Dictionary, bible: Dictionary) -> void:
	bible["propp_archetypes"] = collect_archetypes_from_ui(refs)


## Updates a single Propp archetype key in `bible` and returns true if the value changed.
static func commit_archetype_edit(bible: Dictionary, role_key: String, edit: LineEdit) -> bool:
	var arch: Dictionary = ProjectSchemaCls.normalize_propp_archetypes(
		bible.get("propp_archetypes")
	)
	var clean: String = edit.text.strip_edges()
	if str(arch.get(role_key, "")) == clean:
		return false
	arch[role_key] = clean
	bible["propp_archetypes"] = arch
	return true


## Collects normalized 7-key Propp archetype dictionary from UI LineEdits.
static func collect_archetypes_from_ui(refs: Dictionary) -> Dictionary:
	var out: Dictionary = ProjectSchemaCls.make_default_propp_archetypes()
	var edits_var: Variant = refs.get("edits")
	if not (edits_var is Dictionary):
		return out
	var edits: Dictionary = edits_var
	for key: String in ProjectSchemaCls.PROPP_ARCHETYPE_KEYS:
		var edit: LineEdit = edits.get(key) as LineEdit
		if edit != null:
			out[key] = edit.text.strip_edges()
	return out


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


## Appends ordered Beat Bank cards with Propp token metadata in `notes` from a Propp payload.
static func append_formula_cards_to_bank(
	bank: Array,
	beats: Array[int],
	propp_payload: Dictionary,
	next_uid_fn: Callable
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
		bank.append({
			"uid": str(next_uid_fn.call()),
			"beat_ids": card_beats,
			"notes": _format_token_card_note(tok),
			"locked": false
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
