extends RefCounted
const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")
## Smoke checks for PR #13 pluggable narrative exporters.

const NarrativeExporterCls = preload("res://scripts/data/exporters/narrative_exporter.gd")


static func _test_narrative_exporters_v22(check_fn: Callable) -> void:
	var proj: Dictionary = ProjectSchemaCls.create_game_project(
		"exp_smoke", "Exporter Smoke", "Ch 1"
	)
	var chs: Array = proj["chapters"]
	var ch0: Dictionary = chs[0]
	var mat: Dictionary = ch0["matrix"]
	var cells: Dictionary = mat["cells"]
	cells["a0_r0_c0"] = {
		"beat_uid": "b_1", "seq_code": "0100", "custom_title": "Intro",
		"beat_ids": [1], "notes": "INT. DOCK - NIGHT\n\nBELLA\nMove out."
	}
	var norm: Dictionary = ProjectSchemaCls.normalize_project(proj)
	for spec: Dictionary in NarrativeExporterCls.get_format_specs():
		var fid: String = str(spec.get("id", ""))
		var out: String = NarrativeExporterCls.export_project(fid, norm, "", "en")
		check_fn.call(
			not out.is_empty() and out.contains("seq_0100_b_1"),
			"NarrativeExporter '%s' emits beat seq_0100_b_1" % fid
		)
