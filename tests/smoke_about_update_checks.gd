extends RefCounted
## Smoke checks for AboutDialog, UpdateChecker, and opt-in update settings.

const AboutDialogCls = preload("res://scripts/ui/about_dialog.gd")
const UpdateCheckerCls = preload("res://scripts/data/update_checker.gd")
const SafeLauncherCls = preload("res://scripts/data/safe_launcher.gd")


## Verifies runtime version, UpdateChecker semver/payload logic, and AboutDialog EN/RU UI.
static func test_about_and_updates(root: Node, data_store: Node, check_fn: Callable) -> void:
	var app_ver: String = UpdateCheckerCls.get_current_version()
	check_fn.call(
		not app_ver.is_empty() and app_ver != "0.0.0",
		"project.godot defines application/config/version ('%s')" % app_ver
	)

	check_fn.call(
		UpdateCheckerCls.compare_semver("1.2.0", "1.10.0") == -1,
		"UpdateChecker.compare_semver compares numeric minor versions (1.2.0 < 1.10.0)"
	)
	check_fn.call(
		UpdateCheckerCls.compare_semver("v1.2.0", "1.2.0") == 0,
		"UpdateChecker.compare_semver handles leading 'v' prefix"
	)
	check_fn.call(
		UpdateCheckerCls.compare_semver("2.0.0", "1.9.9") == 1,
		"UpdateChecker.compare_semver recognizes newer local build"
	)
	check_fn.call(
		not UpdateCheckerCls.is_stable_release("v1.3.0-rc.1", false, false)
		and not UpdateCheckerCls.is_stable_release("v1.3.0", true, false)
		and not UpdateCheckerCls.is_stable_release("v1.3.0", false, true)
		and UpdateCheckerCls.is_stable_release("v1.3.0", false, false),
		"UpdateChecker.is_stable_release filters prereleases and drafts"
	)

	var avail: Dictionary = UpdateCheckerCls.evaluate_release_payload(
		"1.2.0",
		{
			"tag_name": "v1.3.0",
			"draft": false,
			"prerelease": false,
			"html_url": "https://github.com/Neo-DannyDeTour/kgb-agent/releases/tag/v1.3.0"
		},
		false
	)
	check_fn.call(
		str(avail.get("state", "")) == "update_available"
		and str(avail.get("latest_version", "")) == "1.3.0",
		"UpdateChecker.evaluate_release_payload detects newer stable release"
	)

	check_fn.call(
		UpdateCheckerCls.evaluate_http_error(HTTPRequest.RESULT_TIMEOUT, 0) == "timeout"
		and UpdateCheckerCls.evaluate_http_error(HTTPRequest.RESULT_SUCCESS, 403) == "rate_limited"
		and UpdateCheckerCls.evaluate_http_error(HTTPRequest.RESULT_SUCCESS, 429) == "rate_limited",
		"UpdateChecker.evaluate_http_error maps timeouts and HTTP 403/429 rate limits"
	)

	check_fn.call(
		bool(data_store.get(&"auto_check_updates")),
		"DataStore.auto_check_updates defaults to true (startup update banner)"
	)

	var docs_url: String = AboutDialogCls.DOCS_URL
	var community_url: String = AboutDialogCls.DISCUSSIONS_URL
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

	var bug_url: String = AboutDialogCls.build_bug_report_url("1.2.0", "Linux")
	check_fn.call(
		SafeLauncherCls.is_valid_web_url(bug_url) and bug_url.contains("version=v1.2.0"),
		"AboutDialog.build_bug_report_url produces valid pre-filled HTTPS URL"
	)

	var diag: String = AboutDialogCls.build_diagnostics_text("1.2.0", "Linux", "Godot 4.8.0-stable")
	check_fn.call(
		diag.contains("v1.2.0") and diag.contains("Linux") and diag.contains("Godot 4.8.0-stable"),
		"AboutDialog.build_diagnostics_text includes version, OS, and engine"
	)

	var dlg: AcceptDialog = AboutDialogCls.new()
	root.add_child(dlg)
	dlg.call(&"refresh_content")
	check_fn.call(
		not dlg.title.is_empty() and dlg.title != "about_dialog_title",
		"AboutDialog instantiates with localized title"
	)
	root.remove_child(dlg)
	dlg.free()
