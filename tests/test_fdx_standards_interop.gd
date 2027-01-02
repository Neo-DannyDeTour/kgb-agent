extends SceneTree

## Unit & regression tests for standards-compliant FDX XML parser isolation,
## standard metadata interop (<SceneProperties>, <TagData>, <SmartType>),
## 8-field generic title page extraction, legacy KgbField compatibility,
## and entity_tag_line hydration across both FDX import flows.

const FdxCodecCls = preload("res://scripts/data/fdx_codec.gd")
const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")
const ScriptImporterCls = preload("res://scripts/data/script_importer.gd")
const EntityRegistryCls = preload("res://scripts/data/entity_registry.gd")

var _passed: int = 0
var _failed: int = 0


func _init() -> void:
	_test_nested_scene_properties_and_alternate_collection()
	_test_title_page_header_footer_isolation_and_8_fields()
	_test_standard_export_and_dual_import_hydration_with_cyrillic()
	_test_legacy_kgb_field_import_regression()
	_test_external_inline_tag_data_import()
	print("[FDX_INTEROP] Passed: %d, Failed: %d" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("[PASS] %s" % msg)
	else:
		_failed += 1
		printerr("[FAIL] %s" % msg)


func _test_nested_scene_properties_and_alternate_collection() -> void:
	var fd_xml: String = "\n".join([
		"<?xml version=\"1.0\" encoding=\"UTF-8\"?>",
		"<FinalDraft DocumentType=\"Script\" Template=\"No\" Version=\"4\">",
		"  <Content>",
		"    <Paragraph Type=\"Scene Heading\" Number=\"7\">",
		"      <SceneProperties Length=\"1 4/8\" Page=\"1\" Title=\"Interrogation Room\">",
		"        <SceneArcBeats>",
		"          <SceneArcBeat Name=\"DETECTIVE\">",
		"            <Paragraph><Text>ARC BEAT SHOULD NOT LEAK INTO HEADING</Text></Paragraph>",
		"          </SceneArcBeat>",
		"        </SceneArcBeats>",
		"        <Summary>",
		"          <Paragraph><Text>Detective corners the suspect.</Text></Paragraph>",
		"        </Summary>",
		"      </SceneProperties>",
		"      <Text>INT. INTERROGATION ROOM - NIGHT</Text>",
		"    </Paragraph>",
		"    <Paragraph Type=\"Character\"><Text>DETECTIVE</Text></Paragraph>",
		"    <Paragraph Type=\"Dialogue\">",
		"      <Text>Tell me where the cipher is.</Text>",
		"      <AlternateCollection>",
		"        <Alternate>",
		"          <Paragraph><Text>ALT TAKE ONE SHOULD NEVER APPEND.</Text></Paragraph>",
		"        </Alternate>",
		"        <Alternate>",
		"          <Paragraph><Text>ALT TAKE TWO SHOULD NEVER APPEND.</Text></Paragraph>",
		"        </Alternate>",
		"      </AlternateCollection>",
		"    </Paragraph>",
		"  </Content>",
		"</FinalDraft>"
	])
	var parsed: Dictionary = FdxCodecCls.parse_fdx(fd_xml, "Fallback")
	var chs: Array = parsed.get("chapters", []) as Array
	var beats: Array = (chs[0] as Dictionary).get("beats", []) as Array if chs.size() == 1 else []
	var b0: Dictionary = beats[0] as Dictionary if beats.size() == 1 else {}
	var body: String = str(b0.get("body", ""))
	_check(
		bool(parsed.get("ok", false))
		and beats.size() == 1
		and str(b0.get("title", "")) == "Interrogation Room"
		and str(b0.get("synopsis", "")) == "Detective corners the suspect."
		and body.contains("INT. INTERROGATION ROOM - NIGHT #7#")
		and not body.contains(".Detective")
		and not body.contains(".INT.")
		and not body.contains("ARC BEAT SHOULD NOT LEAK")
		and body.contains("Tell me where the cipher is.")
		and not body.contains("ALT TAKE ONE")
		and not body.contains("ALT TAKE TWO"),
		"External FDX with SceneProperties/Summary/SceneArcBeats and AlternateCollection parses cleanly"
	)


func _test_title_page_header_footer_isolation_and_8_fields() -> void:
	var tp_xml: String = "\n".join([
		"<?xml version=\"1.0\" encoding=\"UTF-8\"?>",
		"<FinalDraft DocumentType=\"Script\" Template=\"No\" Version=\"4\">",
		"  <Content>",
		"    <Paragraph Type=\"Scene Heading\"><Text>EXT. HARBOR - DAWN</Text></Paragraph>",
		"    <Paragraph Type=\"Action\"><Text>Fog drifts across the pier.</Text></Paragraph>",
		"  </Content>",
		"  <TitlePage>",
		"    <HeaderAndFooter FooterVisible=\"Yes\" HeaderVisible=\"Yes\">",
		"      <Header>",
		"        <Paragraph Alignment=\"Right\"><Text>LEAKED HEADER TITLE</Text></Paragraph>",
		"      </Header>",
		"      <Footer>",
		"        <Paragraph Alignment=\"Right\"><Text>LEAKED FOOTER PAGE 1</Text></Paragraph>",
		"      </Footer>",
		"    </HeaderAndFooter>",
		"    <Content>",
		"      <Paragraph Alignment=\"Center\"><Text Style=\"Bold\">THE IRON COMPASS</Text></Paragraph>",
		"      <Paragraph Alignment=\"Center\"><Text>Written by</Text></Paragraph>",
		"      <Paragraph Alignment=\"Center\"><Text>Elena Vance</Text></Paragraph>",
		"      <Paragraph Alignment=\"Center\"><Text>Based on the novel by M. Orlov</Text></Paragraph>",
		"      <Paragraph Alignment=\"Left\"><Text>Second Draft - March 15, 2026</Text></Paragraph>",
		"      <Paragraph Alignment=\"Left\"><Text>elena.vance@agency.example</Text></Paragraph>",
		"      <Paragraph Alignment=\"Left\"><Text>© 2026 Iron Compass Productions</Text></Paragraph>",
		"      <Paragraph Alignment=\"Left\"><Text>Notes: Festival submission copy</Text></Paragraph>",
		"    </Content>",
		"  </TitlePage>",
		"</FinalDraft>"
	])
	var parsed: Dictionary = FdxCodecCls.parse_fdx(tp_xml, "Fallback")
	var tp: Dictionary = parsed.get("title_page", {}) as Dictionary
	_check(
		bool(parsed.get("ok", false))
		and str(tp.get("title", "")) == "THE IRON COMPASS"
		and str(tp.get("credit", "")) == "Written by"
		and str(tp.get("author", "")) == "Elena Vance"
		and str(tp.get("source", "")) == "Based on the novel by M. Orlov"
		and str(tp.get("draft_date", "")) == "Second Draft - March 15, 2026"
		and str(tp.get("contact", "")) == "elena.vance@agency.example"
		and str(tp.get("copyright", "")) == "© 2026 Iron Compass Productions"
		and str(tp.get("notes", "")) == "Festival submission copy"
		and not str(tp).contains("LEAKED HEADER")
		and not str(tp).contains("LEAKED FOOTER"),
		"TitlePage ignores HeaderAndFooter and extracts all 8 generic external FDX fields"
	)


func _test_standard_export_and_dual_import_hydration_with_cyrillic() -> void:
	var proj: Dictionary = ProjectSchemaCls.create_game_project(
		"fdx_std_rt", "Шифр Зимы", "Глава 1: Вокзал", 1, 2, 2, ""
	)
	var tp: Dictionary = (proj["script"] as Dictionary)["title_page"]
	tp["title"] = "Шифр Зимы"
	tp["credit"] = "Written by"
	tp["author"] = "Алексей Волков"
	tp["source"] = "Original Game Script"
	tp["draft_date"] = "2026-04-12"
	tp["contact"] = "alex@studio.example"
	tp["copyright"] = "© 2026 Studio"
	tp["notes"] = "UTF-8 & Cyrillic round-trip"

	var ch2: Dictionary = ProjectSchemaCls.create_chapter(2, "Глава 2: Порт", 1, 2, 2, "", "ch_2")
	(proj["chapters"] as Array).append(ch2)
	(proj["bible"] as Dictionary)["entities"] = [
		{"id": "ent_1", "type": "character", "slug": "aleksey", "display_name": "Алексей"},
		{"id": "ent_2", "type": "location", "slug": "vokzal", "display_name": "Вокзал"},
		{"id": "ent_3", "type": "item", "slug": "klyuch", "display_name": "Ключ"},
		{"id": "ent_4", "type": "enemy", "slug": "strazh", "display_name": "Страж"}
	]
	var c1_cells: Dictionary = ((proj["chapters"] as Array)[0]["matrix"] as Dictionary)["cells"]
	c1_cells["a0_r0_c0"] = {
		"beat_uid": "b_1", "seq_code": "0100", "custom_title": "Встреча",
		"beat_ids": [], "notes": "", "locked": false,
		"entity_tags": {
			"character_ids": ["ent_1"],
			"location_ids": ["ent_2"],
			"item_ids": ["ent_3"],
			"enemy_ids": ["ent_4"]
		}
	}
	var c2_cells: Dictionary = (ch2["matrix"] as Dictionary)["cells"]
	c2_cells["a0_r0_c0"] = {
		"beat_uid": "b_2", "seq_code": "0200", "custom_title": "Побег",
		"beat_ids": [], "notes": "", "locked": false
	}
	var bs: Dictionary = (proj["script"] as Dictionary)["beat_scripts"]
	bs["ch_1::b_1"] = "\n".join([
		"= Алексей забирает ключ у вокзала.",
		"INT. VOKZAL - NIGHT",
		"",
		"АЛЕКСЕЙ",
		"Ключ у меня."
	])
	bs["ch_2::b_2"] = "EXT. HARBOR - DAWN\n\nКорабль отходит."

	var xml: String = FdxCodecCls.export_project_fdx(proj, "", "en")
	var content_slice: String = xml.substr(
		xml.find("<Content>"), xml.find("</Content>") - xml.find("<Content>")
	)
	_check(
		xml.contains("Version=\"4\"")
		and xml.contains("<SceneProperties ")
		and xml.contains("<TagData>")
		and xml.contains("<TagCategories>")
		and xml.contains("<TagDefinitions>")
		and xml.contains("<Tags>")
		and xml.contains("<SmartType>")
		and xml.contains("<Characters>")
		and xml.contains("<Locations>")
		and not content_slice.contains("KgbField="),
		"export_project_fdx emits Version 4 XML with SceneProperties, TagData, SmartType and zero KgbField in Content"
	)

	# Path A: New-project import via ScriptImporter.parse_file
	var tmp_path: String = ProjectSettings.globalize_path("user://tmp_fdx_std_interop.fdx")
	var f: FileAccess = FileAccess.open(tmp_path, FileAccess.WRITE)
	if f != null:
		f.store_string(xml)
		f.close()
	var imp_new: Dictionary = ScriptImporterCls.parse_file(tmp_path)
	DirAccess.remove_absolute(tmp_path)
	var new_proj: Dictionary = imp_new.get("project", {}) as Dictionary
	var new_beats: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(new_proj, "")
	var nb0: Dictionary = new_beats[0] if new_beats.size() >= 1 else {}
	var nb0_tags: Dictionary = nb0.get("entity_tags", {}) as Dictionary
	var new_ents: Array = EntityRegistryCls.get_entities(new_proj)
	var new_tp: Dictionary = (new_proj.get("script", {}) as Dictionary).get("title_page", {}) as Dictionary
	_check(
		bool(imp_new.get("ok", false))
		and new_beats.size() == 2
		and str(nb0.get("chapter_title", "")) == "Глава 1: Вокзал"
		and str(nb0.get("seq_code", "")) == "0100"
		and str(nb0.get("synopsis", "")).contains("Алексей забирает ключ")
		and (nb0_tags.get("character_ids", []) as Array).size() == 1
		and (nb0_tags.get("location_ids", []) as Array).size() == 1
		and (nb0_tags.get("item_ids", []) as Array).size() == 1
		and (nb0_tags.get("enemy_ids", []) as Array).size() == 1
		and new_ents.size() == 4
		and str(new_tp.get("title", "")) == "Шифр Зимы"
		and str(new_tp.get("copyright", "")) == "© 2026 Studio"
		and str(new_tp.get("notes", "")) == "UTF-8 & Cyrillic round-trip",
		"ScriptImporter.parse_file hydrates all 4 entity tag types, Cyrillic entities, synopses, and 8 title-page fields"
	)

	# Path B: Existing-project import via ScreenplayModel.apply_imported_script_to_project -> _append_beats_to_chapter
	var parsed: Dictionary = FdxCodecCls.parse_fdx(xml, "Fallback")
	var existing_proj: Dictionary = ProjectSchemaCls.create_game_project(
		"existing_fdx", "Existing", "Base Chapter", 1, 2, 2, ""
	)
	var apply_res: Dictionary = ScreenplayModelCls.apply_imported_script_to_project(
		existing_proj, parsed, "new_chapter", "ch_1"
	)
	var ex_beats: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(existing_proj, "")
	var eb0: Dictionary = ex_beats[0] if ex_beats.size() >= 1 else {}
	var eb0_tags: Dictionary = eb0.get("entity_tags", {}) as Dictionary
	var ex_ents: Array = EntityRegistryCls.get_entities(existing_proj)
	_check(
		bool(apply_res.get("ok", false))
		and ex_beats.size() == 2
		and str(eb0.get("chapter_title", "")) == "Глава 1: Вокзал"
		and str(eb0.get("seq_code", "")) == "0100"
		and str(eb0.get("synopsis", "")).contains("Алексей забирает ключ")
		and (eb0_tags.get("character_ids", []) as Array).size() == 1
		and (eb0_tags.get("location_ids", []) as Array).size() == 1
		and (eb0_tags.get("item_ids", []) as Array).size() == 1
		and (eb0_tags.get("enemy_ids", []) as Array).size() == 1
		and ex_ents.size() == 4,
		"ScreenplayModel._append_beats_to_chapter hydrates entity_tag_line and synopses on existing-project FDX import"
	)


func _test_legacy_kgb_field_import_regression() -> void:
	var legacy_xml: String = "\n".join([
		"<?xml version=\"1.0\" encoding=\"UTF-8\"?>",
		"<FinalDraft DocumentType=\"Script\" Template=\"No\" Version=\"4\">",
		"  <Content>",
		"    <Paragraph Type=\"General\" KgbField=\"chapter_heading\"><Text>Legacy Act I</Text></Paragraph>",
		"    <Paragraph Type=\"General\" KgbField=\"seq_heading\"><Text>SEQ. 0500 — Legacy Opening</Text></Paragraph>",
		"    <Paragraph Type=\"General\" KgbField=\"entity_tags\"><Text># character:ivan # location:metro</Text></Paragraph>",
		"    <Paragraph Type=\"General\" KgbField=\"synopsis\"><Text>Ivan boards the midnight train.</Text></Paragraph>",
		"    <Paragraph Type=\"Scene Heading\"><Text>INT. METRO - NIGHT</Text></Paragraph>",
		"    <Paragraph Type=\"Action\"><Text>Doors hiss shut.</Text></Paragraph>",
		"  </Content>",
		"</FinalDraft>"
	])
	var tmp_leg: String = ProjectSettings.globalize_path("user://tmp_fdx_legacy_reg.fdx")
	var f: FileAccess = FileAccess.open(tmp_leg, FileAccess.WRITE)
	if f != null:
		f.store_string(legacy_xml)
		f.close()
	var imp_new: Dictionary = ScriptImporterCls.parse_file(tmp_leg)
	DirAccess.remove_absolute(tmp_leg)
	var leg_proj: Dictionary = imp_new.get("project", {}) as Dictionary
	var leg_beats: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(leg_proj, "")
	var lb0: Dictionary = leg_beats[0] if leg_beats.size() >= 1 else {}
	var lb0_tags: Dictionary = lb0.get("entity_tags", {}) as Dictionary

	var leg_parsed: Dictionary = FdxCodecCls.parse_fdx(legacy_xml, "Fallback")
	var ex_proj: Dictionary = ProjectSchemaCls.create_game_project("ex_leg", "Ex", "Ch 1")
	ScreenplayModelCls.apply_imported_script_to_project(ex_proj, leg_parsed, "new_chapter", "ch_1")
	var ex_beats: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(ex_proj, "")
	var eb0: Dictionary = ex_beats[0] if ex_beats.size() >= 1 else {}
	var eb0_tags: Dictionary = eb0.get("entity_tags", {}) as Dictionary

	_check(
		bool(imp_new.get("ok", false))
		and leg_beats.size() == 1
		and str(lb0.get("chapter_title", "")) == "Legacy Act I"
		and str(lb0.get("seq_code", "")) == "0500"
		and str(lb0.get("synopsis", "")) == "Ivan boards the midnight train."
		and (lb0_tags.get("character_ids", []) as Array).size() == 1
		and (lb0_tags.get("location_ids", []) as Array).size() == 1
		and ex_beats.size() == 1
		and str(eb0.get("seq_code", "")) == "0500"
		and (eb0_tags.get("character_ids", []) as Array).size() == 1
		and (eb0_tags.get("location_ids", []) as Array).size() == 1,
		"Legacy KgbField FDX files remain backward-compatible and hydrate entity tags across both import paths"
	)


func _test_external_inline_tag_data_import() -> void:
	var inline_xml: String = "\n".join([
		"<?xml version=\"1.0\" encoding=\"UTF-8\"?>",
		"<FinalDraft DocumentType=\"Script\" Template=\"No\" Version=\"4\">",
		"  <Content>",
		"    <Paragraph Type=\"Scene Heading\"><Text>INT. LAB - DAY</Text></Paragraph>",
		"    <Paragraph Type=\"Action\">",
		"      <Text TagNumber=\"1\">DR. CHEN</Text>",
		"      <Text> inspects the </Text>",
		"      <Text TagNumber=\"2\">QUANTUM CORE</Text>",
		"      <Text>.</Text>",
		"    </Paragraph>",
		"  </Content>",
		"  <TagData>",
		"    <TagCategories>",
		"      <TagCategory Id=\"c1\" Name=\"Cast Members\" Number=\"1\"/>",
		"      <TagCategory Id=\"c2\" Name=\"Props\" Number=\"2\"/>",
		"    </TagCategories>",
		"    <TagDefinitions>",
		"      <TagDefinition CatId=\"c1\" Id=\"d1\" Label=\"Dr. Chen\"/>",
		"      <TagDefinition CatId=\"c2\" Id=\"d2\" Label=\"Quantum Core\"/>",
		"    </TagDefinitions>",
		"    <Tags>",
		"      <Tag Number=\"1\"><TagDefn Id=\"d1\"/></Tag>",
		"      <Tag Number=\"2\"><TagDefn Id=\"d2\"/></Tag>",
		"    </Tags>",
		"  </TagData>",
		"</FinalDraft>"
	])
	var parsed: Dictionary = FdxCodecCls.parse_fdx(inline_xml, "Lab")
	var chs: Array = parsed.get("chapters", []) as Array
	var beats: Array = (chs[0] as Dictionary).get("beats", []) as Array if chs.size() == 1 else []
	var b0: Dictionary = beats[0] as Dictionary if beats.size() == 1 else {}
	var tl: String = str(b0.get("entity_tag_line", ""))
	_check(
		bool(parsed.get("ok", false))
		and tl.contains("# character:dr_chen")
		and tl.contains("# item:quantum_core"),
		"External Final Draft inline <Text TagNumber> + <TagData> resolves into beat entity_tag_line"
	)
