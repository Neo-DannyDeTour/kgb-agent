extends RefCounted
const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")
## Smoke checks for PR #13 pluggable narrative exporters.

const NarrativeExporterCls = preload("res://scripts/data/exporters/narrative_exporter.gd")
const ProppArchetypeLinksCls = preload("res://scripts/data/propp_archetype_links.gd")


static func _test_narrative_exporters_v22(check_fn: Callable) -> void:
	var proj: Dictionary = ProjectSchemaCls.create_game_project(
		"exp_smoke", "Exporter Smoke", "Ch 1"
	)
	var bible: Dictionary = proj["bible"]
	bible["gameplay_mechanics"] = "Stealth traversal"
	bible["propp_archetypes"] = {
		"hero": ProppArchetypeLinksCls.make_binding("ent_1", "Stale Bella"),
		"villain": "Tunnel Stalker"
	}
	bible["entities"] = [
		{
			"id": "ent_1",
			"slug": "bella",
			"type": "character",
			"display_name": "Bella Live",
			"role": "Hero",
			"aliases": ["BELLA"],
			"summary": "Dock infiltrator",
			"is_protagonist": true
		}
	]
	var chs: Array = proj["chapters"]
	var ch0: Dictionary = chs[0]
	ch0["craft_lens_id"] = "shklovsky_defamiliarization"
	ch0["story_text"] = "Harbor infiltration treatment."
	ch0["backtracking_mods"] = ["Double patrol"]
	ch0["propp"] = {"formula_string": "A^1 B^2 ↑", "moves": [], "tokens": []}
	var mat: Dictionary = ch0["matrix"]
	var cells: Dictionary = mat["cells"]
	cells["a0_r0_c0"] = {
		"beat_uid": "b_1", "seq_code": "0100", "custom_title": "Intro",
		"beat_ids": [1],
		"entity_tags": {"character_ids": ["ent_1"]},
		"framework_meta": {
			"framework_id": "propp",
			"stage_id": "propp_8",
			"propp_symbol": "A",
			"propp_subtype": "A¹",
			"move_index": 1,
			"move_label": "Move 1",
			"repeat": 2
		},
		"notes": "INT. DOCK - NIGHT\n\nBELLA\nMove out."
	}
	var norm: Dictionary = ProjectSchemaCls.normalize_project(proj)
	for spec: Dictionary in NarrativeExporterCls.get_format_specs():
		var fid: String = str(spec.get("id", ""))
		var out: String = NarrativeExporterCls.export_project(fid, norm, "", "en")
		check_fn.call(
			not out.is_empty() and out.contains("beat_b_1")
			and out.contains("shklovsky_defamiliarization")
			and out.contains("A^1 B^2 ↑")
			and out.contains("bella")
			and out.contains("Bella Live")
			and out.contains("Tunnel Stalker")
			and not out.contains("\"hero\": \"{")
			and not out.contains("propp_archetype.hero: {")
			and out.contains("propp_8"),
			"NarrativeExporter '%s' emits beat beat_b_1 with resolved archetypes and framework_meta"
				% fid
		)
