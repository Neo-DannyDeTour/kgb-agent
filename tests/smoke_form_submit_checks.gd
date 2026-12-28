## Smoke checks for FormSubmitHelper and inline action LineEdit Enter submission.
extends RefCounted

const PROVIDER_PROPS: Array[String] = [
	"provider", "ollama_model", "gemini_model", "gemini_api_key",
	"claude_model", "claude_api_key", "openai_model", "openai_api_key",
	"custom_base_url", "custom_api_key", "custom_model", "custom_preset_name"
]


## Runs unit checks for FormSubmitHelper and integration checks across all 4 tabs.
static func run_all(root: Node, data_store: Node, check_fn: Callable) -> void:
	_test_helper_unit_guards(check_fn)
	_test_ai_settings_forms(root, data_store, check_fn)
	_test_projects_tab_forms(root, data_store, check_fn)
	_test_propp_palette_form(root, check_fn)
	_test_beat_studio_session_form(root, check_fn)


## Verifies stateless FormSubmitHelper guards without requiring a scene tree.
static func _test_helper_unit_guards(check_fn: Callable) -> void:
	var helper_cls: GDScript = (
		ResourceLoader.load("res://scripts/ui/form_submit_helper.gd") as GDScript
	)
	var state: Dictionary = {"count": 0}
	var inc: Callable = func() -> void: state["count"] = int(state["count"]) + 1

	helper_cls.call(&"bind_submit", null, inc)
	check_fn.call(
		not bool(helper_cls.call(&"can_submit", null)),
		"FormSubmitHelper rejects null LineEdit"
	)

	var edit: LineEdit = LineEdit.new()
	var btn: Button = Button.new()
	helper_cls.call(&"bind_submit", edit, inc, btn, true)
	helper_cls.call(&"bind_submit", edit, inc, btn, true)
	var conns: Array = edit.text_submitted.get_connections()
	check_fn.call(
		conns.size() == 1,
		"FormSubmitHelper prevents duplicate text_submitted connections"
	)

	edit.text = "   "
	edit.text_submitted.emit("   ")
	check_fn.call(int(state["count"]) == 0, "FormSubmitHelper blocks blank trimmed text")

	edit.text = "valid"
	btn.disabled = true
	edit.text_submitted.emit("valid")
	check_fn.call(int(state["count"]) == 0, "FormSubmitHelper blocks disabled action Button")

	btn.disabled = false
	btn.visible = false
	edit.text_submitted.emit("valid")
	check_fn.call(int(state["count"]) == 0, "FormSubmitHelper blocks hidden action Button")

	btn.visible = true
	edit.text_submitted.emit("valid")
	check_fn.call(int(state["count"]) == 1, "FormSubmitHelper invokes action when guards pass")

	btn.free()
	edit.text_submitted.emit("valid")
	check_fn.call(int(state["count"]) == 1, "FormSubmitHelper guards against freed action Button")
	edit.free()

	var main_edit: LineEdit = LineEdit.new()
	var aux_edit: LineEdit = LineEdit.new()
	var req_btn: Button = Button.new()
	helper_cls.call(&"bind_submit", aux_edit, inc, req_btn, true, main_edit)
	main_edit.text = "   "
	aux_edit.text = "Chapter 1"
	aux_edit.text_submitted.emit("Chapter 1")
	check_fn.call(
		int(state["count"]) == 1,
		"FormSubmitHelper blocks aux LineEdit when required_edit is blank"
	)
	main_edit.text = "Project Title"
	aux_edit.text = ""
	aux_edit.text_submitted.emit("")
	check_fn.call(
		int(state["count"]) == 2,
		"FormSubmitHelper submits aux LineEdit when required_edit is non-empty"
	)
	main_edit.free()
	aux_edit.text_submitted.emit("")
	check_fn.call(
		int(state["count"]) == 2,
		"FormSubmitHelper guards against freed required_edit"
	)
	req_btn.free()
	aux_edit.free()


## Verifies all 9 action LineEdit inputs and preserved handlers in ai_settings_tab.tscn.
static func _test_ai_settings_forms(root: Node, data_store: Node, check_fn: Callable) -> void:
	var res: Resource = ResourceLoader.load("res://scenes/tabs/ai_settings_tab.tscn")
	if not (res is PackedScene):
		check_fn.call(false, "AISettingsTab scene loads for form submit checks")
		return
	var backup: Dictionary = {}
	for prop: String in PROVIDER_PROPS:
		backup[prop] = str(data_store.get(StringName(prop)))

	var tab: Node = (res as PackedScene).instantiate()
	root.add_child(tab)

	var pull_edit: LineEdit = tab.get(&"_custom_pull_edit") as LineEdit
	var api_key_edit: LineEdit = tab.get(&"_api_key_edit") as LineEdit
	var model_edit: LineEdit = tab.get(&"_custom_model_edit") as LineEdit
	var export_edit: LineEdit = tab.get(&"_export_dir_edit") as LineEdit
	var cloud_ui_v: Variant = tab.get(&"_cloud_ui")
	var cloud_ui: Dictionary = cloud_ui_v if cloud_ui_v is Dictionary else {}

	var wired_ok: bool = (
		pull_edit != null and not pull_edit.text_submitted.get_connections().is_empty()
		and api_key_edit != null and not api_key_edit.text_submitted.get_connections().is_empty()
		and model_edit != null and not model_edit.text_submitted.get_connections().is_empty()
		and export_edit != null and not export_edit.text_submitted.get_connections().is_empty()
	)
	for pid: String in ["claude", "openai", "custom"]:
		var refs_v: Variant = cloud_ui.get(pid)
		var refs: Dictionary = refs_v if refs_v is Dictionary else {}
		var k_edit: LineEdit = refs.get("key_edit") as LineEdit
		var m_edit: LineEdit = refs.get("model_edit") as LineEdit
		if (
			k_edit == null or k_edit.text_submitted.get_connections().is_empty()
			or m_edit == null or m_edit.text_submitted.get_connections().is_empty()
		):
			wired_ok = false
		if pid == "custom":
			var u_edit: LineEdit = refs.get("url_edit") as LineEdit
			if u_edit == null or u_edit.text_submitted.get_connections().is_empty():
				wired_ok = false
	check_fn.call(
		wired_ok,
		"AISettingsTab wires text_submitted on all 9 action LineEdits plus export/url"
	)

	var pull_lbl: Label = tab.get(&"_pull_status_label") as Label
	var before_pull_txt: String = pull_lbl.text if pull_lbl != null else ""
	pull_edit.text = "   "
	pull_edit.text_submitted.emit("   ")
	check_fn.call(
		pull_lbl != null and pull_lbl.text == before_pull_txt,
		"AISettingsTab CustomPullEdit ignores blank Enter"
	)

	var ai_backend: Node = root.get_node_or_null("/root/AIBackend")
	tab.call(&"_on_ollama_status_changed", true, "")
	pull_edit.text = "llama3.2:1b"
	pull_edit.text_submitted.emit("llama3.2:1b")
	check_fn.call(
		pull_lbl != null and pull_lbl.text.contains("llama3.2:1b"),
		"AISettingsTab CustomPullEdit triggers pull on Enter"
	)
	if ai_backend != null:
		ai_backend.call(&"cancel_ollama_pull")

	model_edit.text = "gemini-submit-smoke"
	model_edit.text_submitted.emit("gemini-submit-smoke")
	check_fn.call(
		str(data_store.get(&"gemini_model")) == "gemini-submit-smoke",
		"AISettingsTab CustomModelEdit submits Gemini model on Enter"
	)

	api_key_edit.text = "gk_submit_smoke"
	api_key_edit.text_submitted.emit("gk_submit_smoke")
	check_fn.call(
		str(data_store.get(&"gemini_api_key")) == "gk_submit_smoke",
		"AISettingsTab ApiKeyEdit saves Gemini key on Enter"
	)

	var claude_refs: Dictionary = cloud_ui.get("claude", {}) as Dictionary
	var claude_key: LineEdit = claude_refs.get("key_edit") as LineEdit
	var claude_model: LineEdit = claude_refs.get("model_edit") as LineEdit
	claude_key.text = "ck_submit_smoke"
	claude_key.text_submitted.emit("ck_submit_smoke")
	claude_model.text = "claude-submit-smoke"
	claude_model.text_submitted.emit("claude-submit-smoke")
	check_fn.call(
		str(data_store.get(&"claude_api_key")) == "ck_submit_smoke"
		and str(data_store.get(&"claude_model")) == "claude-submit-smoke",
		"AISettingsTab cloud key_edit and model_edit submit on Enter"
	)

	var openai_refs: Dictionary = cloud_ui.get("openai", {}) as Dictionary
	var openai_key: LineEdit = openai_refs.get("key_edit") as LineEdit
	var openai_model: LineEdit = openai_refs.get("model_edit") as LineEdit
	var prev_openai: String = str(data_store.get(&"openai_model"))
	openai_model.text = "   "
	openai_model.text_submitted.emit("   ")
	check_fn.call(
		str(data_store.get(&"openai_model")) == prev_openai,
		"AISettingsTab cloud model_edit ignores blank Enter"
	)
	openai_key.text = "ok_submit_smoke"
	openai_key.text_submitted.emit("ok_submit_smoke")
	openai_model.text = "openai-submit-smoke"
	openai_model.text_submitted.emit("openai-submit-smoke")
	check_fn.call(
		str(data_store.get(&"openai_api_key")) == "ok_submit_smoke"
		and str(data_store.get(&"openai_model")) == "openai-submit-smoke",
		"AISettingsTab openai key_edit and model_edit submit on Enter"
	)

	var custom_refs: Dictionary = cloud_ui.get("custom", {}) as Dictionary
	var custom_key: LineEdit = custom_refs.get("key_edit") as LineEdit
	var custom_model: LineEdit = custom_refs.get("model_edit") as LineEdit
	custom_key.text = "cust_submit_smoke"
	custom_key.text_submitted.emit("cust_submit_smoke")
	custom_model.text = "custom-submit-smoke"
	custom_model.text_submitted.emit("custom-submit-smoke")
	check_fn.call(
		str(data_store.get(&"custom_api_key")) == "cust_submit_smoke"
		and str(data_store.get(&"custom_model")) == "custom-submit-smoke",
		"AISettingsTab custom key_edit and model_edit submit on Enter"
	)

	root.remove_child(tab)
	tab.free()

	for prop: String in PROVIDER_PROPS:
		data_store.set(StringName(prop), str(backup[prop]))
	data_store.call(&"save_settings")
	data_store.call(&"_load_settings")


## Verifies TitleEdit and FirstChapterEdit Enter submission and blank-title guard in ProjectsTab.
static func _test_projects_tab_forms(root: Node, data_store: Node, check_fn: Callable) -> void:
	var res: Resource = ResourceLoader.load("res://scenes/tabs/projects_tab.tscn")
	if not (res is PackedScene):
		check_fn.call(false, "ProjectsTab scene loads for form submit checks")
		return
	var prev_active: String = str(data_store.get(&"active_project_id"))
	var tab: Node = (res as PackedScene).instantiate()
	root.add_child(tab)

	var title_edit: LineEdit = tab.get(&"_title_edit") as LineEdit
	var first_ch_edit: LineEdit = tab.get(&"_first_ch_edit") as LineEdit
	check_fn.call(
		title_edit != null and not title_edit.text_submitted.get_connections().is_empty()
		and first_ch_edit != null and not first_ch_edit.text_submitted.get_connections().is_empty(),
		"ProjectsTab wires text_submitted on TitleEdit and FirstChapterEdit"
	)

	var created_ids: Array[String] = []
	var events_node: Node = root.get_node_or_null("/root/Events")
	var on_created: Callable = func(pid: String) -> void: created_ids.append(pid)
	if events_node != null:
		events_node.connect(&"project_created", on_created)

	title_edit.text = "   "
	first_ch_edit.text = "Prologue"
	title_edit.text_submitted.emit("   ")
	first_ch_edit.text_submitted.emit("Prologue")
	check_fn.call(
		created_ids.is_empty(),
		"ProjectsTab blocks Enter submit on both fields when TitleEdit is blank"
	)

	title_edit.text = "__smoke_submit_proj_a"
	first_ch_edit.text = ""
	title_edit.text_submitted.emit("__smoke_submit_proj_a")
	check_fn.call(
		created_ids.size() == 1,
		"ProjectsTab TitleEdit creates and opens project on Enter when non-empty"
	)

	title_edit.text = "__smoke_submit_proj_b"
	first_ch_edit.text = ""
	first_ch_edit.text_submitted.emit("")
	check_fn.call(
		created_ids.size() == 2,
		"ProjectsTab FirstChapterEdit creates project on Enter when TitleEdit is non-empty"
	)

	if events_node != null and events_node.is_connected(&"project_created", on_created):
		events_node.disconnect(&"project_created", on_created)

	root.remove_child(tab)
	tab.free()

	for pid: String in created_ids:
		data_store.call(&"delete_project", pid)
	data_store.set(&"active_project_id", prev_active)


## Verifies FormulaEdit Enter submission respects SendToStudioBtn disabled state in Propp Lab.
static func _test_propp_palette_form(root: Node, check_fn: Callable) -> void:
	var res: Resource = ResourceLoader.load("res://scenes/tabs/propp_lab_tab.tscn")
	if not (res is PackedScene):
		check_fn.call(false, "ProppLabTab scene loads for form submit checks")
		return
	var tab: Node = (res as PackedScene).instantiate()
	root.add_child(tab)

	var formula_edit: LineEdit = tab.find_child("FormulaEdit", true, false) as LineEdit
	var send_btn: Button = tab.find_child("SendToStudioBtn", true, false) as Button
	check_fn.call(
		formula_edit != null and send_btn != null
		and not formula_edit.text_submitted.get_connections().is_empty(),
		"ProppPalettePanel wires text_submitted on FormulaEdit"
	)

	var sent_state: Dictionary = {"count": 0}
	var events_node: Node = root.get_node_or_null("/root/Events")
	var on_sent: Callable = func(_b: Array, _f: String, _n: String, _m: Dictionary) -> void:
		sent_state["count"] = int(sent_state["count"]) + 1
	if events_node != null:
		events_node.connect(&"send_formula_to_studio", on_sent)

	formula_edit.text = ""
	formula_edit.text_changed.emit("")
	formula_edit.text_submitted.emit("")
	check_fn.call(
		send_btn.disabled and int(sent_state["count"]) == 0,
		"ProppPalettePanel blocks FormulaEdit Enter when formula is empty"
	)

	formula_edit.text = "INVALID_TOKEN_XYZ"
	formula_edit.text_changed.emit("INVALID_TOKEN_XYZ")
	formula_edit.text_submitted.emit("INVALID_TOKEN_XYZ")
	check_fn.call(
		send_btn.disabled and int(sent_state["count"]) == 0,
		"ProppPalettePanel blocks FormulaEdit Enter when SendToStudioBtn is disabled"
	)

	formula_edit.text = "A B C ↑"
	formula_edit.text_changed.emit("A B C ↑")
	formula_edit.text_submitted.emit("A B C ↑")
	check_fn.call(
		not send_btn.disabled and int(sent_state["count"]) == 1,
		"ProppPalettePanel sends valid Propp formula on Enter"
	)

	if events_node != null and events_node.is_connected(&"send_formula_to_studio", on_sent):
		events_node.disconnect(&"send_formula_to_studio", on_sent)

	root.remove_child(tab)
	tab.free()


## Verifies SessionNameEdit Enter submission and blank-name guard in BeatStudioTab.
static func _test_beat_studio_session_form(root: Node, check_fn: Callable) -> void:
	var res: Resource = ResourceLoader.load("res://scenes/tabs/beat_studio_tab.tscn")
	if not (res is PackedScene):
		check_fn.call(false, "BeatStudioTab scene loads for form submit checks")
		return
	var tab: Node = (res as PackedScene).instantiate()
	root.add_child(tab)

	var sess_edit: LineEdit = tab.get(&"_session_name_edit") as LineEdit
	var status_lbl: Label = tab.get(&"_status_label") as Label
	check_fn.call(
		sess_edit != null and not sess_edit.text_submitted.get_connections().is_empty(),
		"BeatStudioTab wires text_submitted on SessionNameEdit"
	)

	sess_edit.text = "   "
	sess_edit.text_submitted.emit("   ")
	check_fn.call(
		sess_edit.text == "   ",
		"BeatStudioTab blocks blank SessionNameEdit Enter without generating timestamped name"
	)

	var temp_name: String = "__smoke_form_submit_session"
	sess_edit.text = temp_name
	sess_edit.text_submitted.emit(temp_name)
	var saved_path: String = status_lbl.text if status_lbl != null else ""
	check_fn.call(
		saved_path.ends_with("%s.json" % temp_name) and FileAccess.file_exists(saved_path),
		"BeatStudioTab saves named session on Enter"
	)
	if not saved_path.is_empty() and FileAccess.file_exists(saved_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(saved_path))

	root.remove_child(tab)
	tab.free()
