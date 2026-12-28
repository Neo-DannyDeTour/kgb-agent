## Headless unit tests for SafeLauncher URL/media validation, ProjectSchema, and RefImageCard.
extends SceneTree

## Centralized launcher helper preload.
const SafeLauncherCls = preload("res://scripts/data/safe_launcher.gd")

## Project schema normalizer preload.
const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")

## Temporary isolated directory under `user://projects_media` for media file tests.
const TEMP_MEDIA_DIR: String = "user://projects_media/__test_safe_launcher"

## Temporary file outside `user://projects_media` for directory boundary tests.
const TEMP_OUTSIDE_FILE: String = "user://__test_safe_launcher_outside.png"

## Count of passed assertions in standalone mode.
var _passes: int = 0

## Count of failed assertions in standalone mode.
var _failures: int = 0


## Runs all SafeLauncher tests in standalone headless mode and exits with status code.
func _initialize() -> void:
	run_checks(root, _check)
	print("SafeLauncher tests finished: %d passed, %d failed." % [_passes, _failures])
	quit(0 if _failures == 0 else 1)


## Executes all URL, media file, schema normalization, and RefImageCard safety assertions.
static func run_checks(root_node: Node, check_fn: Callable) -> void:
	_test_web_url_validation(check_fn)
	_test_media_file_validation(check_fn)
	_test_ref_board_normalization(check_fn)
	_test_ref_image_card_disables_open(root_node, check_fn)
	_test_ref_media_loader_validation(root_node, check_fn)


## Verifies allowed and rejected web URLs for `is_valid_web_url` and `open_web_url`.
static func _test_web_url_validation(check_fn: Callable) -> void:
	var valid_urls: Array[String] = [
		"https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=42s",
		"http://example.com",
		"HTTPS://YOUTU.BE/abc123",
		"  https://en.wikipedia.org/wiki/Half-Life_2  ",
		"http://localhost:8080/docs",
		"https://[2001:db8::1]:443/path"
	]
	for url: String in valid_urls:
		check_fn.call(
			SafeLauncherCls.is_valid_web_url(url),
			"SafeLauncher accepts valid web URL: %s" % url.strip_edges()
		)

	var invalid_urls: Array[String] = [
		"",
		"   ",
		"file:///etc/passwd",
		"file://C:/Windows/System32/cmd.exe",
		"smb://attacker/share/payload.exe",
		"ms-msdt:id PCWDiagnostic /skip force",
		"javascript:alert(1)",
		"data:text/html,<script>alert(1)</script>",
		"ftp://example.com/archive.zip",
		"/usr/bin/sh",
		"C:\\Windows\\System32\\cmd.exe",
		"https://",
		"http:///no-host",
		"http://:80/empty-host",
		"https://example.com/has space",
		"https://example.com/has\nnewline",
		"https://example.com/has\ttab",
		"https://user:pass@example.com/"
	]
	for bad_url: String in invalid_urls:
		check_fn.call(
			not SafeLauncherCls.is_valid_web_url(bad_url),
			"SafeLauncher rejects invalid web URL: %s" % bad_url.c_escape()
		)
		check_fn.call(
			not SafeLauncherCls.open_web_url(bad_url),
			"SafeLauncher.open_web_url returns false for: %s" % bad_url.c_escape()
		)


## Verifies allowlisted media files pass and executables, scripts, URIs, and traversal fail.
static func _test_media_file_validation(check_fn: Callable) -> void:
	var abs_dir: String = ProjectSettings.globalize_path(TEMP_MEDIA_DIR)
	DirAccess.make_dir_recursive_absolute(abs_dir)
	var test_files: Array[String] = [
		"shot.png", "clip.mp4", "sfx.wav", "vector.svg", "UPPER.SVG",
		"payload.sh", "payload.bat", "payload.exe", "launcher.desktop", "readme.txt"
	]
	for fname: String in test_files:
		_write_dummy_file(TEMP_MEDIA_DIR.path_join(fname))
	_write_dummy_file(TEMP_OUTSIDE_FILE)

	var png_path: String = TEMP_MEDIA_DIR.path_join("shot.png")
	var mp4_path: String = TEMP_MEDIA_DIR.path_join("clip.mp4")
	var wav_path: String = TEMP_MEDIA_DIR.path_join("sfx.wav")
	var svg_path: String = TEMP_MEDIA_DIR.path_join("vector.svg")
	var upper_svg_path: String = TEMP_MEDIA_DIR.path_join("UPPER.SVG")

	check_fn.call(
		SafeLauncherCls.is_valid_media_path(png_path, SafeLauncherCls.IMAGE_EXTS, true),
		"SafeLauncher accepts allowlisted PNG image in project media dir"
	)
	check_fn.call(
		SafeLauncherCls.is_valid_media_path(png_path, SafeLauncherCls.EXTERNAL_IMAGE_EXTS, true),
		"SafeLauncher accepts allowlisted PNG image for external launch"
	)
	check_fn.call(
		SafeLauncherCls.is_valid_media_path(svg_path, SafeLauncherCls.IMAGE_EXTS, true),
		"SafeLauncher accepts SVG image for in-app rendering"
	)
	check_fn.call(
		SafeLauncherCls.is_valid_media_path(upper_svg_path, SafeLauncherCls.IMAGE_EXTS, true),
		"SafeLauncher accepts uppercase .SVG image for in-app rendering"
	)
	check_fn.call(
		not SafeLauncherCls.is_valid_media_path(
			svg_path, SafeLauncherCls.EXTERNAL_IMAGE_EXTS, true
		),
		"SafeLauncher rejects SVG image under EXTERNAL_IMAGE_EXTS"
	)
	check_fn.call(
		not SafeLauncherCls.is_valid_media_path(
			upper_svg_path, SafeLauncherCls.EXTERNAL_IMAGE_EXTS, true
		),
		"SafeLauncher rejects uppercase .SVG image under EXTERNAL_IMAGE_EXTS"
	)
	check_fn.call(
		not SafeLauncherCls.open_media_file(svg_path, SafeLauncherCls.EXTERNAL_IMAGE_EXTS),
		"SafeLauncher.open_media_file(EXTERNAL_IMAGE_EXTS) blocks .svg"
	)
	check_fn.call(
		not SafeLauncherCls.open_media_file(svg_path, SafeLauncherCls.IMAGE_EXTS),
		"SafeLauncher.open_media_file(IMAGE_EXTS) blocks .svg defense-in-depth"
	)
	check_fn.call(
		not SafeLauncherCls.open_media_file(upper_svg_path, SafeLauncherCls.EXTERNAL_IMAGE_EXTS),
		"SafeLauncher.open_media_file(EXTERNAL_IMAGE_EXTS) blocks uppercase .SVG"
	)
	check_fn.call(
		not SafeLauncherCls.open_media_file(upper_svg_path, SafeLauncherCls.IMAGE_EXTS),
		"SafeLauncher.open_media_file(IMAGE_EXTS) blocks uppercase .SVG defense-in-depth"
	)
	check_fn.call(
		SafeLauncherCls.is_valid_media_path(mp4_path, SafeLauncherCls.VIDEO_EXTS, true),
		"SafeLauncher accepts allowlisted MP4 video in project media dir"
	)
	check_fn.call(
		SafeLauncherCls.is_valid_media_path(wav_path, SafeLauncherCls.AUDIO_EXTS, true),
		"SafeLauncher accepts allowlisted WAV audio in project media dir"
	)
	check_fn.call(
		SafeLauncherCls.is_valid_media_path("res://icon.png", SafeLauncherCls.IMAGE_EXTS, true),
		"SafeLauncher accepts bundled res://icon.png image"
	)

	var blocked_files: Array[String] = [
		TEMP_MEDIA_DIR.path_join("payload.sh"),
		TEMP_MEDIA_DIR.path_join("payload.bat"),
		TEMP_MEDIA_DIR.path_join("payload.exe"),
		TEMP_MEDIA_DIR.path_join("launcher.desktop"),
		TEMP_MEDIA_DIR.path_join("readme.txt"),
		"file:///etc/passwd.png",
		"https://example.com/shot.png",
		"smb://host/share/clip.mp4",
		"ms-msdt:payload.png",
		"javascript:alert(1).png",
		TEMP_MEDIA_DIR.path_join("../__test_safe_launcher/shot.png"),
		"user://projects_media/../../etc/passwd.png",
		TEMP_OUTSIDE_FILE,
		TEMP_MEDIA_DIR.path_join("does_not_exist.png"),
		""
	]
	for bad_path: String in blocked_files:
		check_fn.call(
			not SafeLauncherCls.open_media_file(bad_path, SafeLauncherCls.IMAGE_EXTS),
			"SafeLauncher.open_media_file(IMAGE_EXTS) blocks: %s" % bad_path
		)
		check_fn.call(
			not SafeLauncherCls.open_media_file(bad_path, SafeLauncherCls.MEDIA_EXTS),
			"SafeLauncher.open_media_file(MEDIA_EXTS) blocks: %s" % bad_path
		)

	check_fn.call(
		not SafeLauncherCls.is_valid_media_path(mp4_path, SafeLauncherCls.IMAGE_EXTS, true),
		"SafeLauncher rejects MP4 video when IMAGE_EXTS is required"
	)
	check_fn.call(
		not SafeLauncherCls.is_valid_media_path(png_path, SafeLauncherCls.MEDIA_EXTS, true),
		"SafeLauncher rejects PNG image when MEDIA_EXTS is required"
	)
	check_fn.call(
		SafeLauncherCls.is_valid_media_path(
			TEMP_OUTSIDE_FILE, SafeLauncherCls.IMAGE_EXTS, true, true
		),
		"SafeLauncher allows outside media dir only when explicitly confirmed"
	)

	_cleanup_temp_files(test_files)


## Verifies `ProjectSchema._normalize_ref_board` flags malformed or disallowed paths on load.
static func _test_ref_board_normalization(check_fn: Callable) -> void:
	var raw_proj: Dictionary = ProjectSchemaCls.create_game_project(
		"ref_board_safety_test", "RefBoard Safety Test"
	)
	var chapters_var: Variant = raw_proj.get("chapters")
	var chapters: Array = chapters_var if chapters_var is Array else []
	var ch: Dictionary = chapters[0]
	ch["ref_board"] = {
		"view_offset": [0.0, 0.0],
		"zoom": 1.0,
		"images": [
			{"id": "img_ok", "path": "user://projects_media/p1/good.png"},
			{"id": "img_exe", "path": "user://projects_media/p1/evil.exe"},
			{"id": "img_uri", "path": "file:///etc/passwd"},
			{"id": "img_trav", "path": "user://projects_media/p1/../../escape.png"}
		],
		"media_refs": [
			{"id": "med_ok", "kind": "video", "path": "user://projects_media/p1/ref.mp4"},
			{"id": "med_sh", "kind": "video", "path": "user://projects_media/p1/run.sh"},
			{"id": "med_desk", "kind": "audio", "path": "user://projects_media/p1/app.desktop"}
		]
	}
	var norm: Dictionary = ProjectSchemaCls.normalize_project(raw_proj)
	var norm_ch: Dictionary = ProjectSchemaCls.get_active_chapter(norm)
	var rb: Dictionary = norm_ch.get("ref_board", {})
	var imgs: Array = rb.get("images", [])
	var meds: Array = rb.get("media_refs", [])

	check_fn.call(imgs.size() == 4, "Normalized ref_board preserves 4 image entries")
	check_fn.call(
		bool((imgs[0] as Dictionary).get("path_valid", false)),
		"Valid image path flagged true"
	)
	check_fn.call(
		not bool((imgs[1] as Dictionary).get("path_valid", true)),
		".exe image path flagged false"
	)
	check_fn.call(
		not bool((imgs[2] as Dictionary).get("path_valid", true)),
		"file:// image path flagged false"
	)
	check_fn.call(
		not bool((imgs[3] as Dictionary).get("path_valid", true)),
		".. traversal image path flagged false"
	)

	check_fn.call(meds.size() == 3, "Normalized ref_board preserves 3 media_ref entries")
	check_fn.call(
		bool((meds[0] as Dictionary).get("path_valid", false)),
		"Valid video path flagged true"
	)
	check_fn.call(
		not bool((meds[1] as Dictionary).get("path_valid", true)),
		".sh media path flagged false"
	)
	check_fn.call(
		not bool((meds[2] as Dictionary).get("path_valid", true)),
		".desktop media path flagged false"
	)

	var svg_proj: Dictionary = ProjectSchemaCls.create_game_project(
		"ref_board_svg_test", "RefBoard SVG Test"
	)
	var svg_chapters_var: Variant = svg_proj.get("chapters")
	var svg_chapters: Array = svg_chapters_var if svg_chapters_var is Array else []
	var svg_ch: Dictionary = svg_chapters[0]
	svg_ch["ref_board"] = {
		"view_offset": [0.0, 0.0],
		"zoom": 1.0,
		"images": [
			{"id": "img_svg", "path": "user://projects_media/p1/diagram.svg"},
			{"id": "img_svg_up", "path": "user://projects_media/p1/LOGO.SVG"}
		],
		"media_refs": []
	}
	var norm_svg: Dictionary = ProjectSchemaCls.normalize_project(svg_proj)
	var norm_svg_ch: Dictionary = ProjectSchemaCls.get_active_chapter(norm_svg)
	var svg_rb: Dictionary = norm_svg_ch.get("ref_board", {})
	var svg_imgs: Array = svg_rb.get("images", [])
	check_fn.call(
		svg_imgs.size() == 2 and bool((svg_imgs[0] as Dictionary).get("path_valid", false)),
		"Normalized ref_board keeps .svg image path_valid = true for in-app rendering"
	)
	check_fn.call(
		svg_imgs.size() == 2 and bool((svg_imgs[1] as Dictionary).get("path_valid", false)),
		"Normalized ref_board keeps uppercase .SVG image path_valid = true for in-app rendering"
	)


## Verifies `RefImageCard` disables external open for disallowed and active SVG files.
static func _test_ref_image_card_disables_open(root_node: Node, check_fn: Callable) -> void:
	if root_node == null:
		return
	var card_res: Resource = ResourceLoader.load("res://scripts/ui/ref_image_card.gd")
	var card_gd: GDScript = card_res as GDScript
	check_fn.call(card_gd != null, "RefImageCard script loads for SafeLauncher test")
	if card_gd == null:
		return

	var abs_dir: String = ProjectSettings.globalize_path(TEMP_MEDIA_DIR)
	DirAccess.make_dir_recursive_absolute(abs_dir)
	var card_files: Array[String] = ["card_ok.png", "card_vec.svg", "CARD_UPPER.SVG"]
	for fname: String in card_files:
		_write_dummy_file(TEMP_MEDIA_DIR.path_join(fname))

	var card: Node = card_gd.new()
	root_node.add_child(card)
	card.call(
		&"setup",
		"ch_1", "img_bad", "user://projects_media/p1/evil.sh", "Evil",
		Vector2.ZERO, Vector2(200.0, 150.0), Callable()
	)
	card.call(&"hydrate_ui")
	var open_btn: Button = card.get(&"_open_btn") as Button
	check_fn.call(
		open_btn != null and open_btn.disabled,
		"RefImageCard disables external open button for disallowed .sh path"
	)
	card.call(&"_on_open_external_pressed")
	root_node.remove_child(card)
	card.free()

	var svg_path: String = TEMP_MEDIA_DIR.path_join("card_vec.svg")
	var svg_card: Node = card_gd.new()
	root_node.add_child(svg_card)
	svg_card.call(
		&"setup",
		"ch_1", "img_svg", svg_path, "Vector",
		Vector2.ZERO, Vector2(200.0, 150.0), Callable()
	)
	svg_card.call(&"hydrate_ui")
	var svg_open_btn: Button = svg_card.get(&"_open_btn") as Button
	check_fn.call(
		not bool(svg_card.get(&"_is_missing_state")),
		"RefImageCard keeps existing .svg valid for in-app rendering"
	)
	check_fn.call(
		svg_open_btn != null and svg_open_btn.disabled,
		"RefImageCard disables external open button for existing .svg file"
	)
	svg_card.call(&"_on_open_external_pressed")
	root_node.remove_child(svg_card)
	svg_card.free()

	var upper_svg_path: String = TEMP_MEDIA_DIR.path_join("CARD_UPPER.SVG")
	var upper_card: Node = card_gd.new()
	root_node.add_child(upper_card)
	upper_card.call(
		&"setup",
		"ch_1", "img_svg_up", upper_svg_path, "UpperVector",
		Vector2.ZERO, Vector2(200.0, 150.0), Callable()
	)
	var dummy_img: Image = Image.create(4, 4, false, Image.FORMAT_RGBA8)
	var dummy_tex: ImageTexture = ImageTexture.create_from_image(dummy_img)
	upper_card.call(&"apply_loaded_texture", dummy_tex, 1.0, 0)
	var upper_open_btn: Button = upper_card.get(&"_open_btn") as Button
	check_fn.call(
		upper_open_btn != null and upper_open_btn.disabled,
		"RefImageCard keeps external open disabled for uppercase .SVG after texture load"
	)
	upper_card.call(&"_on_open_external_pressed")
	root_node.remove_child(upper_card)
	upper_card.free()

	var png_path: String = TEMP_MEDIA_DIR.path_join("card_ok.png")
	var png_card: Node = card_gd.new()
	root_node.add_child(png_card)
	png_card.call(
		&"setup",
		"ch_1", "img_png", png_path, "Raster",
		Vector2.ZERO, Vector2(200.0, 150.0), Callable()
	)
	png_card.call(&"hydrate_ui")
	var png_open_btn: Button = png_card.get(&"_open_btn") as Button
	check_fn.call(
		png_open_btn != null and not png_open_btn.disabled,
		"RefImageCard enables external open button for existing .png file"
	)
	root_node.remove_child(png_card)
	png_card.free()

	_cleanup_temp_files(card_files)


## Verifies `RefMediaLoader` skips decoding disallowed paths and reloads copied project media.
static func _test_ref_media_loader_validation(root_node: Node, check_fn: Callable) -> void:
	if root_node == null:
		return
	var card_gd: GDScript = ResourceLoader.load("res://scripts/ui/ref_image_card.gd") as GDScript
	var loader_gd: GDScript = (
		ResourceLoader.load("res://scripts/ui/ref_media_loader.gd") as GDScript
	)
	check_fn.call(
		card_gd != null and loader_gd != null,
		"RefImageCard and RefMediaLoader scripts load for async validation test"
	)
	if card_gd == null or loader_gd == null:
		return

	var abs_dir: String = ProjectSettings.globalize_path(TEMP_MEDIA_DIR)
	DirAccess.make_dir_recursive_absolute(abs_dir)
	var test_files: Array[String] = ["valid.png", "bad.tga", "bad.exr", "payload.sh"]
	var valid_png: String = TEMP_MEDIA_DIR.path_join("valid.png")
	_write_tiny_png(valid_png)
	_write_dummy_file(TEMP_MEDIA_DIR.path_join("bad.tga"))
	_write_dummy_file(TEMP_MEDIA_DIR.path_join("bad.exr"))
	_write_dummy_file(TEMP_MEDIA_DIR.path_join("payload.sh"))
	_write_tiny_png(TEMP_OUTSIDE_FILE)

	card_gd.call(&"clear_tex_cache")
	var loader: RefCounted = loader_gd.new()
	var blocked_paths: Array[String] = [
		TEMP_MEDIA_DIR.path_join("../__test_safe_launcher/valid.png"),
		"user://projects_media/../../etc/passwd.png",
		TEMP_MEDIA_DIR.path_join("bad.tga"),
		TEMP_MEDIA_DIR.path_join("bad.exr"),
		TEMP_MEDIA_DIR.path_join("payload.sh")
	]
	for bad_path: String in blocked_paths:
		var card: Node = card_gd.new()
		root_node.add_child(card)
		card.call(
			&"setup",
			"ch_1", "img_bad", bad_path, "Bad",
			Vector2.ZERO, Vector2(200.0, 150.0), Callable()
		)
		check_fn.call(
			bool(card.call(&"is_missing_state")),
			"RefImageCard marks disallowed path as missing state: %s" % bad_path
		)
		check_fn.call(
			str(card.call(&"get_resolved_abs_path")).is_empty(),
			"RefImageCard returns empty resolved path for disallowed path: %s" % bad_path
		)
		loader.call(&"enqueue_card_load", card, 0)
		check_fn.call(
			int(loader.call(&"get_active_task_count")) == 0,
			"RefMediaLoader.enqueue_card_load skips worker decode for: %s" % bad_path
		)
		var direct_tid: int = int(
			loader.call(&"enqueue_image_decode", bad_path, card.get_instance_id(), 0)
		)
		var global_tid: int = int(
			loader.call(
				&"enqueue_image_decode",
				ProjectSettings.globalize_path(bad_path),
				card.get_instance_id(),
				0
			)
		)
		check_fn.call(
			direct_tid == -1 and global_tid == -1 and int(loader.call(&"get_active_task_count")) == 0,
			"RefMediaLoader.enqueue_image_decode rejects disallowed path: %s" % bad_path
		)
		root_node.remove_child(card)
		card.free()

	var ok_card: Node = card_gd.new()
	root_node.add_child(ok_card)
	ok_card.call(
		&"setup",
		"ch_1", "img_ok", valid_png, "Valid",
		Vector2.ZERO, Vector2(200.0, 150.0), Callable()
	)
	check_fn.call(
		not bool(ok_card.call(&"is_missing_state"))
		and not str(ok_card.call(&"get_resolved_abs_path")).is_empty(),
		"RefImageCard accepts allowlisted PNG inside user://projects_media"
	)
	loader.call(&"enqueue_card_load", ok_card, 0)
	check_fn.call(
		int(loader.call(&"get_active_task_count")) == 1,
		"RefMediaLoader.enqueue_card_load queues decode for valid project media PNG"
	)
	loader.call(&"shutdown")
	root_node.remove_child(ok_card)
	ok_card.free()

	var ext_card: Node = card_gd.new()
	root_node.add_child(ext_card)
	ext_card.call(
		&"setup",
		"ch_1", "img_ext", TEMP_OUTSIDE_FILE, "External",
		Vector2.ZERO, Vector2(200.0, 150.0), Callable()
	)
	check_fn.call(
		not bool(ext_card.call(&"is_missing_state"))
		and not str(ext_card.call(&"get_resolved_abs_path")).is_empty(),
		"External allowlisted local image path is accepted by RefImageCard (v1.4 policy)"
	)
	loader.call(&"enqueue_card_load", ext_card, 0)
	check_fn.call(
		int(loader.call(&"get_active_task_count")) == 1,
		"RefMediaLoader queues decode for valid external local image path"
	)
	loader.call(&"shutdown")
	ext_card.call(&"update_image_path", valid_png)
	check_fn.call(
		not bool(ext_card.call(&"is_missing_state"))
		and bool(ext_card.call(&"needs_async_load"))
		and not str(ext_card.call(&"get_resolved_abs_path")).is_empty(),
		"update_image_path prepares validated reload after copying external image to project media"
	)
	loader.call(&"enqueue_card_load", ext_card, 0)
	check_fn.call(
		int(loader.call(&"get_active_task_count")) == 1,
		"RefMediaLoader queues decode after update_image_path points to project media"
	)
	loader.call(&"shutdown")
	root_node.remove_child(ext_card)
	ext_card.free()
	card_gd.call(&"clear_tex_cache")
	_cleanup_temp_files(test_files)


## Writes a tiny 4x4 PNG image at `virtual_path` for async decode validation tests.
static func _write_tiny_png(virtual_path: String) -> void:
	var img: Image = Image.create(4, 4, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.2, 0.5, 0.8, 1.0))
	img.save_png(ProjectSettings.globalize_path(virtual_path))


## Writes a tiny dummy file at `virtual_path` for local media validation tests.
static func _write_dummy_file(virtual_path: String) -> void:
	var f: FileAccess = FileAccess.open(virtual_path, FileAccess.WRITE)
	if f != null:
		f.store_string("test")
		f.close()


## Removes temporary test files and directory created during media validation tests.
static func _cleanup_temp_files(test_files: Array[String]) -> void:
	for fname: String in test_files:
		var abs_f: String = ProjectSettings.globalize_path(TEMP_MEDIA_DIR.path_join(fname))
		if FileAccess.file_exists(abs_f):
			DirAccess.remove_absolute(abs_f)
	var abs_out: String = ProjectSettings.globalize_path(TEMP_OUTSIDE_FILE)
	if FileAccess.file_exists(abs_out):
		DirAccess.remove_absolute(abs_out)
	var abs_dir: String = ProjectSettings.globalize_path(TEMP_MEDIA_DIR)
	if DirAccess.dir_exists_absolute(abs_dir):
		DirAccess.remove_absolute(abs_dir)


## Records one pass/fail assertion in standalone test runner mode.
func _check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("  [PASS] %s" % label)
	else:
		_failures += 1
		push_error("  [FAIL] %s" % label)
