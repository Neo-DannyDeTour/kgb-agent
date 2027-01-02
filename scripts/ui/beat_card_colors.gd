## Shared color tag palette, filter predicates, and UI helpers for Beat Studio cards.
class_name BeatCardColors
extends RefCounted

## Ordered list of supported card color tag identifiers (empty string = default/untagged).
const COLOR_ORDER: Array[String] = ["", "red", "amber", "green", "blue", "purple", "teal"]

## Accent border color for each color tag.
const BORDER_COLORS: Dictionary = {
	"red": Color(0.937255, 0.266667, 0.266667, 1.0),
	"amber": Color(0.960784, 0.619608, 0.043137, 1.0),
	"green": Color(0.203922, 0.827451, 0.600000, 1.0),
	"blue": Color(0.301961, 0.545098, 1.0, 1.0),
	"purple": Color(0.658824, 0.333333, 0.968627, 1.0),
	"teal": Color(0.078431, 0.721569, 0.650980, 1.0)
}

## Subtle tinted dark background color for each color tag.
const BG_COLORS: Dictionary = {
	"red": Color(0.20, 0.11, 0.13, 1.0),
	"amber": Color(0.20, 0.16, 0.10, 1.0),
	"green": Color(0.10, 0.19, 0.15, 1.0),
	"blue": Color(0.10, 0.15, 0.24, 1.0),
	"purple": Color(0.17, 0.12, 0.24, 1.0),
	"teal": Color(0.09, 0.18, 0.19, 1.0)
}

## Localization key for each color tag identifier.
const LOC_KEYS: Dictionary = {
	"": "color_tag_none",
	"red": "color_tag_red",
	"amber": "color_tag_amber",
	"green": "color_tag_green",
	"blue": "color_tag_blue",
	"purple": "color_tag_purple",
	"teal": "color_tag_teal"
}


## Normalizes a color tag string to a valid key or empty string.
static func normalize_tag(raw: Variant) -> String:
	var clean: String = str(raw).strip_edges().to_lower()
	return clean if BORDER_COLORS.has(clean) else ""


## Returns the border color for `tag`, or `fallback` if untagged.
static func get_border_color(tag: String, fallback: Color = ThemeBuilder.ACCENT) -> Color:
	var clean: String = normalize_tag(tag)
	if BORDER_COLORS.has(clean):
		return BORDER_COLORS[clean]
	return fallback


## Returns the tinted background color for `tag`, or `fallback` if untagged.
static func get_bg_color(tag: String, fallback: Color = ThemeBuilder.BG_ELEVATED) -> Color:
	var clean: String = normalize_tag(tag)
	if BG_COLORS.has(clean):
		return BG_COLORS[clean]
	return fallback


## Returns the localized display label for `tag`.
static func get_label(tag: String) -> String:
	var clean: String = normalize_tag(tag)
	var key: String = str(LOC_KEYS.get(clean, "color_tag_none"))
	return Loc.t(key)


## Populates an OptionButton with color filter or color picker items.
static func populate_color_option(
	opt: OptionButton,
	include_all: bool,
	selected_tag: String = ""
) -> void:
	opt.clear()
	var sel_idx: int = 0
	var idx: int = 0
	if include_all:
		opt.add_item(Loc.t("color_filter_all"), idx)
		opt.set_item_metadata(idx, "")
		idx += 1
	for tag: String in COLOR_ORDER:
		if include_all and tag.is_empty():
			continue
		opt.add_item(get_label(tag), idx)
		opt.set_item_metadata(idx, tag)
		if tag == selected_tag and not (include_all and selected_tag.is_empty()):
			sel_idx = idx
		idx += 1
	opt.select(sel_idx)


## Populates a PopupMenu with all color tag options (ID = index in `COLOR_ORDER`).
static func populate_color_popup(popup: PopupMenu) -> void:
	popup.clear()
	for i: int in range(COLOR_ORDER.size()):
		var tag: String = COLOR_ORDER[i]
		var prefix: String = "● " if not tag.is_empty() else "○ "
		popup.add_item(prefix + get_label(tag), i)


## Returns the color tag string corresponding to a `PopupMenu` item ID.
static func tag_from_popup_id(id: int) -> String:
	if id >= 0 and id < COLOR_ORDER.size():
		return COLOR_ORDER[id]
	return ""


## Returns the effective card synopsis string (`synopsis` if present, else legacy `notes`).
static func get_cell_synopsis(cell: Dictionary) -> String:
	if cell.has("synopsis"):
		return str(cell.get("synopsis", ""))
	return str(cell.get("notes", ""))


## Returns true if `cell` matches both `query` (lowercase substring) and `color_filter`.
static func cell_matches_filter(
	cell: Dictionary,
	query: String,
	color_filter: String
) -> bool:
	var clean_color: String = normalize_tag(color_filter)
	if not clean_color.is_empty() and normalize_tag(cell.get("color_tag", "")) != clean_color:
		return false
	var q: String = query.strip_edges().to_lower()
	if q.is_empty():
		return true
	var text_hit: bool = (
		str(cell.get("custom_title", "")).to_lower().contains(q)
		or get_cell_synopsis(cell).to_lower().contains(q)
		or str(cell.get("seq_code", "")).to_lower().contains(q)
	)
	if text_hit:
		return true
	var bids_var: Variant = cell.get("beat_ids")
	if bids_var is Array:
		var tree: SceneTree = Engine.get_main_loop() as SceneTree
		var ds: Node = tree.root.get_node_or_null(^"DataStore") if tree != null and tree.root != null else null
		for b_var: Variant in bids_var as Array:
			var bid: int = int(b_var)
			if bid >= 1 and bid <= 55:
				var t_en: String = str(ds.call(&"get_beat_title", bid, "en")).to_lower() if ds != null else ""
				var t_ru: String = str(ds.call(&"get_beat_title", bid, "ru")).to_lower() if ds != null else ""
				if ("#%d" % bid).contains(q) or t_en.contains(q) or t_ru.contains(q):
					return true
	return false


## Extracts coordinate list from a single or multi-select matrix drag payload onto Beat Bank.
static func extract_bank_drop_coords(data: Variant) -> Array[String]:
	var out: Array[String] = []
	if not (data is Dictionary):
		return out
	var d: Dictionary = data
	var dtype: String = str(d.get("type", ""))
	if dtype == "kgb_matrix_cell":
		var fc: String = str(d.get("from_coord", "")).strip_edges()
		if not fc.is_empty():
			out.append(fc)
	elif dtype == "kgb_matrix_multi":
		var raw_var: Variant = d.get("from_coords")
		if raw_var is Array:
			for item: Variant in raw_var as Array:
				var s: String = str(item).strip_edges()
				if not s.is_empty():
					out.append(s)
	return out


## Applies `tag` to all filled cells in `coords` and returns count of updated cells.
static func apply_bulk_color_tag(cells: Dictionary, coords: Array[String], tag: String) -> int:
	var clean: String = normalize_tag(tag)
	var changed: int = 0
	for coord: String in coords:
		var c_var: Variant = cells.get(coord)
		if c_var is Dictionary:
			var c_d: Dictionary = c_var
			var has_content: bool = (
				not str(c_d.get("custom_title", "")).strip_edges().is_empty()
				or not get_cell_synopsis(c_d).strip_edges().is_empty()
				or (c_d.get("beat_ids") is Array and not (c_d.get("beat_ids") as Array).is_empty())
			)
			if has_content:
				c_d["color_tag"] = clean
				changed += 1
	return changed


## Returns true if at least one coordinate in `coords` refers to a filled cell in `cells`.
static func has_filled_selection(cells: Dictionary, coords: Array[String]) -> bool:
	for coord: String in coords:
		var c_var: Variant = cells.get(coord)
		if c_var is Dictionary:
			var c_d: Dictionary = c_var
			if (
				not str(c_d.get("custom_title", "")).strip_edges().is_empty()
				or not get_cell_synopsis(c_d).strip_edges().is_empty()
				or (c_d.get("beat_ids") is Array and not (c_d.get("beat_ids") as Array).is_empty())
			):
				return true
	return false


## Returns a filtered copy of `cells` keeping only locked beat entries.
static func keep_locked_cells(cells: Dictionary) -> Dictionary:
	var kept: Dictionary = {}
	for key_var: Variant in cells.keys():
		var c_var: Variant = cells[key_var]
		if c_var is Dictionary and bool((c_var as Dictionary).get("locked", false)):
			kept[key_var] = c_var
	return kept


## Returns a filtered copy of `bank` keeping only locked cards (or all when `clear_unlocked=false`).
static func keep_bank_cards(bank: Array, clear_unlocked: bool) -> Array:
	var kept: Array = []
	for card_var: Variant in bank:
		if card_var is Dictionary:
			if not clear_unlocked or bool((card_var as Dictionary).get("locked", false)):
				kept.append(card_var)
	return kept


## Creates a centered [ConfirmationDialog] wired to `on_confirmed` and attached to `parent`.
static func make_confirm_dialog(
	parent: Node,
	dlg_size: Vector2i,
	on_confirmed: Callable
) -> ConfirmationDialog:
	var dlg: ConfirmationDialog = ConfirmationDialog.new()
	dlg.initial_position = Window.WINDOW_INITIAL_POSITION_CENTER_MAIN_WINDOW_SCREEN
	dlg.size = dlg_size
	dlg.confirmed.connect(on_confirmed)
	parent.add_child(dlg)
	return dlg


## Formats a localized string with an integer placeholder or clean fallback.
static func fmt_loc_int(loc_key: String, val: int, fallback: String) -> String:
	var tmpl: String = Loc.t(loc_key)
	if tmpl == loc_key:
		return fallback
	return tmpl % val if tmpl.contains("%d") else "%s (%d)" % [tmpl, val]


## Formats a localized string with a string placeholder or clean fallback.
static func fmt_loc_str(loc_key: String, val: String, fallback: String) -> String:
	var tmpl: String = Loc.t(loc_key)
	if tmpl == loc_key:
		return fallback
	return tmpl % val if tmpl.contains("%s") else "%s: %s" % [tmpl, val]


## Appends beat IDs from a Propp formula into `bank` using `next_uid_fn`.
static func append_formula_beats_to_bank(
	bank: Array,
	beats: Array[int],
	next_uid_fn: Callable
) -> void:
	for beat_id: int in beats:
		bank.append({
			"uid": str(next_uid_fn.call()),
			"beat_ids": [clampi(beat_id, 1, 55)],
			"synopsis": "",
			"notes": "",
			"locked": false
		})


## Finds the index of a bank card matching `uid`, or `-1` if missing.
static func find_bank_index(bank: Array, uid: String) -> int:
	for i: int in range(bank.size()):
		var item_var: Variant = bank[i]
		if item_var is Dictionary and str((item_var as Dictionary).get("uid", "")) == uid:
			return i
	return -1


## Refreshes a legacy saved sessions OptionButton and load Button from `DataStore`.
static func refresh_session_dropdown(opt: OptionButton, load_btn: Button) -> void:
	opt.clear()
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var ds: Node = tree.root.get_node_or_null(^"DataStore") if tree != null and tree.root != null else null
	var sessions_var: Variant = ds.call(&"list_sessions") if ds != null else []
	var sessions: Array[String] = []
	if sessions_var is Array:
		for s_var: Variant in (sessions_var as Array):
			sessions.append(str(s_var))
	opt.disabled = sessions.is_empty()
	load_btn.disabled = sessions.is_empty()
	if sessions.is_empty():
		opt.add_item("—", 0)
		return
	for i: int in range(sessions.size()):
		opt.add_item(sessions[i], i)
