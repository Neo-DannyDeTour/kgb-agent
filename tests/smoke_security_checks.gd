## Wave 1A security verification helpers preloaded from `tests/smoke_v2_checks.gd`.
extends RefCounted


## Verifies bare video filename validation and VideoClipPlayer traversal guards.
static func test_video_filename_validation(data_store: Node, check_fn: Callable) -> void:
	var invalid_names: Array[String] = [
		"", "../settings.cfg", "sub/video.mp4", "..\\secret.txt",
		"..\\video.mp4", "../video.mp4", "C:video.mp4",
		"%2e%2e%2fvideo.mp4", "video.mp4.", ".mp4", "notes.txt"
	]
	for bad_name: String in invalid_names:
		var is_valid: bool = bool(data_store.call(&"is_valid_video_filename", bad_name))
		var sanitized: String = str(data_store.call(&"sanitize_video_filename", bad_name))
		check_fn.call(
			not is_valid and sanitized.is_empty(),
			"Invalid video filename rejected: '%s'" % bad_name
		)
	var valid_names: Array[String] = [
		"hl2_ep1_full.mp4", "black_mesa_full.mp4", "clip.WEBM", "clip.ogv", "clip.mkv"
	]
	for good_name: String in valid_names:
		var is_valid: bool = bool(data_store.call(&"is_valid_video_filename", good_name))
		var sanitized: String = str(data_store.call(&"sanitize_video_filename", good_name))
		check_fn.call(
			is_valid and sanitized == good_name,
			"Valid bare video filename accepted: '%s'" % good_name
		)
	var vcp_res: Resource = ResourceLoader.load("res://scripts/ui/video_clip_player.gd")
	var vcp: Node = (vcp_res as GDScript).new() if vcp_res is GDScript else null
	check_fn.call(vcp != null, "VideoClipPlayer script instantiates for path checks")
	if vcp == null:
		return
	check_fn.call(
		str(vcp.call(&"_resolve_media_path", "user://videos/../settings.cfg")).is_empty(),
		"VideoClipPlayer._resolve_media_path blocks user:// '..' traversal"
	)
	check_fn.call(
		str(vcp.call(&"_resolve_media_path", "user://videos/..\\settings.cfg")).is_empty(),
		"VideoClipPlayer._resolve_media_path blocks user:// backslash traversal"
	)
	check_fn.call(
		str(vcp.call(&"_resolve_media_path", "res://data/../project.godot")).is_empty(),
		"VideoClipPlayer._resolve_media_path blocks res:// '..' traversal"
	)
	var ok_resolved: String = str(
		vcp.call(&"_resolve_media_path", "user://videos/hl2_ep1_full.mp4")
	)
	check_fn.call(
		ok_resolved.ends_with("videos/hl2_ep1_full.mp4"),
		"VideoClipPlayer._resolve_media_path resolves valid user://videos/ path"
	)
	vcp.free()


## Verifies OpenAIClient._parse_base_url HTTPS/loopback rules and disabled HTTP redirects.
static func test_openai_url_and_redirects(ai_backend: Node, check_fn: Callable) -> void:
	var openai_var: Variant = ai_backend.get(&"openai")
	var openai_node: Node = openai_var if openai_var is Node else null
	check_fn.call(openai_node != null, "AIBackend.openai node present")
	if openai_node == null:
		return

	var https_v: Variant = openai_node.call(&"_parse_base_url", "https://example.invalid/v1")
	var https_d: Dictionary = https_v if https_v is Dictionary else {}
	check_fn.call(
		bool(https_d.get("use_tls", false))
		and str(https_d.get("host", "")) == "example.invalid"
		and int(https_d.get("port", 0)) == 443
		and str(https_d.get("base_path", "")) == "/v1"
		and str(https_d.get("normalized_url", "")) == "https://example.invalid/v1",
		"_parse_base_url accepts https://example.invalid/v1"
	)

	var lh_v: Variant = openai_node.call(&"_parse_base_url", "http://localhost:1234/v1")
	var lh_d: Dictionary = lh_v if lh_v is Dictionary else {}
	check_fn.call(
		not bool(lh_d.get("use_tls", true))
		and str(lh_d.get("host", "")) == "localhost"
		and int(lh_d.get("port", 0)) == 1234
		and str(lh_d.get("base_path", "")) == "/v1",
		"_parse_base_url accepts http://localhost:1234/v1"
	)

	var v4_v: Variant = openai_node.call(&"_parse_base_url", "http://127.0.0.1:8000/v1")
	var v4_d: Dictionary = v4_v if v4_v is Dictionary else {}
	check_fn.call(
		not bool(v4_d.get("use_tls", true))
		and str(v4_d.get("host", "")) == "127.0.0.1"
		and int(v4_d.get("port", 0)) == 8000
		and str(v4_d.get("base_path", "")) == "/v1",
		"_parse_base_url accepts http://127.0.0.1:8000/v1"
	)

	var v6_v: Variant = openai_node.call(&"_parse_base_url", "http://[::1]:8080/v1")
	var v6_d: Dictionary = v6_v if v6_v is Dictionary else {}
	check_fn.call(
		not bool(v6_d.get("use_tls", true))
		and str(v6_d.get("host", "")) == "::1"
		and int(v6_d.get("port", 0)) == 8080
		and str(v6_d.get("base_path", "")) == "/v1"
		and str(v6_d.get("normalized_url", "")) == "http://[::1]:8080/v1",
		"_parse_base_url accepts http://[::1]:8080/v1"
	)

	var v6_def_v: Variant = openai_node.call(&"_parse_base_url", "http://[::1]/v1")
	var v6_def_d: Dictionary = v6_def_v if v6_def_v is Dictionary else {}
	check_fn.call(
		not bool(v6_def_d.get("use_tls", true))
		and str(v6_def_d.get("host", "")) == "::1"
		and int(v6_def_d.get("port", 0)) == 80
		and str(v6_def_d.get("normalized_url", "")) == "http://[::1]/v1",
		"_parse_base_url accepts http://[::1]/v1"
	)

	var bad_http_v: Variant = openai_node.call(&"_parse_base_url", "http://example.invalid/v1")
	var bad_http_d: Dictionary = bad_http_v if bad_http_v is Dictionary else {}
	check_fn.call(
		str(bad_http_d.get("host", "")).is_empty()
		and not str(bad_http_d.get("error", "")).is_empty(),
		"_parse_base_url rejects remote http://example.invalid/v1"
	)

	var bad_ftp_v: Variant = openai_node.call(&"_parse_base_url", "ftp://example.invalid/v1")
	var bad_ftp_d: Dictionary = bad_ftp_v if bad_ftp_v is Dictionary else {}
	check_fn.call(
		str(bad_ftp_d.get("host", "")).is_empty()
		and not str(bad_ftp_d.get("error", "")).is_empty(),
		"_parse_base_url rejects unsupported ftp://example.invalid/v1"
	)

	var bare_v: Variant = openai_node.call(&"_parse_base_url", "example.invalid/v1")
	var bare_d: Dictionary = bare_v if bare_v is Dictionary else {}
	check_fn.call(
		str(bare_d.get("host", "")).is_empty()
		and not str(bare_d.get("error", "")).is_empty(),
		"_parse_base_url rejects schemeless example.invalid/v1"
	)

	var oai_http: HTTPRequest = openai_node.get(&"_test_http") as HTTPRequest
	var oai_models_http: HTTPRequest = openai_node.get(&"_models_http") as HTTPRequest
	check_fn.call(
		oai_http != null and oai_http.max_redirects == 0
		and oai_models_http != null and oai_models_http.max_redirects == 0,
		"OpenAIClient HTTPRequest nodes have max_redirects == 0"
	)

	var ollama_node: Node = ai_backend.get(&"ollama") as Node
	var oll_tags: HTTPRequest = (
		ollama_node.get(&"_tags_http") as HTTPRequest if ollama_node != null else null
	)
	var oll_preload: HTTPRequest = (
		ollama_node.get(&"_preload_http") as HTTPRequest if ollama_node != null else null
	)
	var oll_evict: HTTPRequest = (
		ollama_node.get(&"_evict_http") as HTTPRequest if ollama_node != null else null
	)
	check_fn.call(
		oll_tags != null and oll_tags.max_redirects == 0
		and oll_preload != null and oll_preload.max_redirects == 0
		and oll_evict != null and oll_evict.max_redirects == 0,
		"OllamaClient HTTPRequest nodes all have max_redirects == 0"
	)
	if ollama_node != null:
		var oll_res: Resource = ResourceLoader.load("res://scripts/ai/ollama_client.gd")
		var oll_gd: GDScript = oll_res as GDScript
		var oll_bad_v: Variant = (
			oll_gd.call(&"parse_endpoint_url", "http://192.168.1.50:11434")
			if oll_gd != null else {}
		)
		var oll_bad: Dictionary = oll_bad_v if oll_bad_v is Dictionary else {}
		check_fn.call(
			not bool(oll_bad.get("valid", true))
			and not str(oll_bad.get("error", "")).is_empty(),
			"OllamaClient.parse_endpoint_url rejects non-loopback plain http://"
		)
		var oll_tls_v: Variant = (
			oll_gd.call(&"parse_endpoint_url", "https://ollama.example.invalid/proxy")
			if oll_gd != null else {}
		)
		var oll_tls: Dictionary = oll_tls_v if oll_tls_v is Dictionary else {}
		check_fn.call(
			bool(oll_tls.get("valid", false))
			and bool(oll_tls.get("use_tls", false))
			and not bool(oll_tls.get("is_loopback", true))
			and str(oll_tls.get("base_path", "")) == "/proxy",
			"OllamaClient.parse_endpoint_url accepts remote https:// with base_path"
		)
		var oai_res: Resource = ResourceLoader.load("res://scripts/ai/openai_client.gd")
		var oai_gd: GDScript = oai_res as GDScript
		check_fn.call(
			oai_gd != null
			and not bool(oai_gd.call(&"is_loopback_host", "0.0.0.0"))
			and not bool(oai_gd.call(&"is_loopback_host", "::")),
			"OpenAIClient.is_loopback_host keeps wildcard bind hosts rejected for remote HTTP"
		)

	var claude_node: Node = ai_backend.get(&"claude") as Node
	var claude_http: HTTPRequest = (
		claude_node.get(&"_test_http") as HTTPRequest if claude_node != null else null
	)
	check_fn.call(
		claude_http != null and claude_http.max_redirects == 0,
		"ClaudeClient._test_http.max_redirects == 0"
	)

	var gemini_node: Node = ai_backend.get(&"gemini") as Node
	var gem_fb: HTTPRequest = (
		gemini_node.get(&"_fallback_http") as HTTPRequest if gemini_node != null else null
	)
	var gem_test: HTTPRequest = (
		gemini_node.get(&"_test_http") as HTTPRequest if gemini_node != null else null
	)
	var gem_models: HTTPRequest = (
		gemini_node.get(&"_models_http") as HTTPRequest if gemini_node != null else null
	)
	check_fn.call(
		gem_fb != null and gem_fb.max_redirects == 0
		and gem_test != null and gem_test.max_redirects == 0
		and gem_models != null and gem_models.max_redirects == 0,
		"GeminiClient HTTPRequest nodes all have max_redirects == 0"
	)


## Verifies DataStore filename sanitization and directory containment against traversal inputs.
static func run_datastore_sanitization_checks(
	data_store: Node,
	check_fn: Callable,
	remove_fn: Callable
) -> void:
	var md_dir: String = str(data_store.get(&"md_export_dir")).strip_edges()
	var res_dir: String = ProjectSettings.globalize_path(md_dir).simplify_path().trim_suffix("/")
	var probe_abs: String = "/tmp/probe.txt"
	var probe_existed: bool = FileAccess.file_exists(probe_abs)
	var p1: String = str(data_store.call(&"export_text_file", probe_abs, "fountain", "test"))
	var g1: String = ProjectSettings.globalize_path(p1).simplify_path()
	check_fn.call(
		not p1.is_empty() and g1.get_base_dir().trim_suffix("/") == res_dir
		and p1.ends_with(".fountain") and FileAccess.file_exists(p1)
		and (probe_existed or not FileAccess.file_exists(probe_abs)),
		"export_text_file confines leading '/' input inside md_export_dir with .fountain"
	)
	remove_fn.call(p1)

	var cfg_before: String = FileAccess.get_file_as_string("user://settings.cfg")
	var p2: String = str(data_store.call(&"export_text_file", "user://settings.cfg", "md", "test"))
	var g2: String = ProjectSettings.globalize_path(p2).simplify_path()
	var cfg_after: String = FileAccess.get_file_as_string("user://settings.cfg")
	check_fn.call(
		not p2.is_empty() and g2.get_base_dir().trim_suffix("/") == res_dir
		and p2.ends_with(".md") and FileAccess.file_exists(p2) and cfg_before == cfg_after,
		"export_text_file confines 'user://' input inside md_export_dir without touching settings"
	)
	remove_fn.call(p2)

	var probe_md: String = "/tmp/probe"
	var probe_md_existed: bool = FileAccess.file_exists(probe_md)
	var p3: String = str(data_store.call(&"export_markdown", probe_md, "test"))
	var g3: String = ProjectSettings.globalize_path(p3).simplify_path()
	check_fn.call(
		not p3.is_empty() and g3.get_base_dir().trim_suffix("/") == res_dir
		and p3.ends_with(".md") and FileAccess.file_exists(p3)
		and (probe_md_existed or not FileAccess.file_exists(probe_md)),
		"export_markdown confines leading '/' input inside md_export_dir with .md"
	)
	remove_fn.call(p3)

	var p4: String = str(data_store.call(&"export_text_file", "../../outside", "md", "test"))
	var g4: String = ProjectSettings.globalize_path(p4).simplify_path()
	check_fn.call(
		not p4.is_empty() and g4.get_base_dir().trim_suffix("/") == res_dir
		and not g4.get_file().contains("..") and FileAccess.file_exists(p4),
		"export_text_file neutralizes '..' traversal inside md_export_dir"
	)
	remove_fn.call(p4)

	for dot_name: String in [".", "..", ".\n."]:
		var pd: String = str(data_store.call(&"export_markdown", dot_name, "dot_test"))
		var gd: String = ProjectSettings.globalize_path(pd).simplify_path()
		check_fn.call(
			not pd.is_empty() and gd.get_base_dir().trim_suffix("/") == res_dir
			and gd.get_file().begins_with("export_") and pd.ends_with(".md")
			and FileAccess.file_exists(pd),
			"export_markdown replaces dot-only/control stem with safe export_*.md"
		)
		remove_fn.call(pd)

	var ploc: String = str(data_store.call(&"export_markdown", "Проект 1\t\nТест", "loc_test"))
	var gloc: String = ProjectSettings.globalize_path(ploc).simplify_path()
	check_fn.call(
		not ploc.is_empty() and gloc.get_base_dir().trim_suffix("/") == res_dir
		and gloc.get_file() == "Проект 1Тест.md" and FileAccess.file_exists(ploc),
		"export_markdown preserves spaces and non-ASCII while stripping control chars"
	)
	remove_fn.call(ploc)

	var leak_user: String = "user://exports/__smoke_leak_probe.json"
	var leak_abs: String = ProjectSettings.globalize_path(leak_user)
	var lf: FileAccess = FileAccess.open(leak_user, FileAccess.WRITE)
	if lf != null:
		lf.store_string("{\"title\":\"leaked\",\"context\":\"leaked\"}")
		lf.close()
	for bad_id: String in [
		"/etc/passwd", "user://settings.cfg", "../settings", ".", "..", leak_user, leak_abs
	]:
		var lp_var: Variant = data_store.call(&"load_project", bad_id)
		var lp: Dictionary = lp_var if lp_var is Dictionary else {}
		check_fn.call(lp.is_empty(), "load_project rejects traversal/dot-only id: %s" % bad_id)
		var ls_var: Variant = data_store.call(&"load_session", bad_id)
		var ls: Dictionary = ls_var if ls_var is Dictionary else {}
		check_fn.call(ls.is_empty(), "load_session rejects traversal/dot-only name: %s" % bad_id)
	remove_fn.call(leak_user)
