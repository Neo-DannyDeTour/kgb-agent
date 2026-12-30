## Unit tests and linear-scaling benchmark for the unified Fountain emphasis parser.
extends SceneTree

const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")
const FdxCodecCls = preload("res://scripts/data/fdx_codec.gd")

var _ran: bool = false
var _passes: int = 0
var _failures: int = 0


func _process(_delta: float) -> bool:
	if _ran:
		return true
	_ran = true
	print("=== Screenplay Unified Emphasis Parser Test & Benchmark Suite ===")
	_test_basic_and_combined_parity()
	_test_escapes_and_snake_case()
	_test_nested_emphasis_parity()
	_test_nested_stars_multistar_escapes_and_math_parity()
	_test_empty_unclosed_and_notes()
	_test_entity_and_bracket_escaping()
	_test_plain_text_fast_path()
	_bench_linear_scaling()
	print("=== Summary: %d passed, %d failed ===" % [_passes, _failures])
	quit(0 if _failures == 0 else 1)
	return true


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passes += 1
		print("[PASS] %s" % msg)
	else:
		_failures += 1
		printerr("[FAIL] %s" % msg)


func _make_project_with_line(line: String) -> Dictionary:
	var proj: Dictionary = ProjectSchemaCls.create_game_project(
		"emph_test", "Emphasis Test", "Chapter 1"
	)
	var ch0: Dictionary = (proj["chapters"] as Array)[0]
	var cells: Dictionary = (ch0["matrix"] as Dictionary)["cells"]
	cells["a0_r0_c0"] = {
		"beat_uid": "b_1", "seq_code": "0100", "custom_title": "Scene",
		"beat_ids": [], "notes": line
	}
	((proj["script"] as Dictionary)["beat_scripts"] as Dictionary)["ch_1::b_1"] = line
	return proj


func _test_basic_and_combined_parity() -> void:
	var src: String = "Plain ***urgent*** **fast** *now* _quietly_ end."
	var runs: Array[Dictionary] = ScreenplayModelCls.parse_inline_emphasis_runs(src)
	var expected_runs: Array[Dictionary] = [
		{"text": "Plain ", "bold": false, "italic": false, "underline": false},
		{"text": "urgent", "bold": true, "italic": true, "underline": false},
		{"text": " ", "bold": false, "italic": false, "underline": false},
		{"text": "fast", "bold": true, "italic": false, "underline": false},
		{"text": " ", "bold": false, "italic": false, "underline": false},
		{"text": "now", "bold": false, "italic": true, "underline": false},
		{"text": " ", "bold": false, "italic": false, "underline": false},
		{"text": "quietly", "bold": false, "italic": false, "underline": true},
		{"text": " end.", "bold": false, "italic": false, "underline": false}
	]
	_check(runs == expected_runs, "parse_inline_emphasis_runs matches ***, **, *, _ runs")

	var bb: String = ScreenplayModelCls._format_inline_bbcode(src)
	var want_bb: String = (
		"Plain [b][i]urgent[/i][/b] [b]fast[/b] [i]now[/i] [u]quietly[/u] end."
	)
	_check(bb == want_bb, "BBCode formats ***, **, *, _ with exact parity (got: %s)" % bb)

	var html: String = ScreenplayModelCls._format_inline_html(src)
	var want_html: String = (
		"Plain <strong><em>urgent</em></strong> <strong>fast</strong> "
		+ "<em>now</em> <u>quietly</u> end."
	)
	_check(html == want_html, "HTML formats ***, **, *, _ with exact parity")

	var fdx_runs: String = FdxCodecCls._fountain_inline_to_fdx_runs(src)
	var want_fdx: String = (
		"<Text>Plain </Text>"
		+ "<Text Style=\"Bold+Italic\">urgent</Text>"
		+ "<Text> </Text>"
		+ "<Text Style=\"Bold\">fast</Text>"
		+ "<Text> </Text>"
		+ "<Text Style=\"Italic\">now</Text>"
		+ "<Text> </Text>"
		+ "<Text Style=\"Underline\">quietly</Text>"
		+ "<Text> end.</Text>"
	)
	_check(fdx_runs == want_fdx, "FDX formats ***, **, *, _ with exact parity")


func _test_escapes_and_snake_case() -> void:
	var esc_src: String = "Keep \\*literal\\* and \\_under\\_ and *escaped \\* star*."
	var runs: Array[Dictionary] = ScreenplayModelCls.parse_inline_emphasis_runs(esc_src)
	var expected_runs: Array[Dictionary] = [
		{"text": "Keep *literal* and _under_ and ", "bold": false, "italic": false, "underline": false},
		{"text": "escaped * star", "bold": false, "italic": true, "underline": false},
		{"text": ".", "bold": false, "italic": false, "underline": false}
	]
	_check(runs == expected_runs, "Escaped \\* and \\_ stay literal outside and inside emphasis")

	var bb: String = ScreenplayModelCls._format_inline_bbcode(esc_src)
	_check(
		bb == "Keep *literal* and _under_ and [i]escaped * star[/i].",
		"BBCode preserves escaped \\* and \\_"
	)
	var html: String = ScreenplayModelCls._format_inline_html(esc_src)
	_check(
		html == "Keep *literal* and _under_ and <em>escaped * star</em>.",
		"HTML preserves escaped \\* and \\_"
	)
	var fdx_runs: String = FdxCodecCls._fountain_inline_to_fdx_runs(esc_src)
	_check(
		fdx_runs == (
			"<Text>Keep *literal* and _under_ and </Text>"
			+ "<Text Style=\"Italic\">escaped * star</Text>"
			+ "<Text>.</Text>"
		),
		"FDX preserves escaped \\* and \\_"
	)

	var snake_src: String = "Use beat_uid and seq_0100_beat and тест_имя then _real_."
	var s_runs: Array[Dictionary] = ScreenplayModelCls.parse_inline_emphasis_runs(snake_src)
	_check(
		s_runs.size() == 3
		and str(s_runs[0].get("text", "")) == "Use beat_uid and seq_0100_beat and тест_имя then "
		and not bool(s_runs[0].get("underline", false))
		and str(s_runs[1].get("text", "")) == "real"
		and bool(s_runs[1].get("underline", false)),
		"Snake-case ASCII and Unicode identifiers stay plain while _real_ is underlined"
	)
	_check(
		ScreenplayModelCls._format_inline_bbcode(snake_src)
			== "Use beat_uid and seq_0100_beat and тест_имя then [u]real[/u].",
		"BBCode keeps snake-case identifiers plain"
	)
	_check(
		ScreenplayModelCls._format_inline_html(snake_src)
			== "Use beat_uid and seq_0100_beat and тест_имя then <u>real</u>.",
		"HTML keeps snake-case identifiers plain"
	)
	_check(
		FdxCodecCls._fountain_inline_to_fdx_runs(snake_src)
			== (
				"<Text>Use beat_uid and seq_0100_beat and тест_имя then </Text>"
				+ "<Text Style=\"Underline\">real</Text>"
				+ "<Text>.</Text>"
			),
		"FDX keeps snake-case identifiers plain"
	)


func _test_nested_emphasis_parity() -> void:
	var nested_src: String = "**bold _and under_** and ***all _three_***"
	var runs: Array[Dictionary] = ScreenplayModelCls.parse_inline_emphasis_runs(nested_src)
	var expected_runs: Array[Dictionary] = [
		{"text": "bold ", "bold": true, "italic": false, "underline": false},
		{"text": "and under", "bold": true, "italic": false, "underline": true},
		{"text": " and ", "bold": false, "italic": false, "underline": false},
		{"text": "all ", "bold": true, "italic": true, "underline": false},
		{"text": "three", "bold": true, "italic": true, "underline": true}
	]
	_check(runs == expected_runs, "parse_inline_emphasis_runs combines nested style flags")

	var bb: String = ScreenplayModelCls._format_inline_bbcode(nested_src)
	_check(
		bb == (
			"[b]bold [/b][b][u]and under[/u][/b] and "
			+ "[b][i]all [/i][/b][b][i][u]three[/u][/i][/b]"
		),
		"BBCode formats nested emphasis runs with balanced tags"
	)
	var html: String = ScreenplayModelCls._format_inline_html(nested_src)
	_check(
		html == (
			"<strong>bold </strong><strong><u>and under</u></strong> and "
			+ "<strong><em>all </em></strong><strong><em><u>three</u></em></strong>"
		),
		"HTML formats nested emphasis runs with balanced tags"
	)
	var fdx_runs: String = FdxCodecCls._fountain_inline_to_fdx_runs(nested_src)
	_check(
		fdx_runs == (
			"<Text Style=\"Bold\">bold </Text>"
			+ "<Text Style=\"Bold+Underline\">and under</Text>"
			+ "<Text> and </Text>"
			+ "<Text Style=\"Bold+Italic\">all </Text>"
			+ "<Text Style=\"Bold+Italic+Underline\">three</Text>"
		),
		"FDX formats nested emphasis runs with combined + Style attributes"
	)


func _test_nested_stars_multistar_escapes_and_math_parity() -> void:
	# 1. Nested bold-italic inside italic: *italic **bold-italic** italic*
	var nested_star: String = "*italic **bold-italic** italic*"
	var ns_runs: Array[Dictionary] = ScreenplayModelCls.parse_inline_emphasis_runs(nested_star)
	var expected_ns: Array[Dictionary] = [
		{"text": "italic ", "bold": false, "italic": true, "underline": false},
		{"text": "bold-italic", "bold": true, "italic": true, "underline": false},
		{"text": " italic", "bold": false, "italic": true, "underline": false}
	]
	_check(ns_runs == expected_ns, "Parses *italic **bold-italic** italic* into nested style runs")
	_check(
		ScreenplayModelCls._format_inline_bbcode(nested_star)
			== "[i]italic [/i][b][i]bold-italic[/i][/b][i] italic[/i]",
		"BBCode renders *italic **bold-italic** italic* with exact parity"
	)
	_check(
		ScreenplayModelCls._format_inline_html(nested_star)
			== "<em>italic </em><strong><em>bold-italic</em></strong><em> italic</em>",
		"HTML renders *italic **bold-italic** italic* with exact parity"
	)
	_check(
		FdxCodecCls._fountain_inline_to_fdx_runs(nested_star) == (
			"<Text Style=\"Italic\">italic </Text>"
			+ "<Text Style=\"Bold+Italic\">bold-italic</Text>"
			+ "<Text Style=\"Italic\"> italic</Text>"
		),
		"FDX renders *italic **bold-italic** italic* with exact parity"
	)

	# 2. Nested italic inside bold & shared closing ***: **bold *bold-italic* bold** and *italic **bold-italic***
	var bi_runs: Array[Dictionary] = ScreenplayModelCls.parse_inline_emphasis_runs(
		"**bold *bold-italic* bold**"
	)
	_check(
		bi_runs == [
			{"text": "bold ", "bold": true, "italic": false, "underline": false},
			{"text": "bold-italic", "bold": true, "italic": true, "underline": false},
			{"text": " bold", "bold": true, "italic": false, "underline": false}
		],
		"Parses **bold *bold-italic* bold** into nested style runs"
	)
	var shared_close_runs: Array[Dictionary] = ScreenplayModelCls.parse_inline_emphasis_runs(
		"*italic **bold-italic***"
	)
	_check(
		shared_close_runs == [
			{"text": "italic ", "bold": false, "italic": true, "underline": false},
			{"text": "bold-italic", "bold": true, "italic": true, "underline": false}
		],
		"Parses *italic **bold-italic*** with shared closing ***"
	)

	# 3. Backslash-escaped multi-star sequences: \**literal** and \***literal***
	var esc2: String = "\\**literal**"
	_check(
		ScreenplayModelCls.parse_inline_emphasis_runs(esc2)
			== [{"text": "**literal**", "bold": false, "italic": false, "underline": false}],
		"Escaped \\**literal** stays plain literal **literal**"
	)
	_check(
		ScreenplayModelCls._format_inline_bbcode(esc2) == "**literal**"
		and ScreenplayModelCls._format_inline_html(esc2) == "**literal**"
		and FdxCodecCls._fountain_inline_to_fdx_runs(esc2) == "<Text>**literal**</Text>",
		"BBCode, HTML, and FDX render \\**literal** as plain text with exact parity"
	)

	var esc3: String = "\\***literal***"
	_check(
		ScreenplayModelCls.parse_inline_emphasis_runs(esc3)
			== [{"text": "***literal***", "bold": false, "italic": false, "underline": false}],
		"Escaped \\***literal*** stays plain literal ***literal***"
	)
	_check(
		ScreenplayModelCls._format_inline_bbcode(esc3) == "***literal***"
		and ScreenplayModelCls._format_inline_html(esc3) == "***literal***"
		and FdxCodecCls._fountain_inline_to_fdx_runs(esc3) == "<Text>***literal***</Text>",
		"BBCode, HTML, and FDX render \\***literal*** as plain text with exact parity"
	)

	var esc_inner: String = "**bold \\**still bold**"
	_check(
		ScreenplayModelCls.parse_inline_emphasis_runs(esc_inner)
			== [{"text": "bold **still bold", "bold": true, "italic": false, "underline": false}],
		"Escaped \\** inside **...** does not prematurely close bold span"
	)

	# 4. Space-bounded mathematical asterisks: 2 * 3 * 4
	var math_src: String = "2 * 3 * 4"
	_check(
		ScreenplayModelCls.parse_inline_emphasis_runs(math_src)
			== [{"text": "2 * 3 * 4", "bold": false, "italic": false, "underline": false}],
		"Space-bounded asterisks 2 * 3 * 4 stay unstyled plain text"
	)
	_check(
		ScreenplayModelCls._format_inline_bbcode(math_src) == "2 * 3 * 4"
		and ScreenplayModelCls._format_inline_html(math_src) == "2 * 3 * 4"
		and FdxCodecCls._fountain_inline_to_fdx_runs(math_src) == "<Text>2 * 3 * 4</Text>",
		"BBCode, HTML, and FDX leave 2 * 3 * 4 unstyled with exact parity"
	)


func _test_empty_unclosed_and_notes() -> void:
	_check(
		ScreenplayModelCls.parse_inline_emphasis_runs("").is_empty(),
		"Empty line returns empty runs array"
	)
	_check(
		ScreenplayModelCls._format_inline_bbcode("") == "",
		"Empty line returns empty BBCode string"
	)
	_check(
		ScreenplayModelCls._format_inline_html("") == "",
		"Empty line returns empty HTML string"
	)
	_check(
		FdxCodecCls._fountain_inline_to_fdx_runs("") == "<Text></Text>",
		"Empty line preserves <Text></Text> in FDX"
	)

	for unclosed: String in [
		"Start *unclosed",
		"Start **unclosed",
		"Start ***unclosed",
		"Start _unclosed"
	]:
		var u_runs: Array[Dictionary] = ScreenplayModelCls.parse_inline_emphasis_runs(unclosed)
		_check(
			u_runs.size() == 1 and str(u_runs[0].get("text", "")) == unclosed
			and not bool(u_runs[0].get("bold", false))
			and not bool(u_runs[0].get("italic", false))
			and not bool(u_runs[0].get("underline", false)),
			"Unclosed emphasis marker remains plain text: %s" % unclosed
		)

	var note_src: String = "Keep **moving** [[note [x] here]] _now_."
	var bb_note: String = ScreenplayModelCls._format_inline_bbcode(note_src)
	_check(
		bb_note == (
			"Keep [b]moving[/b] [i][color=#6EE7B7][lb][lb]note [lb]x] here]][/color][/i] [u]now[/u]."
		),
		"BBCode preserves inline [[notes]] styling and bracket escaping alongside emphasis"
	)
	var html_note: String = ScreenplayModelCls._format_inline_html(note_src)
	_check(
		html_note == "Keep <strong>moving</strong>  <u>now</u>.",
		"HTML strips inline [[notes]] while preserving surrounding emphasis"
	)


func _test_entity_and_bracket_escaping() -> void:
	var bb_src: String = "Tag **[b]raw[/b]** & [x]"
	var bb_out: String = ScreenplayModelCls._format_inline_bbcode(bb_src)
	_check(
		bb_out == "Tag [b][lb]b]raw[lb]/b][/b] & [lb]x]",
		"BBCode escapes literal [ without double-escaping generated [b]/[/b] tags"
	)

	var html_src: String = "A & B < **\"bold\"** > *it*"
	var html_out: String = ScreenplayModelCls._format_inline_html(html_src)
	_check(
		html_out == "A &amp; B &lt; <strong>&quot;bold&quot;</strong> &gt; <em>it</em>",
		"HTML escapes entities per run without double-escaping <strong>/<em> tags"
	)

	var fdx_src: String = "A & B < **\"it's\"** > _ok_"
	var fdx_out: String = FdxCodecCls._fountain_inline_to_fdx_runs(fdx_src)
	_check(
		fdx_out == (
			"<Text>A &amp; B &lt; </Text>"
			+ "<Text Style=\"Bold\">&quot;it&apos;s&quot;</Text>"
			+ "<Text> &gt; </Text>"
			+ "<Text Style=\"Underline\">ok</Text>"
		),
		"FDX XML-escapes entities per run without double-escaping <Text> tags"
	)


func _test_plain_text_fast_path() -> void:
	var plain_line: String = "INT. HARBOR - NIGHT\n\nPlain action line without any markers."
	var proj: Dictionary = _make_project_with_line(plain_line)

	var before: int = ScreenplayModelCls._parse_emphasis_scan_calls
	var runs: Array[Dictionary] = ScreenplayModelCls.parse_inline_emphasis_runs(
		"Plain action line without any markers."
	)
	var after_runs: int = ScreenplayModelCls._parse_emphasis_scan_calls
	_check(
		runs.size() == 1 and after_runs == before,
		"parse_inline_emphasis_runs bypasses scan loop on plain text"
	)

	var bb: String = ScreenplayModelCls.parse_fountain_to_bbcode(plain_line)
	var after_bb: int = ScreenplayModelCls._parse_emphasis_scan_calls
	_check(
		bb.contains("Plain action line") and after_bb == before,
		"parse_fountain_to_bbcode bypasses emphasis scan loop on plain text"
	)

	var html: String = ScreenplayModelCls.export_project_printable_html(proj, "", "en")
	var after_html: int = ScreenplayModelCls._parse_emphasis_scan_calls
	_check(
		html.contains("Plain action line") and after_html == before,
		"export_project_printable_html bypasses emphasis scan loop on plain text"
	)

	var fdx: String = FdxCodecCls.export_fountain_to_fdx(plain_line, {"title": "Plain"})
	var after_fdx: int = ScreenplayModelCls._parse_emphasis_scan_calls
	_check(
		fdx.contains("<Text>Plain action line without any markers.</Text>") and after_fdx == before,
		"export_fountain_to_fdx bypasses emphasis scan loop on plain text"
	)

	# Confirm emphasized text actually increments the scan counter.
	var emph_runs: Array[Dictionary] = ScreenplayModelCls.parse_inline_emphasis_runs("*scanned*")
	_check(
		emph_runs.size() == 1 and ScreenplayModelCls._parse_emphasis_scan_calls > before,
		"Emphasized text enters the shared emphasis scanner"
	)


func _make_repeated(unit: String, target_len: int) -> String:
	var parts: PackedStringArray = PackedStringArray()
	var total: int = 0
	while total < target_len:
		parts.append(unit)
		total += unit.length()
	return "".join(parts).substr(0, target_len)


func _measure_all_paths(line: String, iters: int) -> Dictionary:
	var proj: Dictionary = _make_project_with_line(line)

	var t0: int = Time.get_ticks_usec()
	for _k: int in range(iters):
		ScreenplayModelCls.parse_inline_emphasis_runs(line)
	var t_runs: int = Time.get_ticks_usec() - t0

	t0 = Time.get_ticks_usec()
	for _k: int in range(iters):
		ScreenplayModelCls.parse_fountain_to_bbcode(line)
	var t_bb: int = Time.get_ticks_usec() - t0

	t0 = Time.get_ticks_usec()
	for _k: int in range(iters):
		ScreenplayModelCls.export_project_printable_html(proj, "", "en")
	var t_html: int = Time.get_ticks_usec() - t0

	t0 = Time.get_ticks_usec()
	for _k: int in range(iters):
		FdxCodecCls.export_fountain_to_fdx(line, {"title": "Bench"})
	var t_fdx: int = Time.get_ticks_usec() - t0

	return {"runs": t_runs, "bb": t_bb, "html": t_html, "fdx": t_fdx}


func _bench_linear_scaling() -> void:
	var plain_unit: String = "The quick brown fox jumps over the lazy dog near the dock. "
	var emph_unit: String = "Plain text **bold** and *italic* and _under_ and ***both*** beat_uid. "

	var p1k: String = _make_repeated(plain_unit, 1000)
	var p8k: String = _make_repeated(plain_unit, 8000)
	var e1k: String = _make_repeated(emph_unit, 1000)
	var e8k: String = _make_repeated(emph_unit, 8000)
	var s1k: String = _make_repeated(plain_unit, 990) + " *end*"
	var s8k: String = _make_repeated(plain_unit, 7990) + " *end*"

	var bp1: Dictionary = _measure_all_paths(p1k, 5)
	var bp8: Dictionary = _measure_all_paths(p8k, 5)
	var be1: Dictionary = _measure_all_paths(e1k, 5)
	var be8: Dictionary = _measure_all_paths(e8k, 5)
	var bs1: Dictionary = _measure_all_paths(s1k, 5)
	var bs8: Dictionary = _measure_all_paths(s8k, 5)

	# For an 8x length increase: linear O(L) is ~8x, quadratic O(L^2) is ~64x.
	var max_linear_ratio: float = 20.0
	for case_pair: Array in [
		["plain", bp1, bp8],
		["dense_emph", be1, be8],
		["sparse_emph", bs1, bs8]
	]:
		var cname: String = str(case_pair[0])
		var d1: Dictionary = case_pair[1]
		var d8: Dictionary = case_pair[2]
		var r_runs: float = float(d8["runs"]) / maxf(1.0, float(d1["runs"]))
		var r_bb: float = float(d8["bb"]) / maxf(1.0, float(d1["bb"]))
		var r_html: float = float(d8["html"]) / maxf(1.0, float(d1["html"]))
		var r_fdx: float = float(d8["fdx"]) / maxf(1.0, float(d1["fdx"]))
		print(
			"[BENCH %s 1k->8k] runs=%d->%dus (%.2fx) | bb=%d->%dus (%.2fx) | "
			% [cname, d1["runs"], d8["runs"], r_runs, d1["bb"], d8["bb"], r_bb]
			+ "html=%d->%dus (%.2fx) | fdx=%d->%dus (%.2fx)"
			% [d1["html"], d8["html"], r_html, d1["fdx"], d8["fdx"], r_fdx]
		)
		_check(
			r_runs < max_linear_ratio and r_bb < max_linear_ratio
			and r_html < max_linear_ratio and r_fdx < max_linear_ratio,
			"8x %s scaling stays linear O(L) across all 4 paths (< %.0fx)"
			% [cname, max_linear_ratio]
		)
