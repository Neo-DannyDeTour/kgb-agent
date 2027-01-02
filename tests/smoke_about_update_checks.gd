extends RefCounted
## Smoke checks for AboutDialog, UpdateChecker, and opt-in update settings.

const SafeLauncherCls = preload("res://scripts/data/safe_launcher.gd")
const FocusLifecycleCls = preload("res://scripts/ui/focus_lifecycle.gd")
const UIFeedbackCls = preload("res://scripts/ui/ui_feedback.gd")


## Verifies runtime version, UpdateChecker semver/payload logic, and AboutDialog EN/RU UI.
static func test_about_and_updates(root: Node, data_store: Node, check_fn: Callable) -> void:
	var about_cls: GDScript = ResourceLoader.load("res://scripts/ui/about_dialog.gd") as GDScript
	var updater_cls: GDScript = (
		ResourceLoader.load("res://scripts/data/update_checker.gd") as GDScript
	)
	var app_ver: String = str(updater_cls.call(&"get_current_version"))
	check_fn.call(
		not app_ver.is_empty() and app_ver != "0.0.0",
		"project.godot defines application/config/version ('%s')" % app_ver
	)

	check_fn.call(
		int(updater_cls.call(&"compare_semver", "1.2.0", "1.10.0")) == -1,
		"UpdateChecker.compare_semver compares numeric minor versions (1.2.0 < 1.10.0)"
	)
	check_fn.call(
		int(updater_cls.call(&"compare_semver", "v1.2.0", "1.2.0")) == 0,
		"UpdateChecker.compare_semver handles leading 'v' prefix"
	)
	check_fn.call(
		int(updater_cls.call(&"compare_semver", "2.0.0", "1.9.9")) == 1,
		"UpdateChecker.compare_semver recognizes newer local build"
	)
	check_fn.call(
		not bool(updater_cls.call(&"is_stable_release", "v1.3.0-rc.1", false, false))
		and not bool(updater_cls.call(&"is_stable_release", "v1.3.0", true, false))
		and not bool(updater_cls.call(&"is_stable_release", "v1.3.0", false, true))
		and bool(updater_cls.call(&"is_stable_release", "v1.3.0", false, false)),
		"UpdateChecker.is_stable_release filters prereleases and drafts"
	)

	var dl_base: String = "https://github.com/Neo-DannyDeTour/kgb-agent/releases/download/v1.3.0/"
	var full_payload: Dictionary = {
		"tag_name": "v1.3.0",
		"draft": false,
		"prerelease": false,
		"html_url": "https://github.com/Neo-DannyDeTour/kgb-agent/releases/tag/v1.3.0",
		"assets": [
			{
				"name": "KGB_Agent-v1.3.0-linux-x86_64.zip",
				"browser_download_url": dl_base + "KGB_Agent-v1.3.0-linux-x86_64.zip",
				"size": 70000000
			},
			{
				"name": "KGB_Agent-v1.3.0-windows-x86_64.zip",
				"browser_download_url": dl_base + "KGB_Agent-v1.3.0-windows-x86_64.zip",
				"size": 72000000
			},
			{
				"name": "KGB_Agent-v1.3.0-macos-universal.zip",
				"browser_download_url": dl_base + "KGB_Agent-v1.3.0-macos-universal.zip",
				"size": 75000000
			},
			{
				"name": "SHA256SUMS.txt",
				"browser_download_url": dl_base + "SHA256SUMS.txt",
				"size": 256
			}
		]
	}
	var all_platforms_ok: bool = true
	for target_os: String in ["Linux", "Windows", "macOS"]:
		var avail_var: Variant = updater_cls.call(
			&"evaluate_release_payload", "1.2.0", full_payload, false, target_os
		)
		var avail: Dictionary = avail_var if avail_var is Dictionary else {}
		if (
			str(avail.get("state", "")) != "update_available"
			or str(avail.get("latest_version", "")) != "1.3.0"
			or str(avail.get("asset_name", "")).is_empty()
		):
			all_platforms_ok = false
	check_fn.call(
		all_platforms_ok,
		"UpdateChecker.evaluate_release_payload returns update_available for full payloads"
	)

	var linux_only_payload: Dictionary = {
		"tag_name": "v1.3.0",
		"draft": false,
		"prerelease": false,
		"html_url": "https://github.com/Neo-DannyDeTour/kgb-agent/releases/tag/v1.3.0",
		"assets": [
			{
				"name": "KGB_Agent-v1.3.0-linux-x86_64.zip",
				"browser_download_url": dl_base + "KGB_Agent-v1.3.0-linux-x86_64.zip",
				"size": 70000000
			},
			{
				"name": "SHA256SUMS.txt",
				"browser_download_url": dl_base + "SHA256SUMS.txt",
				"size": 100
			}
		]
	}
	var lin_res_var: Variant = updater_cls.call(
		&"evaluate_release_payload", "1.2.0", linux_only_payload, false, "Linux"
	)
	var win_res_var: Variant = updater_cls.call(
		&"evaluate_release_payload", "1.2.0", linux_only_payload, false, "Windows"
	)
	var mac_res_var: Variant = updater_cls.call(
		&"evaluate_release_payload", "1.2.0", linux_only_payload, false, "macOS"
	)
	var lin_res: Dictionary = lin_res_var if lin_res_var is Dictionary else {}
	var win_res: Dictionary = win_res_var if win_res_var is Dictionary else {}
	var mac_res: Dictionary = mac_res_var if mac_res_var is Dictionary else {}
	check_fn.call(
		str(lin_res.get("state", "")) == "update_available"
		and str(win_res.get("state", "")) == "platform_unavailable"
		and str(mac_res.get("state", "")) == "platform_unavailable",
		"evaluate_release_payload returns platform_unavailable on Win/macOS for Linux-only"
	)

	var no_assets_payload: Dictionary = {
		"tag_name": "v1.3.0",
		"draft": false,
		"prerelease": false,
		"html_url": "https://github.com/Neo-DannyDeTour/kgb-agent/releases/tag/v1.3.0"
	}
	var no_assets_ok: bool = true
	for target_os: String in ["Linux", "Windows", "macOS"]:
		var miss_var: Variant = updater_cls.call(
			&"evaluate_release_payload", "1.2.0", no_assets_payload, false, target_os
		)
		var miss: Dictionary = miss_var if miss_var is Dictionary else {}
		if str(miss.get("state", "")) != "platform_unavailable":
			no_assets_ok = false
	check_fn.call(
		no_assets_ok,
		"UpdateChecker.evaluate_release_payload returns platform_unavailable when assets array is missing"
	)

	check_fn.call(
		str(updater_cls.call(&"evaluate_http_error", HTTPRequest.RESULT_TIMEOUT, 0)) == "timeout"
		and str(updater_cls.call(&"evaluate_http_error", HTTPRequest.RESULT_SUCCESS, 403))
		== "rate_limited"
		and str(updater_cls.call(&"evaluate_http_error", HTTPRequest.RESULT_SUCCESS, 429))
		== "rate_limited",
		"UpdateChecker.evaluate_http_error maps timeouts and HTTP 403/429 rate limits"
	)

	check_fn.call(
		not bool(data_store.get(&"auto_check_updates")),
		"DataStore.auto_check_updates defaults to false (opt-in)"
	)

	var docs_url: String = str(about_cls.get(&"DOCS_URL"))
	var community_url: String = str(about_cls.get(&"DISCUSSIONS_URL"))
	check_fn.call(
		SafeLauncherCls.is_valid_web_url(docs_url)
		and docs_url.begins_with("https://github.com/Neo-DannyDeTour/kgb-agent")
		and not docs_url.contains("neo-dannydetour.github.io")
		and not docs_url.contains("/discussions"),
		"AboutDialog.DOCS_URL targets live GitHub repository docs"
	)
	check_fn.call(
		SafeLauncherCls.is_valid_web_url(community_url)
		and community_url == "https://github.com/Neo-DannyDeTour/kgb-agent/issues"
		and not community_url.contains("neo-dannydetour.github.io")
		and not community_url.contains("/discussions"),
		"AboutDialog.DISCUSSIONS_URL targets live GitHub Issues page"
	)

	var bug_url: String = str(about_cls.call(&"build_bug_report_url", "1.2.0", "Linux"))
	check_fn.call(
		SafeLauncherCls.is_valid_web_url(bug_url) and bug_url.contains("version=v1.2.0"),
		"AboutDialog.build_bug_report_url produces valid pre-filled HTTPS URL"
	)

	var diag: String = str(
		about_cls.call(&"build_diagnostics_text", "1.2.0", "Linux", "Godot 4.8.0-stable")
	)
	check_fn.call(
		diag.contains("v1.2.0") and diag.contains("Linux") and diag.contains("Godot 4.8.0-stable"),
		"AboutDialog.build_diagnostics_text includes version, OS, and engine"
	)

	var dlg: AcceptDialog = about_cls.new() as AcceptDialog
	root.add_child(dlg)
	dlg.call(&"refresh_content")
	check_fn.call(
		not dlg.title.is_empty() and dlg.title != "about_dialog_title",
		"AboutDialog instantiates with localized title"
	)
	_test_about_layout_and_locales(dlg, data_store, check_fn)
	root.remove_child(dlg)
	dlg.free()

	_test_about_and_banner_in_main(root, check_fn)


static func _deref_meta_control(node: Node, meta_key: StringName) -> Control:
	if node == null or not node.has_meta(meta_key):
		return null
	var ref_var: Variant = node.get_meta(meta_key, null)
	if ref_var is WeakRef:
		var obj_var: Variant = (ref_var as WeakRef).get_ref()
		if obj_var is Control and is_instance_valid(obj_var):
			return obj_var as Control
	return null


static func _test_about_layout_and_locales(
	dlg: AcceptDialog,
	data_store: Node,
	check_fn: Callable
) -> void:
	var priv_lbl: Label = dlg.get(&"_privacy_note_lbl") as Label
	var diag_lbl: Label = dlg.get(&"_diag_feedback_lbl") as Label
	var auto_chk: CheckBox = dlg.get(&"_auto_check_box") as CheckBox
	var chk_btn: Button = dlg.get(&"_check_updates_btn") as Button
	var rel_btn: Button = dlg.get(&"_open_release_btn") as Button
	var btn_parent: Node = chk_btn.get_parent() if chk_btn != null else null

	check_fn.call(
		priv_lbl != null and priv_lbl.get_theme_font_size(&"font_size") >= 12,
		"AboutDialog _privacy_note_lbl uses >= 12px font size"
	)
	check_fn.call(
		diag_lbl != null
		and diag_lbl.autowrap_mode == TextServer.AUTOWRAP_WORD_SMART
		and auto_chk != null
		and auto_chk.autowrap_mode == TextServer.AUTOWRAP_WORD_SMART,
		"AboutDialog enables AUTOWRAP_WORD_SMART on _diag_feedback_lbl and _auto_check_box"
	)
	check_fn.call(
		btn_parent is HFlowContainer
		and rel_btn != null
		and rel_btn.get_parent() == btn_parent,
		"AboutDialog updates button row uses HFlowContainer"
	)

	var orig_auto: bool = bool(data_store.get(&"auto_check_updates"))
	check_fn.call(
		auto_chk != null and not auto_chk.button_pressed,
		"AboutDialog _auto_check_box starts unchecked by default"
	)
	data_store.call(&"set_auto_check_updates", true)
	var synced_on: bool = auto_chk != null and auto_chk.button_pressed
	data_store.call(&"set_auto_check_updates", orig_auto)
	var synced_restored: bool = auto_chk != null and auto_chk.button_pressed == orig_auto
	check_fn.call(
		synced_on and synced_restored,
		"DataStore.set_auto_check_updates(true) syncs AboutDialog _auto_check_box"
	)

	var orig_lang: String = str(data_store.get(&"language"))
	var locales_ok: bool = true
	var pending_ok: bool = true
	var status_lbl: Label = dlg.get(&"_update_status_lbl") as Label
	var install_btn: Button = dlg.get(&"_install_update_btn") as Button
	var pending_status: Dictionary = {
		"state": "platform_unavailable",
		"current_version": "1.2.0",
		"latest_version": "1.3.0",
		"os_name": "Windows",
		"release_url": "https://github.com/Neo-DannyDeTour/kgb-agent/releases/tag/v1.3.0",
		"silent": false
	}
	for lang: String in ["en", "ru"]:
		data_store.set(&"language", lang)
		dlg.call(&"refresh_content")
		if priv_lbl.text.is_empty() or auto_chk.text.is_empty() or chk_btn.text.is_empty():
			locales_ok = false
		dlg.call(&"apply_update_status", pending_status)
		if (
			status_lbl == null
			or status_lbl.text.is_empty()
			or status_lbl.text == "update_status_platform_unavailable_fmt"
			or not status_lbl.text.contains("1.3.0")
			or not status_lbl.text.contains("Windows")
			or rel_btn.visible
			or (install_btn != null and install_btn.visible)
		):
			pending_ok = false
	data_store.set(&"language", orig_lang)
	dlg.call(&"refresh_content")
	check_fn.call(locales_ok, "AboutDialog refreshes EN and RU strings cleanly")
	check_fn.call(
		pending_ok,
		"AboutDialog renders EN/RU pending-build notice and hides release button on platform_unavailable"
	)


static func _test_about_and_banner_in_main(root: Node, check_fn: Callable) -> void:
	var main_res: Resource = ResourceLoader.load("res://scenes/main.tscn")
	if not (main_res is PackedScene):
		check_fn.call(false, "main.tscn failed to load for AboutDialog/UpdateBanner check")
		return
	var main_inst: Control = (main_res as PackedScene).instantiate() as Control
	root.add_child(main_inst)
	var vp: Viewport = main_inst.get_viewport()
	var about_btn: Button = main_inst.get(&"_about_btn") as Button
	var about_dlg: AcceptDialog = main_inst.get(&"_about_dialog") as AcceptDialog
	var banner_lbl: Label = main_inst.get(&"_update_banner_label") as Label
	var updater: Node = main_inst.get(&"_update_checker") as Node
	var last_res_var: Variant = updater.call(&"get_last_result") if updater != null else {}
	var last_res: Dictionary = last_res_var if last_res_var is Dictionary else {}
	check_fn.call(
		updater != null and not bool(updater.call(&"is_checking")) and last_res.is_empty(),
		"MainController skips startup update check when auto_check_updates is false"
	)

	check_fn.call(
		banner_lbl != null
		and (
			banner_lbl.autowrap_mode == TextServer.AUTOWRAP_WORD_SMART
			or banner_lbl.text_overrun_behavior != TextServer.OVERRUN_NO_TRIMMING
		),
		"UpdateBannerLabel enables word wrapping or safe eliding for long localized text"
	)

	about_btn.grab_focus()
	main_inst.call(&"_open_about_dialog")
	var trig_1: Control = _deref_meta_control(about_dlg, FocusLifecycleCls.META_MODAL_TRIGGER)
	var fb_1: Control = _deref_meta_control(about_dlg, FocusLifecycleCls.META_MODAL_FALLBACK)
	var orig_sz: Variant = about_dlg.get_meta(UIFeedbackCls.META_ORIG_POPUP_SIZE, Vector2i.ZERO)
	FocusLifecycleCls._focus_modal_initial(
		weakref(about_dlg), weakref(about_dlg.get_ok_button())
	)
	check_fn.call(
		about_dlg.visible
		and bool(about_dlg.get_meta(FocusLifecycleCls.META_MODAL_WIRED, false))
		and bool(about_dlg.get_meta(FocusLifecycleCls.META_MODAL_ACTIVE, false))
		and trig_1 == about_btn
		and fb_1 == about_btn
		and orig_sz == Vector2i(600, 560)
		and about_dlg.gui_get_focus_owner() == about_dlg.get_ok_button(),
		"AboutDialog opens from AboutBtn via FocusLifecycle with OK focused and 600x560 metadata"
	)
	about_dlg.confirmed.emit()
	about_dlg.hide()
	FocusLifecycleCls._restore_modal_focus_deferred(weakref(trig_1), weakref(fb_1), weakref(vp))
	check_fn.call(
		not bool(about_dlg.get_meta(FocusLifecycleCls.META_MODAL_ACTIVE, false))
		and vp.gui_get_focus_owner() == about_btn,
		"Closing AboutDialog restores keyboard focus to AboutBtn"
	)

	main_inst.call(&"select_tab", 9)
	var about_help_btn: Button = main_inst.find_child("AboutHelpBtn", true, false) as Button
	if about_help_btn != null:
		about_help_btn.grab_focus()
		main_inst.call(&"_open_about_dialog")
		var trig_2: Control = _deref_meta_control(about_dlg, FocusLifecycleCls.META_MODAL_TRIGGER)
		var fb_2: Control = _deref_meta_control(about_dlg, FocusLifecycleCls.META_MODAL_FALLBACK)
		about_dlg.canceled.emit()
		about_dlg.hide()
		FocusLifecycleCls._restore_modal_focus_deferred(weakref(trig_2), weakref(fb_2), weakref(vp))
		check_fn.call(
			trig_2 == about_help_btn
			and fb_2 == about_btn
			and vp.gui_get_focus_owner() == about_help_btn,
			"Opening and closing AboutDialog from AboutHelpBtn restores focus to AboutHelpBtn"
		)
	else:
		check_fn.call(false, "AboutHelpBtn not found in Settings tab")

	var cur_owner: Control = vp.gui_get_focus_owner()
	if cur_owner != null:
		cur_owner.release_focus()
	main_inst.call(&"_open_about_dialog")
	var fb_3: Control = _deref_meta_control(about_dlg, FocusLifecycleCls.META_MODAL_FALLBACK)
	about_dlg.canceled.emit()
	about_dlg.hide()
	FocusLifecycleCls._restore_modal_focus_deferred(null, weakref(fb_3), weakref(vp))
	check_fn.call(
		vp.gui_get_focus_owner() == about_btn,
		"Closing AboutDialog with no trigger falls back to AboutBtn"
	)

	var banner_panel: Control = main_inst.get(&"_update_banner") as Control
	var partial_startup: Dictionary = {
		"state": "platform_unavailable",
		"current_version": "1.2.0",
		"latest_version": "1.3.0",
		"os_name": "Windows",
		"release_url": "https://github.com/Neo-DannyDeTour/kgb-agent/releases/tag/v1.3.0",
		"silent": true
	}
	main_inst.call(&"_on_update_check_completed", partial_startup)
	var banner_hidden_startup: bool = banner_panel != null and not banner_panel.visible
	var partial_manual: Dictionary = partial_startup.duplicate(true)
	partial_manual["silent"] = false
	main_inst.call(&"_on_update_check_completed", partial_manual)
	var banner_hidden_manual: bool = banner_panel != null and not banner_panel.visible
	check_fn.call(
		banner_hidden_startup and banner_hidden_manual,
		"UpdateBanner stays hidden on platform_unavailable for startup and manual checks"
	)

	root.remove_child(main_inst)
	main_inst.free()
