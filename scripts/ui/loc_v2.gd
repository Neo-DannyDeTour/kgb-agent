## Additional EN/RU localization dictionary for KGB Agent v2 tabs and features.
class_name LocV2
extends RefCounted

## Bilingual translation table merged via fallback inside [Loc.t].
const STRINGS_V2: Dictionary = {
	"tab_script": {"en": "Script", "ru": "Сценарий"},
	"tab_ref_board": {"en": "Ref Board", "ru": "Референсы"},
	"tab_history": {"en": "History", "ru": "История"},
	"chapter_lbl": {"en": "Chapter:", "ru": "Глава:"},
	"add_chapter_btn": {"en": "+ Chapter", "ru": "+ Глава"},
	"rename_chapter_btn": {"en": "Rename", "ru": "Переименовать"},
	"delete_chapter_btn": {"en": "Delete Chapter", "ru": "Удалить главу"},
	"confirm_delete_chapter": {
		"en": "Delete this chapter and its beats? This cannot be undone.",
		"ru": "Удалить эту главу и все её биты? Это действие нельзя отменить."
	},
	"chapter_name_ph": {
		"en": "Chapter title (e.g. Chapter 1 - Josephine K)...",
		"ru": "Название главы (напр. Глава 1 - Джозефина К)..."
	},
	"first_chapter_lbl": {"en": "First Chapter:", "ru": "Первая глава:"},
	"chapters_count_fmt": {"en": "%d chapters", "ru": "Глав: %d"},
	"new_chapter_title": {"en": "New Chapter", "ru": "Новая глава"},
	"rename_chapter_title": {"en": "Rename Chapter", "ru": "Переименовать главу"},
	"game_bible_hdr": {
		"en": "Shared Game Bible (All Chapters)",
		"ru": "Общая библия игры (все главы)"
	},
	"chapter_mission_hdr": {
		"en": "Chapter Mission / Outline",
		"ru": "Миссия / план текущей главы"
	},
	"characters_lbl": {"en": "Characters", "ru": "Персонажи"},
	"characters_ph": {
		"en": "Named characters, roles, motives, relationships...",
		"ru": "Персонажи, роли, мотивы, отношения..."
	},
	"items_lbl": {"en": "Items & Relics", "ru": "Предметы и артефакты"},
	"items_ph": {
		"en": "Key items, weapons, keys, clues, lore objects...",
		"ru": "Ключевые предметы, оружие, ключи, улики..."
	},
	"beat_input_ph": {
		"en": "Search or type beat # / title...",
		"ru": "Поиск или ввод # бита / названия..."
	},
	"add_from_list_btn": {"en": "Add from List", "ru": "Выбрать из списка"},
	"hide_list_btn": {"en": "Hide List", "ru": "Скрыть список"},
	"seq_code_lbl": {"en": "SEQ Code:", "ru": "Код SEQ:"},
	"undo_btn": {"en": "Undo", "ru": "Отмена"},
	"redo_btn": {"en": "Redo", "ru": "Повтор"},
	"use_custom_title_hint": {
		"en": "Custom title overrides the KGB beat label in headings and exports.",
		"ru": "Своё название заменяет заголовок бита КГБ в сценарии и экспорте."
	},
	"custom_title_lbl": {"en": "Custom Title:", "ru": "Своё название:"},
	"script_all_chapters": {"en": "All Chapters", "ru": "Все главы"},
	"script_search_ph": {
		"en": "Search SEQ, scene, or dialogue...",
		"ru": "Поиск по SEQ, сцене или диалогу..."
	},
	"script_title_page_btn": {"en": "Title Page", "ru": "Титульный лист"},
	"script_renumber_btn": {"en": "Renumber SEQ", "ru": "Перенумеровать SEQ"},
	"script_preview_btn": {"en": "Preview", "ru": "Предпросмотр"},
	"script_export_fountain": {"en": "Export .fountain", "ru": "Экспорт .fountain"},
	"script_export_fdx": {"en": "Export .fdx", "ru": "Экспорт .fdx"},
	"script_export_md": {"en": "Export .md", "ru": "Экспорт .md"},
	"script_export_html": {
		"en": "Export Print HTML",
		"ru": "Экспорт HTML (печать)"
	},
	"script_export_pdf": {"en": "Export PDF", "ru": "Экспорт PDF"},
	"script_pdf_dialog_title": {
		"en": "Export Screenplay PDF (US Letter, Courier 12pt)",
		"ru": "Экспорт сценария в PDF (US Letter, Courier 12pt)"
	},
	"script_pdf_confirm_btn": {"en": "Export PDF", "ru": "Экспортировать PDF"},
	"script_pdf_opt_title_page": {
		"en": "Include Title Page",
		"ru": "Включить титульный лист"
	},
	"script_pdf_opt_scene_numbers": {
		"en": "Include Dual-Margin Scene Numbers",
		"ru": "Нумерация сцен на обоих полях"
	},
	"script_pdf_opt_notes": {
		"en": "Include [[Notes]] & = Synopses",
		"ru": "Включить [[заметки]] и = синопсисы"
	},
	"script_pdf_opt_headings": {
		"en": "Include Chapter & SEQ Headings",
		"ru": "Включить заголовки глав и SEQ"
	},
	"script_export_json": {"en": "Export JSON", "ru": "Экспорт JSON"},
	"script_export_csv": {"en": "Export CSV", "ru": "Экспорт CSV"},
	"script_import_btn": {"en": "Import", "ru": "Импорт"},
	"script_import_dialog_title": {
		"en": "Import Screenplay or Narrative (.fountain, .fdx, .ink, .yarn, .twee, .json)",
		"ru": "Импорт сценария или нарратива (.fountain, .fdx, .ink, .yarn, .twee, .json)"
	},
	"script_import_mode_title": {
		"en": "Import Screenplay",
		"ru": "Импорт сценария"
	},
	"script_import_mode_msg": {
		"en": "Choose where to place %d imported beat(s) without overwriting existing scenes:",
		"ru": "Куда поместить импортированные биты (%d) без перезаписи существующих сцен?"
	},
	"script_import_mode_match_msg": {
		"en": "Import %d beat(s) (%d match existing beats by UID/SEQ). Choose an import mode:",
		"ru": "Импорт битов: %d (совпадает по UID/SEQ: %d). Выберите режим импорта:"
	},
	"script_import_new_ch_btn": {
		"en": "New Chapter",
		"ru": "Новая глава"
	},
	"script_import_append_btn": {
		"en": "Append to Current Chapter",
		"ru": "Добавить в текущую главу"
	},
	"script_import_update_btn": {
		"en": "Update Matching Beats",
		"ru": "Обновить совпадающие биты"
	},
	"script_imported_fmt": {
		"en": "Imported %d beat(s) successfully.",
		"ru": "Импортировано битов: %d."
	},
	"script_imported_merge_fmt": {
		"en": "Updated %d, added %d, preserved %d beat(s).",
		"ru": "Обновлено: %d, добавлено: %d, сохранено: %d."
	},
	"script_imported_preserved_suffix_fmt": {
		"en": " (%d engine line(s) preserved as notes)",
		"ru": " (сохранено строк скрипта: %d)"
	},
	"script_import_err_fmt": {
		"en": "Import failed: %s",
		"ru": "Ошибка импорта: %s"
	},
	"script_page_est_fmt": {
		"en": "~%d pages / ~%d min",
		"ru": "~%d стр. / ~%d мин"
	},
	"script_page_est_one": {
		"en": "~1 page / ~1 min",
		"ru": "~1 стр. / ~1 мин"
	},
	"script_tp_title_lbl": {"en": "Title:", "ru": "Название:"},
	"script_tp_date_lbl": {"en": "Draft Date:", "ru": "Дата черновика:"},
	"script_tp_source_lbl": {"en": "Source:", "ru": "Первоисточник:"},
	"script_tp_contact_lbl": {"en": "Contact:", "ru": "Контакты:"},
	"script_tp_copyright_lbl": {"en": "Copyright:", "ru": "Копирайт:"},
	"script_tp_notes_lbl": {"en": "Notes:", "ru": "Заметки:"},
	"script_comments_lbl": {"en": "Beat Notes & Comments", "ru": "Заметки и комментарии"},
	"script_ai_draft_btn": {"en": "AI Draft Scene", "ru": "Черновик ИИ"},
	"script_ai_mode_replace": {"en": "Replace", "ru": "Заменить"},
	"script_ai_mode_append": {"en": "Append", "ru": "Дописать"},
	"script_jump_table_btn": {"en": "Open in Table", "ru": "Открыть в таблице"},
	"script_empty_hint": {
		"en": "No beats in this chapter yet. Add beats in Beat Studio first.",
		"ru": "В этой главе пока нет битов. Сначала добавьте их в Студии битов."
	},
	"script_confirm_renumber": {
		"en": "Renumber all SEQ codes in this chapter sequentially (100, 110, 120...)?",
		"ru": "Перенумеровать все коды SEQ в этой главе подряд (100, 110, 120...)?"
	},
	"script_current_beat_btn": {"en": "Current Beat", "ru": "Текущий бит"},
	"script_full_script_btn": {"en": "Full Script", "ru": "Весь сценарий"},
	"script_mode_single_btn": {"en": "Single Beat", "ru": "Один бит"},
	"script_mode_continuous_btn": {"en": "Continuous", "ru": "Непрерывно"},
	"script_continuous_divider_err_missing": {
		"en": "Save blocked: beat divider missing or modified (%s). Press Undo or click Restore Dividers.",
		"ru": "Сохранение заблокировано: разделитель бита удалён или изменён (%s). Нажмите Отменить или Восстановить разделители."
	},
	"script_continuous_divider_err_duplicate": {
		"en": "Save blocked: duplicate beat divider (%s). Press Undo or click Restore Dividers.",
		"ru": "Сохранение заблокировано: дубликат разделителя бита (%s). Нажмите Отменить или Восстановить разделители."
	},
	"script_continuous_divider_err_reordered": {
		"en": "Save blocked: beat dividers were reordered. Press Undo or click Restore Dividers.",
		"ru": "Сохранение заблокировано: порядок разделителей битов нарушен. Нажмите Отменить или Восстановить разделители."
	},
	"script_continuous_divider_err_leading": {
		"en": "Save blocked: text found above the first beat divider. Press Undo or click Restore Dividers.",
		"ru": "Сохранение заблокировано: обнаружен текст выше первого разделителя бита. Нажмите Отменить или Восстановить разделители."
	},
	"script_continuous_divider_err_generic": {
		"en": "Save blocked: beat dividers are invalid. Press Undo or click Restore Dividers.",
		"ru": "Сохранение заблокировано: разделители битов повреждены. Нажмите Отменить или Восстановить разделители."
	},
	"script_continuous_recover_btn": {
		"en": "Restore Dividers",
		"ru": "Восстановить разделители"
	},
	"script_continuous_recovered_status": {
		"en": "Beat dividers restored.",
		"ru": "Разделители битов восстановлены."
	},
	"script_prev_btn": {"en": "Prev Beat", "ru": "Пред. бит"},
	"script_next_btn": {"en": "Next Beat", "ru": "След. бит"},
	"ref_all_chapters_btn": {"en": "All Chapters", "ru": "Все главы"},
	"ref_add_images_btn": {"en": "+ Images", "ru": "+ Изображения"},
	"ref_fit_btn": {"en": "Fit View", "ru": "Вписать"},
	"ref_reset_zoom_btn": {"en": "100%", "ru": "100%"},
	"ref_copy_local_chk": {
		"en": "Copy files into project folder",
		"ru": "Копировать файлы в проект"
	},
	"ref_media_hdr": {"en": "Video & Audio Refs", "ru": "Видео и аудио референсы"},
	"ref_add_media_btn": {"en": "+ Add Media", "ru": "+ Медиа"},
	"ref_filter_all": {"en": "All", "ru": "Все"},
	"ref_filter_video": {"en": "Video", "ru": "Видео"},
	"ref_filter_audio": {"en": "Audio", "ru": "Аудио"},
	"ref_drop_hint": {
		"en": "Drag & drop images here or use + Images.",
		"ru": "Перетащите изображения сюда или нажмите + Изображения."
	},
	"ref_open_external_tip": {
		"en": "Open file in system player",
		"ru": "Открыть файл в системном плеере"
	},
	"ref_missing_file": {"en": "Missing file", "ru": "Файл не найден"},
	"history_hdr": {"en": "Project History", "ru": "История проекта"},
	"history_clear_btn": {"en": "Clear Old", "ru": "Очистить старые"},
	"history_current_tag": {"en": "CURRENT", "ru": "ТЕКУЩИЙ"},
	"history_empty_hint": {
		"en": "No history snapshots yet. Edits will appear here.",
		"ru": "Снимков истории пока нет. Правки появятся здесь."
	},
	"history_shortcut_hint": {
		"en": "Shortcuts: {mod}+Z Undo | {mod}+Y / {mod}+Shift+Z Redo | "
		+ "In text: {mod}+Alt+Z / {mod}+Alt+Y Project Undo/Redo",
		"ru": "Клавиши: {mod}+Z Отмена | {mod}+Y / {mod}+Shift+Z Повтор | "
		+ "В тексте: {mod}+Alt+Z / {mod}+Alt+Y история проекта"
	},
	"history_confirm_clear": {
		"en": "Clear all earlier history snapshots and keep only current state?",
		"ru": "Удалить все прошлые снимки истории и оставить только текущее состояние?"
	},
	"history_initial_state": {"en": "Initial State", "ru": "Начальное состояние"},
	"history_inspector_hdr": {"en": "Diff Inspector", "ru": "Инспектор изменений"},
	"history_compare_lbl": {"en": "Compare with:", "ru": "Сравнить с:"},
	"history_active_project": {"en": "Active Project (Current)", "ru": "Текущий проект"},
	"history_all_changed_beats": {"en": "All Changes", "ru": "Все изменения"},
	"history_select_hint": {
		"en": "Select a snapshot on the left to preview project changes.",
		"ru": "Выберите снимок слева, чтобы просмотреть изменения проекта."
	},
	"history_no_changes": {
		"en": "No changes between these snapshots.",
		"ru": "Изменений между этими снимками нет."
	},
	"history_diff_summary_fmt": {
		"en": "%d changed sections (+%d / -%d lines)",
		"ru": "Изменено разделов: %d (+%d / -%d строк)"
	},
	"history_section_premise": {"en": "Project Premise", "ru": "Завязка проекта"},
	"history_section_bible": {"en": "Game Bible", "ru": "Библия игры"},
	"history_section_gdd": {"en": "One-Page GDD", "ru": "Одностраничный GDD"},
	"history_section_title_page": {"en": "Title Page", "ru": "Титульный лист"},
	"history_section_chapter_meta": {
		"en": "Treatment & Structure",
		"ru": "Сюжет и структура"
	},
	"history_restore_beat_btn": {"en": "Restore Beat", "ru": "Восстановить бит"},
	"history_restore_chapter_btn": {"en": "Restore Chapter", "ru": "Восстановить главу"},
	"history_restore_bible_btn": {
		"en": "Restore Bible",
		"ru": "Восстановить Библию"
	},
	"history_restore_gdd_btn": {"en": "Restore GDD", "ru": "Восстановить GDD"},
	"history_restore_script_btn": {"en": "Restore Screenplay", "ru": "Восстановить сценарий"},
	"history_restore_full_btn": {"en": "Restore Full Project", "ru": "Откатить весь проект"},
	"history_confirm_full_title": {
		"en": "Confirm Full Project Rollback",
		"ru": "Подтверждение полного отката"
	},
	"history_confirm_full_body": {
		"en": "Replace the entire active project (Beat Studio, Game Bible, Ref Board, "
		+ "and Screenplay) with snapshot #%d (%s)? You can reverse this with Undo.",
		"ru": "Заменить весь активный проект (Студию битов, Библию игры, Референсы "
		+ "и Сценарий) снимком #%d (%s)? Это можно вернуть через Отмену."
	},
	"history_undo_action_btn": {"en": "History Undo", "ru": "Отмена истории"},
	"history_undo_action_tip": {
		"en": "Undo last project history snapshot (Ctrl+Alt+Z while editing text)",
		"ru": "Отменить последний снимок истории проекта (Ctrl+Alt+Z в редакторе текста)"
	},
	"lock_seq_chk": {"en": "Lock SEQ", "ru": "Закрепить SEQ"},
	"beat_lock_tip": {
		"en": "Lock SEQ code (protected from Renumber SEQ)",
		"ru": "Закрепить код SEQ (защита от перенумерации)"
	},
	"beat_unlock_tip": {
		"en": "Unlock SEQ code (allow Renumber SEQ)",
		"ru": "Разблокировать код SEQ (разрешить перенумерацию)"
	},
	"claude_mode_btn": {"en": "Anthropic Claude", "ru": "Anthropic Claude"},
	"openai_mode_btn": {"en": "OpenAI", "ru": "OpenAI"},
	"custom_mode_btn": {
		"en": "Custom OpenAI-Compatible",
		"ru": "Свой OpenAI-совместимый API"
	},
	"claude_hdr": {"en": "ANTHROPIC CLAUDE API", "ru": "API ANTHROPIC CLAUDE"},
	"openai_hdr": {"en": "OPENAI API", "ru": "API OPENAI"},
	"custom_api_hdr": {
		"en": "CUSTOM OPENAI-COMPATIBLE API",
		"ru": "СВОЙ OPENAI-СОВМЕСТИМЫЙ API"
	},
	"base_url_lbl": {"en": "Base URL:", "ru": "Базовый URL:"},
	"preset_providers_lbl": {"en": "Presets:", "ru": "Пресеты:"},
	"status_claude_ok": {"en": "Claude API key ready", "ru": "Ключ Claude готов"},
	"status_claude_err": {
		"en": "Claude API key missing",
		"ru": "Отсутствует ключ Claude"
	},
	"status_openai_ok": {"en": "OpenAI API key ready", "ru": "Ключ OpenAI готов"},
	"status_openai_err": {
		"en": "OpenAI API key missing",
		"ru": "Отсутствует ключ OpenAI"
	},
	"status_custom_ok": {
		"en": "Custom API configured",
		"ru": "Свой API настроен"
	},
	"status_custom_err": {
		"en": "Custom API URL or model missing",
		"ru": "Не указан URL или модель своего API"
	},
	"provider_claude_name": {"en": "Anthropic Claude", "ru": "Anthropic Claude"},
	"provider_openai_name": {"en": "OpenAI", "ru": "OpenAI"},
	"provider_custom_name": {"en": "Custom API", "ru": "Свой API"},
	"saved_short": {"en": "Saved", "ru": "Сохранено"},
	"add_beat_slot_btn": {"en": "+ Add Beat", "ru": "+ Бит"},
	"delete_empty_slot_tip": {
		"en": "Delete empty beat slot",
		"ru": "Удалить пустую ячейку"
	},
	"multi_select_hint": {
		"en": "Shift+Click: range | {mod}+Click: toggle | Esc: clear",
		"ru": "Shift+Клик: диапазон | {mod}+Клик: выбор | Esc: сброс"
	},
	"script_credit_lbl": {"en": "Credit:", "ru": "Авторство:"},
	"script_author_lbl": {"en": "Author:", "ru": "Автор:"},
	"script_author_ph": {"en": "Author name...", "ru": "Имя автора..."},
	"fetch_models_btn": {"en": "Fetch Models", "ru": "Загрузить модели"},
	"fetching_models_msg": {
		"en": "Fetching live Gemini models...",
		"ru": "Загрузка списка моделей Gemini..."
	},
	"fetching_provider_models_msg": {
		"en": "Fetching live models...",
		"ru": "Загрузка списка моделей..."
	},
	"custom_models_not_fetched": {
		"en": "Click Fetch Models to load list...",
		"ru": "Нажмите «Загрузить модели»..."
	},
	"fetched_models_fmt": {
		"en": "Loaded %d live models.",
		"ru": "Загружено моделей: %d."
	},
	"err_model_not_found_fmt": {
		"en": "Model '%s' not found on this endpoint. Pick a valid ID or click Fetch Models.",
		"ru": "Модель «%s» не найдена на эндпоинте. Выберите валидный ID или загрузите модели."
	},
	"warn_custom_model_unverified_fmt": {
		"en": "Endpoint responded (HTTP 200), but model '%s' could not be verified from /models.",
		"ru": "Эндпоинт ответил (HTTP 200), но модель «%s» не удалось проверить через /models."
	},
	"err_no_models_returned": {
		"en": "Endpoint returned no models.",
		"ru": "Эндпоинт не вернул список моделей."
	},
	"propp_quickstart_hdr": {
		"en": "QUICK START: HOW PROPP WORKS",
		"ru": "БЫСТРЫЙ СТАРТ: КАК РАБОТАЕТ ПРОПП"
	},
	"propp_subtypes_drawer_hdr": {
		"en": "SUBTYPES FOR %s",
		"ru": "ПОДТИПЫ ДЛЯ %s"
	},
	"propp_subtypes_prompt": {
		"en": "Click any symbol on the left to browse its numbered variations "
		+ "(e.g. A¹..A¹⁹, B¹..B⁷).",
		"ru": "Нажмите символ слева, чтобы открыть его пронумерованные вариации "
		+ "(напр. A¹..A¹⁹, B¹..B⁷)."
	},
	"propp_insert_base_fmt": {
		"en": "Insert Base %s",
		"ru": "Вставить базовый %s"
	},
	"draft_project_prefix": {
		"en": "Draft",
		"ru": "Черновик"
	},
	"structure_preset_lbl": {
		"en": "Structure Preset:",
		"ru": "Шаблон структуры:"
	},
	"preset_short_slice": {
		"en": "Short Slice (1 Act · 3×3)",
		"ru": "Короткий срез (1 акт · 3×3)"
	},
	"preset_standard_3act": {
		"en": "Standard 3-Act (3 Acts · 3×4)",
		"ru": "Стандарт 3 акта (3 акта · 3×4)"
	},
	"preset_extended_3act": {
		"en": "Extended 3-Act (3 Acts · 4×5)",
		"ru": "Расширенный 3 акта (3 акта · 4×5)"
	},
	"preset_campaign_5act": {
		"en": "5-Act Campaign (5 Acts · 3×4)",
		"ru": "Кампания 5 актов (5 актов · 3×4)"
	},
	"preset_custom": {
		"en": "Custom Matrix",
		"ru": "Своя матрица"
	},
	"advanced_matrix_collapsed": {
		"en": "▸ Advanced Matrix Dimensions",
		"ru": "▸ Расширенные размеры матрицы"
	},
	"advanced_matrix_expanded": {
		"en": "▾ Advanced Matrix Dimensions",
		"ru": "▾ Расширенные размеры матрицы"
	},
	"quick_start_title": {
		"en": "Quick Start: Projects → Beat Studio → Script",
		"ru": "Быстрый старт: Проекты → Биты → Сценарий"
	},
	"quick_start_body": {
		"en": "1. Open the starter slice or pick a preset here  →  "
		+ "2. Build beats & Game Bible in Beat Studio  →  "
		+ "3. Draft Fountain scenes in Script (Ref Board & History stay synced). "
		+ "All 8 authoring & reference tabs work offline — AI is optional "
		+ "(copy prompts for external web chat or configure AI in AI Settings).",
		"ru": "1. Откройте стартовый проект или выберите шаблон  →  "
		+ "2. Соберите биты и Библию игры в Студии битов  →  "
		+ "3. Пишите сцены в Сценарии (Референсы и История синхронизированы). "
		+ "Все 8 вкладок создания и справки работают офлайн — ИИ не обязателен "
		+ "(копируйте промпты во внешний чат или настройте ИИ в Настройках ИИ)."
	},
	"open_starter_btn": {
		"en": "Open Starter Project →",
		"ru": "Открыть стартовый проект →"
	},
	"reset_starter_btn": {
		"en": "Reset Starter",
		"ru": "Сбросить стартовый"
	},
	"reset_starter_confirm_title": {
		"en": "Reset Starter Project",
		"ru": "Сброс стартового проекта"
	},
	"reset_starter_confirm_body": {
		"en": "Reset \"Signal Tower 09\" to a clean V2 starter project in the current language? "
		+ "Existing edits and history for the starter project will be overwritten.",
		"ru": "Сбросить «Сигнальная башня 09» к исходному V2-шаблону на текущем языке? "
		+ "Текущие правки и история стартового проекта будут перезаписаны."
	},
	"reset_starter_confirm_ok": {
		"en": "Reset Starter",
		"ru": "Сбросить"
	},
	"status_starter_reset": {
		"en": "Starter project reset to clean V2 showcase.",
		"ru": "Стартовый проект сброшен к исходному V2-шаблону."
	},
	"dismiss_btn": {
		"en": "Dismiss",
		"ru": "Скрыть"
	},
	"open_ai_settings_btn": {
		"en": "Open AI Settings",
		"ru": "Открыть настройки ИИ"
	},
	"ai_error_fmt": {
		"en": "AI Error: %s",
		"ru": "Ошибка ИИ: %s"
	},
	"ai_draft_error_fmt": {
		"en": "AI draft error: %s",
		"ru": "Ошибка черновика ИИ: %s"
	},
	"status_pill_ready": {"en": "Ready", "ru": "Готово"},
	"status_pill_offline": {"en": "Offline", "ru": "Офлайн"},
	"status_pill_offline_mode": {"en": "Offline Mode", "ru": "Автономный режим"},
	"status_offline_mode_tip": {
		"en": "Offline / Manual mode — all 8 authoring & reference tabs work offline without AI",
		"ru": "Автономный режим — все 8 вкладок создания и справки работают офлайн без ИИ"
	},
	"ai_offline_mode_error": {
		"en": "Offline Mode is active. Use 'Copy Prompt' for external web chat or select an AI provider in AI Settings.",
		"ru": "Включён автономный режим. Используйте «Копировать промпт» для внешнего чата или выберите провайдера в Настройках ИИ."
	},
	"offline_mode_btn": {
		"en": "Offline / Manual (No AI)",
		"ru": "Офлайн / Вручную (без ИИ)"
	},
	"active_provider_offline": {
		"en": "Active: Offline / Manual (No AI)",
		"ru": "Активно: Офлайн / Вручную (без ИИ)"
	},
	"pull_disabled_offline_tip": {
		"en": "Start the Ollama daemon to download models.",
		"ru": "Запустите демон Ollama для загрузки моделей."
	},
	"copy_prompt_btn": {
		"en": "Copy Prompt",
		"ru": "Копировать промпт"
	},
	"copy_prompt_btn_tip": {
		"en": "Copy the assembled Stage 3 prompt to clipboard for external web chat",
		"ru": "Скопировать собранный промпт Этапа 3 в буфер обмена для внешнего чата"
	},
	"status_prompt_copied_fmt": {
		"en": "Copied prompt (%d characters).",
		"ru": "Промпт скопирован (%d симв.)."
	},
	"status_pitch_prompt_copied_fmt": {
		"en": "Copied beat pitch prompt (%d characters).",
		"ru": "Промпт идей для битов скопирован (%d симв.)."
	},
	"status_recap_prompt_copied_fmt": {
		"en": "Copied chapter recap prompt (%d characters).",
		"ru": "Промпт резюме главы скопирован (%d симв.)."
	},
	"status_repair_prompt_copied_fmt": {
		"en": "Copied repair prompt (%d characters).",
		"ru": "Промпт исправления скопирован (%d симв.)."
	},
	"script_copy_prompt_btn": {
		"en": "Copy Scene Prompt",
		"ru": "Копировать промпт сцены"
	},
	"script_copy_prompt_tip": {
		"en": "Copy the assembled Fountain screenplay prompt to clipboard for external web chat",
		"ru": "Скопировать собранный промпт сценария Fountain в буфер обмена для внешнего чата"
	},
	"script_copy_edited_prompt_btn": {
		"en": "Copy Edited Prompt",
		"ru": "Копировать изменённый промпт"
	},
	"script_copy_edited_prompt_tip": {
		"en": "Copy the edited prompt preview to clipboard for external web chat",
		"ru": "Скопировать отредактированный промпт в буфер обмена для внешнего чата"
	},
	"status_offline_start_writing_hint": {
		"en": "Offline Mode: click 'Copy Prompt' to paste into external web chat, or configure AI in AI Settings.",
		"ru": "Автономный режим: нажмите «Копировать промпт» для внешнего чата или настройте ИИ в Настройках ИИ."
	},
	"start_writing_offline_tip": {
		"en": "AI is disabled in Offline Mode — use Copy Prompt or open AI Settings",
		"ru": "ИИ отключён в автономном режиме — используйте «Копировать промпт» или откройте Настройки ИИ"
	},
	"status_pill_no_model": {"en": "No Model", "ru": "Нет модели"},
	"status_pill_no_key": {"en": "No Key", "ru": "Нет ключа"},
	"status_pill_setup": {"en": "Setup", "ru": "Настройка"},
	"status_pill_streaming": {"en": "AI: Writing...", "ru": "ИИ: Генерация..."},
	"provider_short_ollama": {"en": "Ollama", "ru": "Ollama"},
	"provider_short_gemini": {"en": "Gemini", "ru": "Gemini"},
	"provider_short_claude": {"en": "Claude", "ru": "Claude"},
	"provider_short_openai": {"en": "OpenAI", "ru": "OpenAI"},
	"provider_short_custom": {"en": "Custom", "ru": "Свой API"},
	"err_api_key_empty": {
		"en": "API key is empty.",
		"ru": "API-ключ не задан."
	},
	"err_base_url_invalid": {
		"en": "Base URL is invalid or empty.",
		"ru": "Базовый URL не задан или некорректен."
	},
	"err_gemini_key_missing": {
		"en": "Google AI Studio API key is empty. Set it in AI Settings.",
		"ru": "API-ключ Google AI Studio не задан. Укажите его в Настройках ИИ."
	},
	"err_claude_key_missing": {
		"en": "Anthropic Claude API key is empty. Set it in AI Settings.",
		"ru": "API-ключ Anthropic Claude не задан. Укажите его в Настройках ИИ."
	},
	"err_provider_key_missing_fmt": {
		"en": "%s API key is empty. Set it in AI Settings.",
		"ru": "API-ключ %s не задан. Укажите его в Настройках ИИ."
	},
	"err_provider_url_invalid_fmt": {
		"en": "%s base URL is invalid or empty.",
		"ru": "Базовый URL %s не задан или некорректен."
	},
	"err_provider_model_empty_fmt": {
		"en": "%s model ID is empty. Set it in AI Settings.",
		"ru": "ID модели %s не задан. Укажите его в Настройках ИИ."
	},
	"err_ollama_connect_init": {
		"en": "Failed to connect to local Ollama. Start Ollama or switch provider in AI Settings.",
		"ru": "Не удалось подключиться к Ollama. Запустите Ollama или смените провайдер в Настройках."
	},
	"err_ollama_unreachable": {
		"en": "Could not reach Ollama (127.0.0.1:11434). Start Ollama or open AI Settings.",
		"ru": "Ollama (127.0.0.1:11434) недоступна. Запустите Ollama или откройте Настройки ИИ."
	},
	"err_ollama_dispatch": {
		"en": "Failed to send request to Ollama.",
		"ru": "Не удалось отправить запрос в Ollama."
	},
	"err_ollama_closed": {
		"en": "Ollama connection closed unexpectedly.",
		"ru": "Соединение с Ollama неожиданно закрылось."
	},
	"err_ollama_http": {
		"en": "Ollama HTTP connection error.",
		"ru": "Ошибка HTTP-соединения с Ollama."
	},
	"err_ollama_daemon_unreachable": {
		"en": "Ollama daemon unreachable",
		"ru": "Демон Ollama недоступен"
	},
	"err_gemini_connect": {
		"en": "Could not connect to Google AI Studio.",
		"ru": "Не удалось подключиться к Google AI Studio."
	},
	"err_claude_connect": {
		"en": "Could not connect to Anthropic Claude.",
		"ru": "Не удалось подключиться к Anthropic Claude."
	},
	"err_provider_connect_fmt": {
		"en": "Could not connect to %s.",
		"ru": "Не удалось подключиться к %s."
	},
	"ui_scale_lbl": {
		"en": "UI Scale:",
		"ru": "Масштаб интерфейса:"
	},
	"editor_font_size_lbl": {
		"en": "Script Editor Font Size:",
		"ru": "Шрифт редактора сценария:"
	},
	"entity_registry_hdr": {
		"en": "Entity Registry",
		"ru": "Реестр сущностей"
	},
	"entity_add_btn": {
		"en": "+ Add Entity",
		"ru": "+ Сущность"
	},
	"entity_seed_prose_btn": {
		"en": "Seed from Prose",
		"ru": "Из текста библии"
	},
	"entity_seed_done_fmt": {
		"en": "Seeded %d entities from Game Bible prose.",
		"ru": "Импортировано сущностей из текста: %d."
	},
	"entity_seed_none": {
		"en": "No new entities found in Game Bible prose.",
		"ru": "Новых сущностей в тексте библии не найдено."
	},
	"entity_search_ph": {
		"en": "Filter entities by name, slug, or alias...",
		"ru": "Фильтр по имени, слагу или псевдониму..."
	},
	"entity_empty_hint": {
		"en": "No registered entities yet. Add one or seed from Game Bible prose.",
		"ru": "Сущностей пока нет. Добавьте вручную или импортируйте из текста библии."
	},
	"entity_type_all": {
		"en": "All Types",
		"ru": "Все типы"
	},
	"entity_type_character": {
		"en": "Character",
		"ru": "Персонаж"
	},
	"entity_type_location": {
		"en": "Location",
		"ru": "Локация"
	},
	"entity_type_item": {
		"en": "Item",
		"ru": "Предмет"
	},
	"entity_type_enemy": {
		"en": "Enemy",
		"ru": "Враг"
	},
	"entity_dialog_add_title": {
		"en": "Add Entity",
		"ru": "Новая сущность"
	},
	"entity_dialog_edit_title": {
		"en": "Edit Entity",
		"ru": "Редактировать сущность"
	},
	"entity_type_lbl": {
		"en": "Type:",
		"ru": "Тип:"
	},
	"entity_name_lbl": {
		"en": "Display Name:",
		"ru": "Имя / название:"
	},
	"entity_name_ph": {
		"en": "e.g. Josephine K",
		"ru": "напр. Джозефина К"
	},
	"entity_slug_lbl": {
		"en": "Unique Slug:",
		"ru": "Уникальный слаг:"
	},
	"entity_slug_ph": {
		"en": "lowercase_alphanumeric_slug",
		"ru": "slug_latinitsei_i_podcherkivaniem"
	},
	"entity_aliases_lbl": {
		"en": "Aliases (comma-separated):",
		"ru": "Псевдонимы (через запятую):"
	},
	"entity_aliases_ph": {
		"en": "e.g. Jo, Detective K",
		"ru": "напр. Джо, Детектив К"
	},
	"entity_summary_lbl": {
		"en": "Short Summary:",
		"ru": "Краткое описание:"
	},
	"entity_summary_ph": {
		"en": "Role, traits, or gameplay purpose...",
		"ru": "Роль, черты или геймплейная функция..."
	},
	"entity_err_name_empty": {
		"en": "Display name is required.",
		"ru": "Укажите отображаемое имя."
	},
	"entity_err_slug_invalid": {
		"en": "Slug must use lowercase letters, numbers, and underscores only.",
		"ru": "Слаг может содержать только строчные латинские буквы, цифры и _."
	},
	"entity_err_slug_dup": {
		"en": "This slug is already used by another entity.",
		"ru": "Этот слаг уже используется другой сущностью."
	},
	"entity_delete_title": {
		"en": "Delete Entity",
		"ru": "Удалить сущность"
	},
	"entity_delete_confirm": {
		"en": "Delete entity '%s'?",
		"ru": "Удалить сущность «%s»?"
	},
	"entity_delete_referenced_fmt": {
		"en": "Entity '%s' is referenced by %d beat(s):\n%s\n\nDelete anyway?",
		"ru": "Сущность «%s» используется в битах (%d):\n%s\n\nВсё равно удалить?"
	},
	"entity_delete_cleanup_chk": {
		"en": "Remove references from affected beats",
		"ru": "Удалить ссылки из затронутых битов"
	},
	"entity_tags_lbl": {
		"en": "Tagged Entities:",
		"ru": "Теги сущностей:"
	},
	"entity_picker_ph": {
		"en": "Search entity by name, slug, or type...",
		"ru": "Поиск сущности по имени, слагу или типу..."
	},
	"entity_browse_btn": {
		"en": "Browse Entities",
		"ru": "Список сущностей"
	},
	"entity_missing_chip_fmt": {
		"en": "Missing (%s)",
		"ru": "Удалено (%s)"
	},
	"outgoing_links_hdr_fmt": {
		"en": "Outgoing Links (%d)",
		"ru": "Исходящие переходы (%d)"
	},
	"outgoing_links_add_btn": {
		"en": "+ Add Link",
		"ru": "+ Добавить переход"
	},
	"outgoing_links_filter_ph": {
		"en": "Filter target beats by chapter, SEQ, or title...",
		"ru": "Фильтр целевых битов по главе, SEQ или названию..."
	},
	"outgoing_links_label_ph": {
		"en": "Choice label (optional)...",
		"ru": "Текст выбора (необяз.)..."
	},
	"outgoing_links_cond_ph": {
		"en": "Condition (optional, e.g. has_key)...",
		"ru": "Условие (необяз., напр. has_key)..."
	},
	"outgoing_links_empty_hint": {
		"en": "Linear flow (falls through to next beat). Click + Add Link to branch.",
		"ru": "Линейный переход к следующему биту. Нажмите «+ Добавить переход» для ветвления."
	},
	"outgoing_links_missing_fmt": {
		"en": "Missing target (%s)",
		"ru": "Цель не найдена (%s)"
	},
	"outgoing_links_no_targets": {
		"en": "(No filled beats available)",
		"ru": "(Нет заполненных битов)"
	},
	"outgoing_links_target_fmt": {
		"en": "Ch %d · %s",
		"ru": "Гл. %d · %s"
	},
	"outgoing_links_up_tip": {
		"en": "Move link up",
		"ru": "Поднять переход выше"
	},
	"outgoing_links_down_tip": {
		"en": "Move link down",
		"ru": "Опустить переход ниже"
	},
	"outgoing_links_remove_tip": {
		"en": "Remove link",
		"ru": "Удалить переход"
	},
	"outgoing_links_badge_tip_fmt": {
		"en": "%d explicit outgoing link(s)",
		"ru": "Явных исходящих переходов: %d"
	},
	"script_validate_ok": {
		"en": "Validation passed: 0 issues.",
		"ru": "Проверка пройдена: 0 проблем."
	},
	"script_validate_issues_fmt": {
		"en": "Validation found %d issue(s).",
		"ru": "Найдено проблем: %d."
	},
	"propp_archetypes_hdr": {
		"en": "Propp 7 Character Archetypes (Shared Game Bible)",
		"ru": "7 архетипов персонажей Проппа (Библия игры)"
	},
	"propp_archetype_ph": {
		"en": "Character / faction name...",
		"ru": "Имя персонажа / фракции..."
	},
	"propp_role_hero": {"en": "Hero:", "ru": "Герой:"},
	"propp_role_villain": {"en": "Villain:", "ru": "Вредитель:"},
	"propp_role_donor": {"en": "Donor:", "ru": "Даритель:"},
	"propp_role_helper": {"en": "Helper:", "ru": "Помощник:"},
	"propp_role_princess": {"en": "Princess / Goal:", "ru": "Царевна / Цель:"},
	"propp_role_dispatcher": {"en": "Dispatcher:", "ru": "Отправитель:"},
	"propp_role_false_hero": {"en": "False Hero:", "ru": "Ложный герой:"},
	"propp_formula_summary_fmt": {
		"en": "Active Propp Formula (%d moves, %d functions): %s",
		"ru": "Активная формула Проппа (ходов: %d, функций: %d): %s"
	},
	"propp_formula_empty_hint": {
		"en": "No Propp formula attached to this chapter yet (send one from Propp Lab).",
		"ru": "К этой главе ещё не привязана формула Проппа (отправьте из Лаборатории Проппа)."
	},
	"seq_err_empty": {
		"en": "SEQ code cannot be empty.",
		"ru": "Код SEQ не может быть пустым."
	},
	"seq_err_format": {
		"en": "Invalid SEQ code. Use digits with optional A-Z suffix (e.g. 0100, 0100A).",
		"ru": "Неверный код SEQ. Используйте цифры и опц. букву A-Z (напр. 0100, 0100A)."
	},
	"seq_err_duplicate": {
		"en": "Duplicate SEQ code in this chapter.",
		"ru": "Дублирующийся код SEQ в этой главе."
	},
	"seq_drift_notice": {
		"en": "Notice: SEQ codes are out of order. Use Renumber SEQ to restore order.",
		"ru": "Внимание: коды SEQ не по порядку. Нажмите «Перенумеровать SEQ»."
	},
	"script_renumber_chapter_btn": {
		"en": "This Chapter",
		"ru": "Текущая глава"
	},
	"script_renumber_all_btn": {
		"en": "All Chapters",
		"ru": "Все главы"
	},
	"script_renumbered_chapter": {
		"en": "Renumbered chapter SEQ codes.",
		"ru": "Коды SEQ главы перенумерованы."
	},
	"script_renumbered_all": {
		"en": "Renumbered SEQ codes for all chapters.",
		"ru": "Коды SEQ перенумерованы для всех глав."
	},
	"craft_lens_lbl": {
		"en": "Craft Lens:",
		"ru": "Линза ремесла:"
	},
	"craft_lens_tooltip": {
		"en": "Inject 3-5 concise Russian Formalist or Shklovsky screenwriting directives "
		+ "into AI prompts.",
		"ru": "Добавить 3–5 кратких принципов русского формализма или Шкловского в системный промпт."
	},
	"rich_beat_examples_check": {
		"en": "Rich Beat Examples",
		"ru": "Примеры битов в промпте"
	},
	"rich_beat_examples_tooltip": {
		"en": "Append each beat's canonical atom, up to 2 localized examples, and 1 concise "
		+ "game reference from kgb_beats.json.",
		"ru": "Добавлять к каждому биту канонический атом, до 2 примеров и 1 референс из "
		+ "kgb_beats.json."
	},
	"apply_lens_to_studio_btn": {
		"en": "Apply Lens to Studio",
		"ru": "Применить линзу в студии"
	},
	"shklovsky_all_rules": {
		"en": "All Shklovsky Rules (Manual)",
		"ru": "Все правила Шкловского (учебник)"
	},
	"card_synopsis_lbl": {
		"en": "Card Synopsis:",
		"ru": "Синопсис карточки:"
	},
	"synopsis_ph": {
		"en": "Short beat synopsis (click to edit inline)...",
		"ru": "Краткий синопсис бита (клик для правки)..."
	},
	"inline_edit_tip": {
		"en": (
			"Click or press F2 / E to edit title or synopsis inline "
			+ "(Enter to save, Esc to cancel)"
		),
		"ru": (
			"Кликните или нажмите F2 / E для правки названия или синопсиса "
			+ "(Enter — сохранить, Esc — отмена)"
		)
	},
	"color_tag_lbl": {"en": "Color Tag:", "ru": "Цветовая метка:"},
	"color_tag_tip": {"en": "Assign color tag", "ru": "Назначить цвет"},
	"color_filter_all": {"en": "All Colors", "ru": "Все цвета"},
	"color_tag_none": {"en": "No Color", "ru": "Без цвета"},
	"color_tag_red": {"en": "Red", "ru": "Красный"},
	"color_tag_amber": {"en": "Amber", "ru": "Янтарный"},
	"color_tag_green": {"en": "Green", "ru": "Зелёный"},
	"color_tag_blue": {"en": "Blue", "ru": "Синий"},
	"color_tag_purple": {"en": "Purple", "ru": "Фиолетовый"},
	"color_tag_teal": {"en": "Teal", "ru": "Бирюзовый"},
	"matrix_search_ph": {
		"en": "Filter beats by title, synopsis, tag...",
		"ru": "Фильтр по названию, синопсису, тегу..."
	},
	"bulk_send_bank_btn": {
		"en": "Send to Bank",
		"ru": "В банк"
	},
	"bulk_send_bank_tip": {
		"en": "Move selected beat cards to the Beat Bank",
		"ru": "Перенести выбранные биты в банк"
	},
	"bulk_color_btn": {
		"en": "Tag Color",
		"ru": "Цвет"
	},
	"bulk_color_tip": {
		"en": "Apply color tag to all selected beat cards",
		"ru": "Назначить цвет всем выбранным карточкам"
	},
	"collapse_act_tip": {
		"en": "Click to collapse or expand this Act column",
		"ru": "Нажмите, чтобы свернуть или развернуть столбец акта"
	},
	"shrink_guard_title": {
		"en": "Beats Outside New Grid Bounds",
		"ru": "Биты вне новых границ таблицы"
	},
	"shrink_guard_msg_fmt": {
		"en": "%d filled beat(s) would fall outside the new grid bounds. "
		+ "Move them to the Beat Bank and resize?",
		"ru": "Заполненные биты (%d шт.) выйдут за пределы новой таблицы. "
		+ "Перенести их в банк битов и изменить размер?"
	},
	"shrink_guard_confirm_btn": {
		"en": "Move to Beat Bank",
		"ru": "Перенести в банк"
	},
	"cancel_btn": {"en": "Cancel", "ru": "Отмена"},
	"claude_max_tokens_lbl": {
		"en": "Max Output Tokens:",
		"ru": "Макс. токенов вывода:"
	},
	"gen_params_hdr": {
		"en": "Generation Parameters (All Providers)",
		"ru": "Параметры генерации (все провайдеры)"
	},
	"gen_max_output_tokens_lbl": {
		"en": "Max Output Tokens:",
		"ru": "Макс. токенов вывода:"
	},
	"gen_max_output_tokens_tip": {
		"en": "Maximum output tokens requested per generation (256-65536). Mapped to num_predict (Ollama), maxOutputTokens (Gemini), max_tokens (Claude/OpenAI), and max_completion_tokens (OpenAI reasoning).",
		"ru": "Максимум токенов вывода за генерацию (256-65536). Передаётся как num_predict (Ollama), maxOutputTokens (Gemini), max_tokens (Claude/OpenAI) и max_completion_tokens (reasoning-модели OpenAI)."
	},
	"gen_custom_temp_cb": {
		"en": "Custom Temperature",
		"ru": "Своя температура"
	},
	"gen_custom_temp_tip": {
		"en": "When unchecked, each workflow uses its built-in default (0.70 Beat Pitch, 0.75 Story, 0.72 Screenplay). OpenAI reasoning models ignore temperature; Claude caps it at 1.0.",
		"ru": "Если выключено, используются стандартные значения (0.70 питч бита, 0.75 история, 0.72 сценарий). Reasoning-модели OpenAI игнорируют температуру; Claude ограничивает её до 1.0."
	},
	"gen_temp_lbl": {
		"en": "Temperature:",
		"ru": "Температура:"
	},
	"gen_reset_defaults_btn": {
		"en": "Reset Defaults",
		"ru": "Сбросить по умолч."
	},
	"ollama_num_ctx_lbl": {
		"en": "Context Window (num_ctx):",
		"ru": "Контекстное окно (num_ctx):"
	},
	"ollama_num_ctx_tip": {
		"en": "Ollama context window in tokens (2048-131072). Raise to 16384 or 32768 for long Stage 3 prompts and reasoning models.",
		"ru": "Контекстное окно Ollama в токенах (2048-131072). Увеличьте до 16384 или 32768 для длинных промптов 3-го этапа и reasoning-моделей."
	},
	"ollama_ctx_custom_opt": {
		"en": "Custom",
		"ru": "Своё значение"
	},
	"status_gen_truncated_fmt": {
		"en": "Warning: Output truncated at %d-token limit (%s). Raise Max Output Tokens in AI Settings.",
		"ru": "Предупреждение: Вывод обрезан по лимиту %d токенов (%s). Увеличьте «Макс. токенов вывода» в Настройках ИИ."
	},
	"val_treatment_hdr": {
		"en": "Structural Diagnostics",
		"ru": "Структурная диагностика"
	},
	"val_fountain_hdr": {
		"en": "Fountain Lint",
		"ru": "Проверка Fountain"
	},
	"val_status_idle": {
		"en": "Not validated yet",
		"ru": "Ещё не проверено"
	},
	"val_status_clean": {
		"en": "Clean",
		"ru": "Без замечаний"
	},
	"val_status_issues_fmt": {
		"en": "%d issue(s)",
		"ru": "Замечаний: %d"
	},
	"val_sev_error": {
		"en": "ERROR",
		"ru": "ОШИБКА"
	},
	"val_sev_warning": {
		"en": "WARN",
		"ru": "ПРЕДУПР."
	},
	"val_sev_info": {
		"en": "INFO",
		"ru": "ИНФО"
	},
	"val_strip_fences_btn": {
		"en": "Strip Fences",
		"ru": "Убрать ```"
	},
	"val_stripped_fences_msg": {
		"en": "Stripped markdown code fences.",
		"ru": "Markdown-ограждения удалены."
	},
	"val_fix_ai_btn": {
		"en": "Fix with AI",
		"ru": "Исправить ИИ"
	},
	"val_fix_ai_tip": {
		"en": "Run one targeted AI repair pass for the reported issues",
		"ru": "Запустить один точечный проход исправления ИИ по замечаниям"
	},
	"val_copy_repair_prompt_btn": {
		"en": "Copy Repair Prompt",
		"ru": "Копировать промпт правки"
	},
	"val_copy_repair_prompt_tip": {
		"en": "Copy a targeted repair prompt for the reported issues to clipboard for external chat",
		"ru": "Скопировать точечный промпт исправления по замечаниям в буфер обмена для внешнего чата"
	},
	"val_repairing_status": {
		"en": "AI repairing reported issues...",
		"ru": "ИИ исправляет найденные замечания..."
	},
	"val_repair_too_long_fmt": {
		"en": (
			"Draft is too long for safe single-pass AI repair (%d / %d chars). "
			+ "Raise context size in AI Settings or shorten the draft."
		),
		"ru": (
			"Черновик слишком длинный для безопасного исправления ИИ за один проход "
			+ "(%d / %d симв.). Увеличьте размер контекста в Настройках ИИ или сократите текст."
		)
	},
	"val_issue_missing_cards_fmt": {
		"en": "Missing planned deck cards: %s",
		"ru": "Не упомянуты запланированные карточки: %s"
	},
	"val_issue_missing_propp_moves_fmt": {
		"en": "Missing Propp formula functions (%d/%d covered): %s",
		"ru": "Пропущены функции формулы Проппа (покрыто %d/%d): %s"
	},
	"val_issue_missing_propp_arch_fmt": {
		"en": "Unmentioned bound Propp archetypes: %s",
		"ru": "Не упомянуты привязанные архетипы Проппа: %s"
	},
	"val_issue_craft_lens_fmt": {
		"en": "Craft lens (%s) anti-abstraction check: %s",
		"ru": "Линза ремесла (%s) — абстракции вместо действия: %s"
	},
	"val_issue_craft_lens_visual_fmt": {
		"en": "Craft lens (%s) visual action vs. dialogue check: %s",
		"ru": "Линза ремесла (%s) — баланс зримого действия и диалога: %s"
	},
	"val_issue_craft_lens_causality_fmt": {
		"en": "Craft lens (%s) causality check: %s",
		"ru": "Линза ремесла (%s) — проверка причинности (НО / ПОЭТОМУ): %s"
	},
	"val_issue_craft_lens_obstacle_fmt": {
		"en": "Craft lens (%s) intention & obstacle check: %s",
		"ru": "Линза ремесла (%s) — намерение и препятствие: %s"
	},
	"val_issue_craft_lens_hooks_fmt": {
		"en": "Craft lens (%s) tension & forward hook check: %s",
		"ru": "Линза ремесла (%s) — напряжение, конфликт и крючок: %s"
	},
	"stranger_things_all_lessons": {
		"en": "All Lessons (Full Corpus)",
		"ru": "Все уроки (весь корпус)"
	},
	"val_issue_missing_entities_fmt": {
		"en": "Missing tagged entities (%d): %s",
		"ru": "Не упомянуты отмеченные сущности (%d): %s"
	},
	"val_issue_unregistered_cues_fmt": {
		"en": "Strict Lore: unregistered character cue(s) (%d): %s",
		"ru": "Строгий лор: незарегистрированные реплики (%d): %s"
	},
	"val_treatment_summary_fmt": {
		"en": "Beats: %d/%d  |  BUT: %d  |  THEREFORE: %d  |  Clichés: %d",
		"ru": "Биты: %d/%d  |  НО: %d  |  ПОЭТОМУ: %d  |  Клише: %d"
	},
	"val_fountain_summary_fmt": {
		"en": "Heading: %s  |  Fences: %s  |  Clichés: %d",
		"ru": "Заголовок: %s  |  Ограждения ```: %s  |  Клише: %d"
	},
	"val_yes": {
		"en": "Yes",
		"ru": "Да"
	},
	"val_no": {
		"en": "No",
		"ru": "Нет"
	},
	"val_ok": {
		"en": "OK",
		"ru": "ОК"
	},
	"val_missing": {
		"en": "Missing",
		"ru": "Нет"
	},
	"val_issue_empty_treatment": {
		"en": "Treatment output is empty.",
		"ru": "Текст тритмента пуст."
	},
	"val_issue_missing_beats_fmt": {
		"en": "Missing planned beat references: %s",
		"ru": "Не упомянуты запланированные биты: %s"
	},
	"val_issue_low_causality_fmt": {
		"en": "Weak IF -> BUT -> THEREFORE causality (BUT: %d, THEREFORE: %d).",
		"ru": "Слабая причинность IF -> НО -> ПОЭТОМУ (НО: %d, ПОЭТОМУ: %d)."
	},
	"val_issue_and_then_fmt": {
		"en": "Found %d weak 'and then' connector(s). Replace with BUT / THEREFORE.",
		"ru": "Найдено слабых связок «а потом / и затем»: %d. Замените на НО / ПОЭТОМУ."
	},
	"val_issue_cliches_fmt": {
		"en": "Anti-slop clichés detected (%d): %s",
		"ru": "Обнаружены клише (%d): %s"
	},
	"val_issue_framework_fmt": {
		"en": "Missing macro-framework (%s) terms: %s",
		"ru": "Не хватает терминов макроструктуры (%s): %s"
	},
	"val_issue_unaddressed_branches_fmt": {
		"en": "Unaddressed outgoing branch choice(s): %s",
		"ru": "Не упомянуты исходящие ветки выбора: %s"
	},
	"val_issue_empty_fountain": {
		"en": "Scene draft is empty.",
		"ru": "Черновик сцены пуст."
	},
	"val_issue_code_fences_fmt": {
		"en": "Markdown code fences detected (%d). Click 'Strip Fences' to clean.",
		"ru": "Найдены markdown-ограждения ``` (%d). Нажмите «Убрать ```»."
	},
	"val_issue_missing_heading": {
		"en": "Missing INT. / EXT. scene heading.",
		"ru": "Отсутствует заголовок сцены INT. / EXT."
	},
	"val_issue_unclosed_paren_fmt": {
		"en": "Unclosed parenthetical on line(s): %s",
		"ru": "Незакрытая ремарка в строке(ах): %s"
	},
	"val_issue_think_blocks_fmt": {
		"en": "Leaked model reasoning (<think>) block(s) detected (%d) and excluded from scoring.",
		"ru": "Обнаружены фрагменты размышлений модели (<think>): %d (исключены из проверки)."
	},
	"val_all_checks_passed": {
		"en": "All structural checks passed.",
		"ru": "Все структурные проверки пройдены."
	},
	"pacing_bar_title": {
		"en": "Project Pacing",
		"ru": "Темп проекта"
	},
	"pacing_total_beats_fmt": {
		"en": "Beats: %d",
		"ru": "Битов: %d"
	},
	"pacing_unique_beats_fmt": {
		"en": "Unique: %d / 55",
		"ru": "Уникальных: %d / 55"
	},
	"pacing_unique_beats_ratio_fmt": {
		"en": "Unique: %d / %d",
		"ru": "Уникальных: %d / %d"
	},
	"pacing_unique_beats_plain_fmt": {
		"en": "Unique: %d",
		"ru": "Уникальных: %d"
	},
	"pacing_deck_kgb": {
		"en": "KGB 55 Deck",
		"ru": "Колода КГБ 55"
	},
	"pacing_deck_propp": {
		"en": "Propp 31 Deck",
		"ru": "Колода Проппа 31"
	},
	"pacing_deck_campbell": {
		"en": "Campbell 12 Deck",
		"ru": "Колода Кэмпбелла 12"
	},
	"pacing_deck_harmon": {
		"en": "Harmon Story Circle (8)",
		"ru": "Круг историй Хармона (8)"
	},
	"pacing_deck_borges": {
		"en": "Borges 4 Cycles",
		"ru": "4 цикла Борхеса"
	},
	"pacing_deck_booker": {
		"en": "Booker 7 Plots",
		"ru": "7 сюжетов Букера"
	},
	"pacing_deck_vonnegut": {
		"en": "Vonnegut 8 Shapes",
		"ru": "8 форм Воннегута"
	},
	"pacing_deck_polti": {
		"en": "Polti 36 Situations",
		"ru": "36 ситуаций Польти"
	},
	"pacing_deck_aristotle": {
		"en": "Aristotle 6 Elements",
		"ru": "6 элементов Аристотеля"
	},
	"pacing_deck_save_the_cat": {
		"en": "Save the Cat 15 Beats",
		"ru": "Спасите котика (15 битов)"
	},
	"pacing_deck_act_structures": {
		"en": "Act Structures (3)",
		"ru": "Актные структуры (3)"
	},
	"pacing_deck_custom": {
		"en": "Custom Deck",
		"ru": "Своя колода"
	},
	"pacing_deck_mixed": {
		"en": "Mixed Decks",
		"ru": "Смешанные колоды"
	},
	"pacing_branching_title": {
		"en": "Branching:",
		"ru": "Ветвление:"
	},
	"pacing_branch_links_fmt": {
		"en": "Links: %d",
		"ru": "Связей: %d"
	},
	"pacing_branch_beats_fmt": {
		"en": "Branches: %d",
		"ru": "Развилок: %d"
	},
	"pacing_branch_max_fanout_fmt": {
		"en": "Max fan-out: %d",
		"ru": "Макс. ветвлений: %d"
	},
	"pacing_branch_dangling_fmt": {
		"en": "Dangling: %d",
		"ru": "Битых: %d"
	},
	"pacing_branch_unreachable_fmt": {
		"en": "Unreachable: %d",
		"ru": "Недостижимых: %d"
	},
	"pacing_branch_dead_ends_fmt": {
		"en": "Dead ends: %d",
		"ru": "Тупиков: %d"
	},
	"pacing_act_item_fmt": {
		"en": "A%d: %d",
		"ru": "А%d: %d"
	},
	"pacing_scripted_fmt": {
		"en": "Scripted: %d/%d (%d%%)",
		"ru": "Сценарий: %d/%d (%d%%)"
	},
	"pacing_empty_hint": {
		"en": "Place beats in the matrix to see beat frequency bars.",
		"ru": "Добавьте биты в матрицу, чтобы увидеть распределение."
	},
	"script_editor_ph": {
		"en": "Write Fountain screenplay here... (Tab / Shift+Tab cycles format, {mod}+S saves)",
		"ru": "Пишите сценарий Fountain... (Tab / Shift+Tab меняет формат, {mod}+S сохраняет)"
	},
	"script_saved_editor_hint": {
		"en": "Saved. {mod}+Z undoes local text edits here; leave editor for project undo.",
		"ru": "Сохранено. {mod}+Z отменяет текст в поле; вне поля — отмена истории проекта."
	},
	"script_saved_clean": {
		"en": "All changes saved.",
		"ru": "Все изменения сохранены."
	},
	"script_font_size_fmt": {
		"en": "Editor font size: %dpx",
		"ru": "Размер шрифта редактора: %dpx"
	},
	"settings_saved_msg": {
		"en": "Settings saved.",
		"ru": "Настройки сохранены."
	},
	"shortcuts_btn": {
		"en": "?",
		"ru": "?"
	},
	"shortcuts_btn_tip": {
		"en": "Keyboard Shortcuts (F1 / {mod}+/)",
		"ru": "Горячие клавиши (F1 / {mod}+/)"
	},
	"shortcuts_dialog_title": {
		"en": "Keyboard Shortcuts",
		"ru": "Горячие клавиши"
	},
	"shortcuts_filter_placeholder": {
		"en": "Filter shortcuts...",
		"ru": "Фильтр горячих клавиш..."
	},
	"shortcuts_no_matches": {
		"en": "No matching shortcuts.",
		"ru": "Подходящих горячих клавиш не найдено."
	},
	"shortcuts_grp_global": {
		"en": "Global Workspace",
		"ru": "Общие команды"
	},
	"shortcuts_grp_screenplay": {
		"en": "Screenplay Editor",
		"ru": "Редактор сценария"
	},
	"shortcuts_grp_beat_studio": {
		"en": "Beat Studio",
		"ru": "Студия битов"
	},
	"shortcuts_grp_ref_board": {
		"en": "Reference Board",
		"ru": "Доска референсов"
	},
	"shortcuts_grp_beat_timeline": {
		"en": "Beat Timeline",
		"ru": "Таймлайн битов"
	},
	"sc_save": {
		"en": "Save pending changes in active tab",
		"ru": "Сохранить изменения на активной вкладке"
	},
	"sc_find": {
		"en": "Focus search bar in active tab",
		"ru": "Перейти в строку поиска вкладки"
	},
	"sc_undo": {
		"en": "Undo project change (outside text fields)",
		"ru": "Отменить изменение проекта (вне текстовых полей)"
	},
	"sc_redo": {
		"en": "Redo project change (outside text fields)",
		"ru": "Повторить изменение проекта (вне текстовых полей)"
	},
	"sc_undo_in_text": {
		"en": "Undo project change (inside text fields)",
		"ru": "Отменить изменение проекта (в текстовых полях)"
	},
	"sc_redo_in_text": {
		"en": "Redo project change (inside text fields)",
		"ru": "Повторить изменение проекта (в текстовых полях)"
	},
	"sc_new_item": {
		"en": "Create new item in active tab",
		"ru": "Создать новый элемент на вкладке"
	},
	"sc_export": {
		"en": "Export from active tab",
		"ru": "Экспорт с активной вкладки"
	},
	"sc_switch_tabs": {
		"en": "Jump directly to workspace tab 1-9",
		"ru": "Переключиться на вкладку 1-9"
	},
	"sc_cycle_tabs": {
		"en": "Switch to next / previous workspace tab",
		"ru": "Следующая / предыдущая вкладка"
	},
	"sc_toggle_split_view": {
		"en": "Toggle Beat Studio & Script split view",
		"ru": "Переключить раздельный вид Студии и Сценария"
	},
	"sc_global_zoom": {
		"en": "Zoom in / zoom out / reset global UI scale",
		"ru": "Увеличить / уменьшить / сбросить масштаб интерфейса"
	},
	"split_view_btn": {
		"en": "Split",
		"ru": "Сплит"
	},
	"split_view_btn_tip": {
		"en": "Toggle Beat Studio + Script Split View ({mod}+\\)",
		"ru": "Переключить раздельный вид: Студия + Сценарий ({mod}+\\)"
	},
	"cell_script_btn": {
		"en": "Scr",
		"ru": "Сц"
	},
	"open_in_script_tip": {
		"en": "Open beat in Script editor",
		"ru": "Открыть бит в редакторе сценария"
	},
	"sc_cancel_clear": {
		"en": "Clear & exit search, clear selection, or stop AI",
		"ru": "Очистить поиск, снять выделение или остановить ИИ"
	},
	"sc_help": {
		"en": "Open keyboard shortcuts reference",
		"ru": "Открыть справочник горячих клавиш"
	},
	"sc_fountain_cycle": {
		"en": "Cycle Fountain line format forward / backward",
		"ru": "Переключить формат строки Fountain вперёд / назад"
	},
	"sc_fmt_scene": {
		"en": "Format line as Scene Heading (INT./EXT.)",
		"ru": "Формат строки: Заголовок сцены (INT./EXT.)"
	},
	"sc_fmt_action": {
		"en": "Format line as Action",
		"ru": "Формат строки: Действие"
	},
	"sc_fmt_character": {
		"en": "Format line as Character cue",
		"ru": "Формат строки: Персонаж"
	},
	"sc_fmt_paren": {
		"en": "Format line as Parenthetical",
		"ru": "Формат строки: Ремарка"
	},
	"sc_fmt_dialogue": {
		"en": "Format line as Dialogue",
		"ru": "Формат строки: Диалог"
	},
	"sc_fmt_transition": {
		"en": "Format line as Transition",
		"ru": "Формат строки: Переход"
	},
	"sc_fmt_note": {
		"en": "Insert inline [[Note]] marker",
		"ru": "Вставить заметку [[Note]]"
	},
	"sc_beat_nav": {
		"en": "Navigate to previous / next beat",
		"ru": "Перейти к предыдущему / следующему биту"
	},
	"sc_toggle_preview": {
		"en": "Show / hide live Fountain preview pane",
		"ru": "Показать / скрыть панель предпросмотра"
	},
	"sc_editor_zoom": {
		"en": "Increase / decrease / reset editor font size",
		"ru": "Увеличить / уменьшить / сбросить шрифт редактора"
	},
	"sc_autocomplete": {
		"en": "Trigger autocomplete suggestions",
		"ru": "Открыть автодополнение"
	},
	"sc_exit_editor_focus": {
		"en": "Move keyboard focus out of script editor",
		"ru": "Убрать фокус клавиатуры из редактора"
	},
	"sc_range_select": {
		"en": "Select range of beat cells",
		"ru": "Выделить диапазон ячеек битов"
	},
	"sc_toggle_select": {
		"en": "Toggle individual beat cell selection",
		"ru": "Переключить выделение ячейки бита"
	},
	"sc_duplicate_cell": {
		"en": "Duplicate selected or focused beat cell",
		"ru": "Дублировать выделенную ячейку бита"
	},
	"sc_delete_cell": {
		"en": "Clear or delete selected beat cell",
		"ru": "Очистить или удалить выделенную ячейку"
	},
	"sc_clear_sel_stop_ai": {
		"en": "Stop active AI stream or clear cell selection",
		"ru": "Остановить генерацию ИИ или снять выделение"
	},
	"sc_canvas_zoom": {
		"en": "Zoom in / zoom out / reset zoom to 100%",
		"ru": "Увеличить / уменьшить / сбросить масштаб до 100%"
	},
	"sc_duplicate_card": {
		"en": "Duplicate focused reference image card",
		"ru": "Дублировать выбранную карточку референса"
	},
	"sc_delete_card": {
		"en": "Delete focused reference image card",
		"ru": "Удалить выбранную карточку референса"
	},
	"sc_pan_canvas": {
		"en": "Pan reference canvas",
		"ru": "Перемещать холст референсов"
	},
	"sc_group_cards": {
		"en": "Group selected reference cards",
		"ru": "Сгруппировать выбранные карточки"
	},
	"sc_paste_card": {
		"en": "Paste image from clipboard onto canvas",
		"ru": "Вставить изображение из буфера обмена"
	},
	"sc_pan_canvas_keys": {
		"en": "Pan focused canvas (hold Shift for 3x step)",
		"ru": "Смещать холст в фокусе (с Shift в 3 раза быстрее)"
	},
	"sc_nudge_card": {
		"en": "Nudge focused reference card",
		"ru": "Сдвинуть выбранную карточку референса"
	},
	"sc_resize_card": {
		"en": "Resize focused reference card",
		"ru": "Изменить размер выбранной карточки"
	},
	"sc_open_card": {
		"en": "Open focused reference image externally",
		"ru": "Открыть выбранное изображение во внешнем приложении"
	},
	"sc_timeline_save": {
		"en": "Save beat timeline changes",
		"ru": "Сохранить изменения таймлайна битов"
	},
	"sc_timeline_add": {
		"en": "Add beat entry at playhead",
		"ru": "Добавить бит в позицию курсора"
	},
	"sc_timeline_export": {
		"en": "Export beat timeline to Markdown",
		"ru": "Экспортировать таймлайн битов в Markdown"
	},
	"sc_timeline_zoom": {
		"en": "Zoom in / zoom out / reset timeline zoom",
		"ru": "Увеличить / уменьшить / сбросить масштаб таймлайна"
	},
	"import_project_btn": {"en": "Import Project...", "ru": "Импорт проекта..."},
	"export_project_json_btn": {
		"en": "Export JSON",
		"ru": "Экспорт JSON"
	},
	"import_project_title": {
		"en": "Import Project JSON",
		"ru": "Импорт проекта JSON"
	},
	"export_project_json_title": {
		"en": "Export Project JSON",
		"ru": "Экспорт проекта JSON"
	},
	"export_gdd_title": {
		"en": "Export 1-Page GDD",
		"ru": "Экспорт 1-стр. GDD"
	},
	"status_exported_json": {
		"en": "Exported project JSON: %s",
		"ru": "Проект экспортирован в JSON: %s"
	},
	"status_imported_project": {
		"en": "Imported project: %s",
		"ru": "Импортирован проект: %s"
	},
	"status_import_project_err": {
		"en": "Failed to import project JSON (invalid or unreadable file).",
		"ru": "Не удалось импортировать проект JSON (неверный или нечитаемый файл)."
	},
	"status_export_failed": {
		"en": "Export failed (.%s)",
		"ru": "Ошибка экспорта (.%s)"
	},
	"script_export_dialog_title": {
		"en": "Export Screenplay",
		"ru": "Экспорт сценария"
	},
	"script_export_engine": {
		"en": "Export Engine",
		"ru": "Экспорт в движок"
	},
	"export_engine_btn": {
		"en": "Export Engine Data",
		"ru": "Экспорт для движка"
	},
	"status_exported_engine": {
		"en": "Exported engine data: %s",
		"ru": "Экспортированы данные движка: %s"
	},
	"status_exported_engine_bundle": {
		"en": "Exported: %s + %s",
		"ru": "Экспортировано: %s + %s"
	},
	"export_validation_title": {
		"en": "Export Validation Warnings",
		"ru": "Предупреждения перед экспортом"
	},
	"export_validation_intro": {
		"en": "Found %d warning(s) in the narrative graph. Review the issues below or proceed with export:",
		"ru": "Найдено предупреждений в графе повествования: %d. Проверьте список ниже или продолжите экспорт:"
	},
	"export_validation_proceed_btn": {
		"en": "Export Anyway",
		"ru": "Всё равно экспортировать"
	},
	"export_validation_cancel_btn": {
		"en": "Cancel",
		"ru": "Отмена"
	},
	"export_diag_dropped_links": {
		"en": "Dropped / missing links (%d)",
		"ru": "Отброшенные / отсутствующие переходы (%d)"
	},
	"export_diag_external_links": {
		"en": "Cross-chapter links exported as stubs (%d)",
		"ru": "Межглавные переходы (экспортируются как заглушки) (%d)"
	},
	"export_diag_ambiguous_links": {
		"en": "Ambiguous sequence links (%d)",
		"ru": "Неоднозначные переходы по SEQ (%d)"
	},
	"export_diag_dangling_entities": {
		"en": "Dangling entity IDs (%d)",
		"ru": "Отсутствующие ID сущностей (%d)"
	},
	"export_diag_unresolved_speakers": {
		"en": "Unresolved speaker cues (%d)",
		"ru": "Нераспознанные спикеры диалогов (%d)"
	},
	"export_diag_dead_end_beats": {
		"en": "Dead-end beats with failed links (%d)",
		"ru": "Тупиковые биты со сломанными переходами (%d)"
	},
	"export_diag_more_items": {
		"en": "... and %d more",
		"ru": "... и ещё %d"
	},
	"import_dialog_title": {
		"en": "Import Project (.kgb.zip, .fountain, .fdx, .md, .ink, .yarn, .twee, .json)",
		"ru": "Импорт проекта (.kgb.zip, .fountain, .fdx, .md, .ink, .yarn, .twee, .json)"
	},
	"import_preview_title": {"en": "Import Preview", "ru": "Предпросмотр импорта"},
	"import_confirm_btn": {"en": "Import & Open", "ru": "Импортировать и открыть"},
	"import_preview_summary_fmt": {
		"en": "Title: %s\nFormat: %s\nChapters: %d | Beats: %d | Media: %d",
		"ru": "Название: %s\nФормат: %s\nГлав: %d | Битов: %d | Медиа: %d"
	},
	"import_preview_narrative_meta_fmt": {
		"en": "Links: %d | Bible Entities: %d",
		"ru": "Связей: %d | Сущностей Библии: %d"
	},
	"import_preview_preserved_lines_fmt": {
		"en": "Note: %d unrecognized engine scripting line(s) preserved as Fountain notes.",
		"ru": "Примечание: %d строк(и) движкового скрипта сохранены как заметки Fountain."
	},
	"export_bundle_btn": {"en": "Export Bundle", "ru": "Экспорт архива"},
	"export_json_btn": {"en": "Export JSON", "ru": "Экспорт JSON"},
	"export_csv_btn": {"en": "Export CSV", "ru": "Экспорт CSV"},
	"status_exported_bundle": {
		"en": "Exported bundle: %s",
		"ru": "Архив экспортирован: %s"
	},
	"status_exported_bundle_skipped": {
		"en": "Exported bundle: %s (Warning: skipped %d external/invalid Ref Board item(s))",
		"ru": "Архив экспортирован: %s "
		+ "(Предупреждение: пропущено %d внешних/некорректных файлов Референсов)"
	},
	"status_exporting_bundle": {
		"en": "Exporting bundle...",
		"ru": "Экспорт архива..."
	},
	"status_exporting_pdf": {
		"en": "Exporting PDF...",
		"ru": "Экспорт PDF..."
	},
	"status_exporting_file": {
		"en": "Exporting .%s...",
		"ru": "Экспорт .%s..."
	},
	"status_importing_script": {
		"en": "Importing screenplay...",
		"ru": "Импорт сценария..."
	},
	"status_importing_bundle": {
		"en": "Importing project...",
		"ru": "Импорт проекта..."
	},
	"status_bundle_busy": {
		"en": "Another export/import is already in progress.",
		"ru": "Другой экспорт или импорт уже выполняется."
	},
	"status_duplicating_project": {
		"en": "Duplicating project...",
		"ru": "Дублирование проекта..."
	},
	"status_duplicated_project": {
		"en": "Duplicated project: %s",
		"ru": "Проект продублирован: %s"
	},
	"status_duplicate_failed": {
		"en": "Duplicate failed: %s",
		"ru": "Ошибка дублирования: %s"
	},
	"status_deleting_project": {
		"en": "Deleting project...",
		"ru": "Удаление проекта..."
	},
	"status_deleted_project": {
		"en": "Project deleted.",
		"ru": "Проект удалён."
	},
	"status_delete_failed": {
		"en": "Delete failed: %s",
		"ru": "Ошибка удаления: %s"
	},
	"status_project_busy": {
		"en": "An operation is already in progress for this project.",
		"ru": "Для этого проекта уже выполняется операция."
	},
	"status_exported_file": {
		"en": "Exported: %s",
		"ru": "Экспортировано: %s"
	},
	"status_import_ok": {
		"en": "Imported project: %s",
		"ru": "Проект импортирован: %s"
	},
	"status_import_failed": {
		"en": "Import failed: %s",
		"ru": "Ошибка импорта: %s"
	},
	"deck_kgb": {"en": "KGB 55 Beats", "ru": "КГБ 55 битов"},
	"deck_custom": {"en": "Custom Cards (70 Scenes)", "ru": "Свои карточки (70 сцен)"},
	"deck_campbell": {"en": "Campbell (12 Stages)", "ru": "Кэмпбелл (12 этапов)"},
	"deck_propp": {"en": "Propp (31 Functions)", "ru": "Пропп (31 функция)"},
	"deck_harmon": {"en": "Harmon (8-Step Circle)", "ru": "Хармон (Круг, 8 шагов)"},
	"deck_save_the_cat": {"en": "Save the Cat (15 Beats)", "ru": "Спасите котика (15 битов)"},
	"deck_act_structures": {"en": "Act Structures (3 Models)", "ru": "Акт. структуры (3 модели)"},
	"deck_booker": {"en": "Booker (7 Basic Plots)", "ru": "Букер (7 сюжетов)"},
	"deck_vonnegut": {"en": "Vonnegut (8 Shapes)", "ru": "Воннегут (8 кривых)"},
	"deck_polti": {"en": "Polti (36 Situations)", "ru": "Польти (36 ситуаций)"},
	"deck_aristotle": {"en": "Aristotle (6 Elements)", "ru": "Аристотель (6 элементов)"},
	"deck_borges": {"en": "Borges (4 Cycles)", "ru": "Борхес (4 цикла)"},
	"deck_tooltip": {
		"en": "Choose card deck source for Beat Bank & scene preset.",
		"ru": "Выберите источник карточек для банка и шаблона сцен."
	},
	"scene_target_tip": {
		"en": "Target scenes (1-200). Distributes slots evenly without erasing filled beats.",
		"ru": "Целевое число сцен (1-200). Делит ячейки по актам без удаления заполненных."
	},
	"scene_badge_fmt": {"en": "%d / %d scenes", "ru": "%d / %d сцен"},
	"custom_card_btn": {"en": "+ Custom Card", "ru": "+ Своя карточка"},
	"custom_card_dlg_title": {"en": "New Custom Index Card", "ru": "Новая своя карточка"},
	"custom_card_title_lbl": {"en": "Card Title:", "ru": "Заголовок карточки:"},
	"custom_card_title_ph": {
		"en": "e.g. Diner confession, corridor ambush...",
		"ru": "напр. Признание в кафе, засада..."
	},
	"custom_card_err_empty": {
		"en": "Enter a title or synopsis for the card.",
		"ru": "Введите заголовок или синопсис карточки."
	},
	"deck_hint_kgb": {
		"en": "Tip: Use + Custom Card anytime to mix freeform cards with KGB 55 beats.",
		"ru": "Совет: нажмите «+ Своя карточка», чтобы добавлять свободные карточки к битам КГБ."
	},
	"deck_hint_custom": {
		"en": "70-scene index cards (Lynch / Frank Daniel). Add custom cards anytime — no KGB IDs.",
		"ru": "Колода 70 карточек (Линч / Фрэнк Дэниел). Свободные карточки без обязательных ID КГБ."
	},
	"deck_hint_campbell": {
		"en": "Hero's Journey 12 stages. Use + Custom Card anytime alongside Campbell stages.",
		"ru": "12 этапов Пути Героя. Добавляйте «+ Своя карточка» рядом с этапами Кэмпбелла."
	},
	"deck_hint_propp": {
		"en": "Propp 31 functions. Use + Custom Card anytime alongside Propp functions.",
		"ru": "31 функция Проппа. Добавляйте «+ Своя карточка» рядом с функциями Проппа."
	},
	"deck_hint_harmon": {
		"en": "Dan Harmon's 8-step Story Circle. Use + Custom Card anytime alongside circle steps.",
		"ru": "Круг историй Дэна Хармона (8 шагов). Добавляйте «+ Своя карточка» рядом с шагами."
	},
	"deck_hint_save_the_cat": {
		"en": "Save the Cat 15-beat sheet. Use + Custom Card anytime alongside Snyder beats.",
		"ru": "15 битов «Спасите котика». Добавляйте «+ Своя карточка» рядом с битами Снайдера."
	},
	"deck_hint_act_structures": {
		"en": "3, 4, and 5-Act structural models. Use + Custom Card anytime alongside act cards.",
		"ru": "3-, 4- и 5-актные модели. Добавляйте «+ Своя карточка» рядом с актовыми картами."
	},
	"deck_hint_booker": {
		"en": "Christopher Booker's 7 Basic Plots. Use + Custom Card anytime alongside plot arcs.",
		"ru": "7 базовых сюжетов Букера. Добавляйте «+ Своя карточка» рядом с дугами сюжетов."
	},
	"deck_hint_vonnegut": {
		"en": "Kurt Vonnegut's 8 story shapes. Use + Custom Card anytime alongside shape cards.",
		"ru": "8 кривых историй Воннегута. Добавляйте «+ Своя карточка» рядом с кривыми."
	},
	"deck_hint_polti": {
		"en": "Georges Polti's 36 Dramatic Situations. Use + Custom Card anytime alongside situations.",
		"ru": "36 драматических ситуаций Польти. Добавляйте «+ Своя карточка» рядом с ситуациями."
	},
	"deck_hint_aristotle": {
		"en": "Aristotle's 6 Poetics elements. Use + Custom Card anytime alongside element cards.",
		"ru": "6 элементов «Поэтики» Аристотеля. Добавляйте «+ Своя карточка» рядом с элементами."
	},
	"deck_hint_borges": {
		"en": "Jorge Luis Borges's 4 eternal story cycles. Use + Custom Card anytime alongside cycles.",
		"ru": "4 вечных цикла Борхеса. Добавляйте «+ Своя карточка» рядом с циклами."
	},
	"custom_scene_fmt": {"en": "Scene %d", "ru": "Сцена %d"},
	"roll_deck_btn": {"en": "Generate Deck", "ru": "Сгенерировать"},
	"status_deck_preset_fmt": {
		"en": "Applied %d-scene layout (%d filled preserved).",
		"ru": "Применена сетка на %d сцен (сохранено заполненных: %d)."
	},
	"status_custom_card_added": {
		"en": "Added custom index card to Beat Bank.",
		"ru": "Своя карточка добавлена в банк битов."
	},
	"bible_characters_hdr": {"en": "Characters", "ru": "Персонажи"},
	"bible_items_hdr": {"en": "Items & Relics", "ru": "Предметы и артефакты"},
	"bible_enemies_hdr": {"en": "Enemies & Factions", "ru": "Враги и фракции"},
	"bible_locations_hdr": {"en": "Locations", "ru": "Локации"},
	"bible_add_character_btn": {"en": "+ Add Character", "ru": "+ Персонаж"},
	"bible_add_item_btn": {"en": "+ Add Item", "ru": "+ Предмет"},
	"bible_add_enemy_btn": {"en": "+ Add Enemy/Faction", "ru": "+ Враг / фракция"},
	"bible_add_location_btn": {"en": "+ Add Location", "ru": "+ Локация"},
	"bible_protagonist_badge": {"en": "★ PROTAGONIST", "ru": "★ ПРОТАГОНИСТ"},
	"bible_protagonist_chk": {
		"en": "★ Protagonist (pin to top & highlight in prompts/GDD)",
		"ru": "★ Протагонист (закрепить сверху и выделить в промптах/GDD)"
	},
	"bible_protagonist_tip": {
		"en": "Toggle Protagonist status (pins character to the top)",
		"ru": "Переключить статус протагониста (закрепляет персонажа сверху)"
	},
	"bible_role_lbl": {"en": "Role / Archetype:", "ru": "Роль / архетип:"},
	"bible_role_ph": {
		"en": "e.g. Detective, Mentor, Rival, Boss...",
		"ru": "напр. Детектив, Наставник, Соперник, Босс..."
	},
	"bible_desc_lbl": {"en": "Description / Traits:", "ru": "Описание / черты:"},
	"bible_desc_ph": {
		"en": "Personality, motives, gameplay function, or traits...",
		"ru": "Характер, мотивы, игровая функция или черты..."
	},
	"bible_section_empty_fmt": {
		"en": "No %s yet. Click the button above to add a card.",
		"ru": "Записей пока нет (%s). Нажмите кнопку выше, чтобы добавить карточку."
	},
	"bible_mechanics_lbl": {"en": "Gameplay Mechanics", "ru": "Геймплейные механики"},
	"bible_mechanics_ph": {
		"en": "Core verbs, traversal, combat tools, rules, resource loops...",
		"ru": "Ключевые механики, перемещение, оружие, правила, циклы ресурсов..."
	},
	"ref_ctx_add_images": {"en": "Add Image(s)...", "ru": "Добавить изображения..."},
	"ref_ctx_paste": {
		"en": "Paste from Clipboard (Ctrl+V)",
		"ru": "Вставить из буфера (Ctrl+V)"
	},
	"ref_ctx_group": {"en": "Group Selected (C)", "ru": "Сгруппировать (C)"},
	"ref_ctx_duplicate": {"en": "Duplicate (Ctrl+D)", "ru": "Дублировать (Ctrl+D)"},
	"ref_ctx_delete": {"en": "Delete Selected (Del)", "ru": "Удалить выбранное (Del)"},
	"ref_ctx_fit_all": {"en": "Fit All", "ru": "Вписать всё"},
	"ref_group_default_title": {"en": "Group", "ru": "Группа"},
	"ref_group_title_ph": {"en": "Group title...", "ru": "Название группы..."},
	"ref_group_delete_tip": {
		"en": "Delete group box only (keep cards)",
		"ru": "Удалить только рамку (карточки останутся)"
	},
	"ref_group_color_tip": {"en": "Group color", "ru": "Цвет группы"},
	"subtab_propp_palette": {
		"en": "Symbol Palette & 31 Functions",
		"ru": "Палитра символов и 31 функция"
	},
	"subtab_propp_tales": {
		"en": "Worked Examples & Full Tales",
		"ru": "Примеры и полные сказки"
	},
	"subtab_propp_guide": {
		"en": "Guide & 7 Archetypes",
		"ru": "Гид и 7 архетипов"
	},
	"propp_phase_legend_hdr": {
		"en": "8 Propp Phases (click to filter):",
		"ru": "8 фаз Проппа (клик для фильтра):"
	},
	"propp_add_to_formula_btn": {
		"en": "+ ADD to Formula",
		"ru": "+ Добавить в формулу"
	},
	"propp_add_base_btn_fmt": {
		"en": "+ ADD Base %s",
		"ru": "+ Добавить базовый %s"
	},
	"propp_inspector_hdr": {
		"en": "Subtype Inspector (Preview Before ADD)",
		"ru": "Инспектор подтипов (предпросмотр)"
	},
	"propp_inspector_prompt": {
		"en": "Click any colored symbol or function card to inspect its subtypes. "
		+ "Nothing is added until you click + ADD to Formula.",
		"ru": "Нажмите любой символ или карточку функции, чтобы изучить подтипы. "
		+ "В формулу ничего не добавляется до нажатия «+ Добавить в формулу»."
	},
	"propp_inspector_role_lbl": {
		"en": "Narrative Role:",
		"ru": "Роль в сюжете:"
	},
	"propp_inspector_beats_lbl": {
		"en": "Mapped KGB Beats:",
		"ru": "Связанные биты КГБ:"
	},
	"propp_inspector_preview_tag": {
		"en": "PREVIEW ONLY — press + ADD to Formula to append",
		"ru": "ТОЛЬКО ПРОСМОТР — нажмите «+ Добавить в формулу»"
	},
	"propp_utility_phase": {
		"en": "Utility",
		"ru": "Служебные"
	},
	"propp_view_mixed_btn": {
		"en": "Mixed (Annotated Tale)",
		"ru": "Смешанный (Сказка + биты)"
	},
	"propp_view_segmented_btn": {
		"en": "Segmented Analysis",
		"ru": "Посегментный разбор"
	},
	"propp_view_full_tale_btn": {
		"en": "Full Tale Text",
		"ru": "Полный текст сказки"
	},
	"propp_back_to_palette_btn": {
		"en": "← Back",
		"ru": "← Назад"
	},
	"propp_linked_tales_hdr": {
		"en": "Referenced Tales (Enter to open):",
		"ru": "Упомянутые сказки (Enter — открыть):"
	},
	"propp_full_tale_loading": {
		"en": "Loading full tale text...",
		"ru": "Загрузка полного текста сказки..."
	},
	"propp_full_tale_missing": {
		"en": "Full public-domain tale text is not available for this modern example.",
		"ru": "Полный текст сказки (общественное достояние) недоступен для этого примера."
	},
	"propp_full_tale_source_fmt": {
		"en": "Source (Public Domain): %s",
		"ru": "Источник (общественное достояние): %s"
	},
	"propp_decoded_label": {
		"en": "Decoded Formula Breakdown:",
		"ru": "Расшифровка формулы:"
	},
	"propp_archetype_custom_opt": {
		"en": "Custom text...",
		"ru": "Свой текст..."
	},
	"propp_use_protagonist_btn": {
		"en": "Use Protagonist",
		"ru": "Взять протагониста"
	},
	"propp_use_protagonist_tip": {
		"en": "Bind an empty Hero slot to the active Game Bible protagonist.",
		"ru": "Привязать пустой слот Героя к активному протагонисту Библии игры."
	},
	"propp_morph_warnings_hdr": {
		"en": "Morphology Warnings (Advisory — you may still proceed):",
		"ru": "Предупреждения морфологии (рекомендации — можно продолжить):"
	},
	"propp_valid_warn_fmt": {
		"en": "Valid formula: %d functions -> %d KGB beats (%d warning(s))",
		"ru": "Корректная формула: %d функций -> %d битов КГБ (предупреждений: %d)"
	},
	"fw_badge_propp": {
		"en": "Propp",
		"ru": "Пропп"
	},
	"fw_badge_campbell": {
		"en": "Campbell",
		"ru": "Кэмпбелл"
	},
	"prior_continuity_hdr": {
		"en": "Prior Chapters Continuity (Auto-Injected)",
		"ru": "Контекст предыдущих глав (автоподстановка)"
	},
	"chapter_continuity_hdr": {
		"en": "Chapter Continuity Recap (For Next Chapters)",
		"ru": "Итог главы для связности (для следующих глав)"
	},
	"chapter_continuity_ph": {
		"en": "Short recap of chapter outcomes, state changes, and hooks "
		+ "(leave blank to auto-excerpt treatment or mission)...",
		"ru": "Краткий итог событий, изменений и зацепок главы "
		+ "(оставьте пустым для авто-выдержки из текста или миссии)..."
	},
	"chapter_continuity_ai_btn": {
		"en": "AI Summarize",
		"ru": "ИИ-резюме"
	},
	"chapter_continuity_ai_busy": {
		"en": "Summarizing...",
		"ru": "Резюмирую..."
	},
	"chapter_continuity_ai_tip": {
		"en": "Generate a concise 2-4 sentence continuity recap from this chapter's treatment/beats",
		"ru": "Сгенерировать краткий итог главы (2–4 предложения) по тексту и битам"
	},
	"chapter_continuity_copy_prompt_btn": {
		"en": "Copy Recap Prompt",
		"ru": "Копировать промпт резюме"
	},
	"chapter_continuity_copy_prompt_tip": {
		"en": "Copy the chapter continuity recap prompt to clipboard for external web chat",
		"ru": "Скопировать промпт резюме главы для связности в буфер обмена для внешнего чата"
	},
	"status_recap_empty_source": {
		"en": "Add a chapter mission, beats, or treatment before summarizing.",
		"ru": "Добавьте миссию, биты или текст главы перед созданием резюме."
	},
	"status_recap_done": {
		"en": "Chapter continuity recap updated.",
		"ru": "Итог главы для связности обновлён."
	},
	"about_btn": {
		"en": "About",
		"ru": "Инфо"
	},
	"about_btn_tip": {
		"en": "About KGB Agent, Documentation, Updates & Feedback",
		"ru": "О KGB Agent, документация, обновления и обратная связь"
	},
	"about_dialog_title": {
		"en": "About KGB Agent — Help & Feedback",
		"ru": "О KGB Agent — Справка и обратная связь"
	},
	"about_app_subtitle": {
		"en": "Kinematic Gameplay Base — Narrative & Game-Design Workstation",
		"ru": "Kinematic Gameplay Base — студия нарратива и геймдизайна"
	},
	"about_runtime_hdr": {
		"en": "Runtime & Diagnostics",
		"ru": "Среда и диагностика"
	},
	"about_version_fmt": {
		"en": "Version: v%s",
		"ru": "Версия: v%s"
	},
	"about_os_fmt": {
		"en": "OS: %s",
		"ru": "ОС: %s"
	},
	"about_engine_fmt": {
		"en": "Engine: %s",
		"ru": "Движок: %s"
	},
	"about_copy_diag_btn": {
		"en": "Copy Diagnostics",
		"ru": "Копировать диагностику"
	},
	"about_diag_copied": {
		"en": "Diagnostics copied to clipboard.",
		"ru": "Диагностика скопирована в буфер обмена."
	},
	"about_updates_hdr": {
		"en": "Updates (Offline-First)",
		"ru": "Обновления (офлайн по умолчанию)"
	},
	"about_check_updates_btn": {
		"en": "Check for Updates",
		"ru": "Проверить обновления"
	},
	"about_auto_check_chk": {
		"en": "Check for updates on startup (opt-in)",
		"ru": "Проверять обновления при запуске (по желанию)"
	},
	"about_privacy_note": {
		"en": "Disabled by default. Update checks only read public GitHub release tags and never send projects, API keys, or device IDs.",
		"ru": "Отключено по умолчанию. Проверка читает только публичные теги релизов GitHub и не отправляет проекты, ключи API или идентификаторы."
	},
	"about_open_release_btn": {
		"en": "Open Release Page",
		"ru": "Открыть страницу релиза"
	},
	"about_links_hdr": {
		"en": "Documentation, Community & Feedback",
		"ru": "Документация, сообщество и обратная связь"
	},
	"about_docs_btn": {
		"en": "Documentation",
		"ru": "Документация"
	},
	"about_releases_btn": {
		"en": "Release Notes",
		"ru": "Список релизов"
	},
	"about_discussions_btn": {
		"en": "Community & Issues",
		"ru": "Сообщество и Issues"
	},
	"about_report_bug_btn": {
		"en": "Report Bug",
		"ru": "Сообщить об ошибке"
	},
	"about_help_settings_btn": {
		"en": "About & Help...",
		"ru": "О программе и справка..."
	},
	"update_status_idle": {
		"en": "Not checked yet.",
		"ru": "Проверка ещё не выполнялась."
	},
	"update_status_checking": {
		"en": "Checking GitHub Releases...",
		"ru": "Проверка релизов на GitHub..."
	},
	"update_status_up_to_date_fmt": {
		"en": "You are up to date (v%s).",
		"ru": "У вас установлена актуальная версия (v%s)."
	},
	"update_status_available_fmt": {
		"en": "Update available: v%s (installed: v%s).",
		"ru": "Доступно обновление: v%s (установлена: v%s)."
	},
	"update_status_platform_unavailable_fmt": {
		"en": "v%s is released, but a %s build is not available yet (installed: v%s).",
		"ru": "Вышла версия v%s, но сборка для %s пока недоступна (установлена: v%s)."
	},
	"update_status_rate_limited": {
		"en": "GitHub API rate limit reached. Try again later or open Releases directly.",
		"ru": "Превышен лимит запросов GitHub API. Попробуйте позже или откройте релизы вручную."
	},
	"update_status_timeout": {
		"en": "Update check timed out. Check your connection and retry.",
		"ru": "Превышено время ожидания. Проверьте подключение и повторите."
	},
	"update_status_error": {
		"en": "Could not reach GitHub Releases. Please retry later.",
		"ru": "Не удалось подключиться к GitHub Releases. Повторите позже."
	},
	"update_banner_fmt": {
		"en": "KGB Agent v%s is available (current: v%s).",
		"ru": "Доступна новая версия KGB Agent v%s (текущая: v%s)."
	},
	"update_banner_open_btn": {
		"en": "View Release",
		"ru": "Открыть релиз"
	},
	"update_banner_dismiss_tip": {
		"en": "Dismiss update notice",
		"ru": "Скрыть уведомление об обновлении"
	},
	"update_install_restart_btn": {
		"en": "Update & Restart",
		"ru": "Обновить и перезапустить"
	},
	"update_cancel_btn": {
		"en": "Cancel",
		"ru": "Отмена"
	},
	"update_installing_btn": {
		"en": "Installing...",
		"ru": "Установка..."
	},
	"update_stage_checksums": {
		"en": "Fetching release checksums...",
		"ru": "Загрузка контрольных сумм релиза..."
	},
	"update_stage_downloading_fmt": {
		"en": "Downloading KGB Agent v%s... %d%%",
		"ru": "Загрузка KGB Agent v%s... %d%%"
	},
	"update_stage_verifying": {
		"en": "Verifying SHA-256 integrity...",
		"ru": "Проверка целостности SHA-256..."
	},
	"update_stage_extracting": {
		"en": "Extracting update & restarting...",
		"ru": "Распаковка обновления и перезапуск..."
	},
	"update_install_err_checksum": {
		"en": "Update verification failed (SHA-256 mismatch). Download manually from GitHub.",
		"ru": "Ошибка проверки обновления (несовпадение SHA-256). Скачайте вручную с GitHub."
	},
	"update_install_err_generic": {
		"en": "Auto-update failed. Click View Release to download manually.",
		"ru": "Не удалось выполнить автообновление. Нажмите «Открыть релиз» для ручной загрузки."
	},
	"chapter_num_fmt": {"en": "Chapter %d", "ru": "Глава %d"},
	"script_stop_ai_btn": {"en": "Stop AI", "ru": "Остановить ИИ"},
	"script_seq_navigator_hdr": {"en": "Sequence Navigator", "ru": "Навигатор сцен"},
	"script_scope_ch_fmt": {"en": "Ch %d — %s", "ru": "Гл. %d — %s"},
	"script_coord_badge_fmt": {
		"en": "Ch %d • A%d R%dC%d",
		"ru": "Гл. %d • А%d С%dК%d"
	},
	"script_saved_fmt": {"en": "Saved: %s", "ru": "Сохранено: %s"},
	"script_saved_title_page": {
		"en": "Saved: Edit title page",
		"ru": "Сохранено: титульный лист"
	},
	"script_saved_author_credit": {
		"en": "Saved: Edit author credit",
		"ru": "Сохранено: автор и титры"
	},
	"script_renumbered_status": {
		"en": "Renumbered chapter SEQ codes",
		"ru": "Коды SEQ в главе перенумерованы"
	},
	"script_ai_draft_cancelled": {
		"en": "AI draft cancelled",
		"ru": "Генерация черновика ИИ отменена"
	},
	"script_ai_draft_unavailable": {
		"en": "AI draft backend method not available yet",
		"ru": "Метод черновика ИИ пока недоступен"
	},
	"script_ai_drafting_fmt": {
		"en": "Drafting SEQ. %s...",
		"ru": "Черновик SEQ. %s..."
	},
	"script_entities_prefix": {"en": "Entities: ", "ru": "Сущности: "},
	"script_credit_ph": {
		"en": "Written by",
		"ru": "Автор сценария"
	},
	"script_custom_title_ph": {
		"en": "Custom scene / beat title...",
		"ru": "Своё название сцены / бита..."
	},
	"script_chapter_fmt": {
		"en": "Ch %d — %s",
		"ru": "Гл. %d — %s"
	},
	"script_outline_hdr": {
		"en": "Sequence Navigator",
		"ru": "Навигатор сцен"
	},
	"ref_image_dialog_title": {
		"en": "Add Reference Images",
		"ru": "Добавить референс-изображения"
	},
	"ref_image_dialog_ok": {
		"en": "Add Images",
		"ru": "Добавить"
	},
	"ref_media_dialog_title": {
		"en": "Add Video / Audio References",
		"ru": "Добавить видео / аудио референсы"
	},
	"ref_media_dialog_ok": {
		"en": "Add Media",
		"ru": "Добавить"
	},
	"ref_all_chapters_tip": {
		"en": "All Chapters (Huge Ref Board)",
		"ru": "Все главы (общая доска референсов)"
	},
	"ref_no_media_refs": {
		"en": "No video/audio references.",
		"ru": "Нет видео- и аудиореференсов."
	},
	"ref_badge_aud": {"en": "AUD", "ru": "АУД"},
	"ref_badge_vid": {"en": "VID", "ru": "ВИД"},
	"ref_short_note_ph": {"en": "Short note...", "ru": "Короткая заметка..."},
	"ref_loading": {"en": "Loading...", "ru": "Загрузка..."},
	"status_warning_fmt": {"en": "Warning: %s", "ru": "Предупреждение: %s"},
	"stream_metrics_fmt": {
		"en": "%.1f tok/s | %d tokens",
		"ru": "%.1f ток/с | %d токенов"
	},
	"matrix_multi_drag_fmt": {"en": "[%d beats]", "ru": "[Битов: %d]"},
	"hw_probing_status": {
		"en": "Probing hardware...",
		"ru": "Определение оборудования..."
	},
	"gdd_no_data": {
		"en": "No One-Page GDD data loaded.",
		"ru": "Данные одностраничного GDD не загружены."
	},
	"craft_topic_stranger_things": {
		"en": "Stranger Things: Storytelling Lessons",
		"ru": "Очень странные дела: уроки сторителлинга"
	},
	"craft_topic_thesis": {
		"en": "Thesis on Story: Craft & Workflow",
		"ru": "Тезисы о сюжете: ремесло и процесс"
	},
	"craft_hdr_core_premise": {"en": "Core Premise:", "ru": "Основной тезис:"},
	"craft_hdr_goal_fmt": {"en": "Goal: %s", "ru": "Цель: %s"},
	"craft_hdr_game_takeaway_fmt": {
		"en": "Game Takeaway: %s",
		"ru": "Вывод для геймдизайна: %s"
	},
	"craft_hdr_lithub_note": {"en": "LitHub Note:", "ru": "Заметка LitHub:"},
	"craft_hdr_core_workflow": {
		"en": "Core Workflow:",
		"ru": "Основной рабочий процесс:"
	},
	"craft_hdr_writing_routine": {
		"en": "Writing Routine:",
		"ru": "Писательская рутина:"
	},
	"craft_hdr_frameworks_creators": {
		"en": "Frameworks & Creators",
		"ru": "Фреймворки и авторы"
	},
	"craft_hdr_notes_quotes": {"en": "Notes & Quotes", "ru": "Заметки и цитаты"},
	"craft_hdr_source": {"en": "Source:", "ru": "Источник:"},
	"craft_hdr_core_idea": {"en": "Core Idea:", "ru": "Главная идея:"},
	"formalist_topic_gogol": {
		"en": "Eikhenbaum: How Gogol's Overcoat Is Made",
		"ru": "Эйхенбаум: Как сделана «Шинель» Гоголя"
	},
	"formalist_topic_method": {
		"en": "Russian Formalism: Theory of the Formal Method",
		"ru": "Русский формализм: Теория формального метода"
	},
	"formalist_topic_shklovsky": {
		"en": "Shklovsky: How to Write Screenplays (1931)",
		"ru": "Шкловский: Как писать сценарии (1931)"
	},
	"formalist_hdr_author_fmt": {"en": "Author: %s", "ru": "Автор: %s"},
	"formalist_hdr_toc": {"en": "Table of Contents", "ru": "Оглавление"},
	"formalist_hdr_core_principles": {
		"en": "Core Principles",
		"ru": "Ключевые принципы"
	},
	"formalist_hdr_key_techniques": {
		"en": "Key Techniques",
		"ru": "Основные приёмы"
	},
	"formalist_hdr_game_takeaways": {
		"en": "Game Design Takeaways",
		"ru": "Выводы для геймдизайна"
	},
	"formalist_hdr_notable_quotes": {
		"en": "Notable Quotes",
		"ru": "Ключевые цитаты"
	},
	"book_type_article": {"en": "Article", "ru": "Статья"},
	"book_type_book": {"en": "Book", "ru": "Книга"},
	"book_type_database": {"en": "Database", "ru": "База данных"},
	"book_type_gdd": {"en": "GDD", "ru": "GDD"},
	"book_type_playlist": {"en": "Playlist", "ru": "Плейлист"},
	"book_type_video": {"en": "Video", "ru": "Видео"},
	"book_status_verified": {"en": "Verified", "ru": "Проверено"},
	"book_status_unreachable": {"en": "Unreachable", "ru": "Недоступно"},
	"book_status_no_url": {"en": "No URL", "ru": "Нет ссылки"},
	"book_untitled": {"en": "Untitled", "ru": "Без названия"},
	"ref_media_empty": {
		"en": "No video/audio references.",
		"ru": "Нет видео- и аудиореференсов."
	},
	"ref_media_note_ph": {
		"en": "Short note...",
		"ru": "Краткая заметка..."
	},
	"ollama_think_chk": {
		"en": "Enable Thinking (Reasoning Models)",
		"ru": "Включить размышление (Reasoning-модели)"
	},
	"ollama_think_tip": {
		"en": "Sends think: true/false to Ollama reasoning models (gemma4, deepseek-r1, qwen3). "
		+ "Disable for faster local drafts.",
		"ru": "Передаёт параметр think в Ollama для reasoning-моделей (gemma4, deepseek-r1, qwen3). "
		+ "Отключите для более быстрых черновиков."
	},
	"story_output_ph": {
		"en": "Write or edit the chapter treatment here, or click Start Writing to generate...",
		"ru": "Напишите или отредактируйте тритмент главы здесь, либо нажмите «Начать генерацию»..."
	},
	"script_ai_steer_btn": {
		"en": "Steer / Prompt",
		"ru": "Настройка / Промпт"
	},
	"script_ai_steer_note_lbl": {
		"en": "Direction Note (this beat):",
		"ru": "Заметка-направление (для бита):"
	},
	"script_ai_steer_note_ph": {
		"en": "Tone, pacing, staging, or dialogue direction for this beat...",
		"ru": "Тон, темп, мизансцена или направление диалога для этого бита..."
	},
	"script_ai_prompt_preview_lbl": {
		"en": "Prompt Preview (editable — === SYSTEM === / === USER ===):",
		"ru": "Предпросмотр промпта (редактируемый — === SYSTEM === / === USER ===):"
	},
	"script_ai_refresh_prompt_btn": {
		"en": "Refresh Prompt",
		"ru": "Обновить промпт"
	},
	"script_ai_draft_prompt_btn": {
		"en": "Draft with Prompt",
		"ru": "Создать по промпту"
	},
	"stage1_pitch_beats_btn": {
		"en": "Pitch Beats (AI)",
		"ru": "Идеи для битов (AI)"
	},
	"stage1_pitch_beats_offline_btn": {
		"en": "Copy Pitch Prompt",
		"ru": "Копировать промпт идей"
	},
	"stage1_pitch_beats_offline_tip": {
		"en": "Copy the Stage 1 beat pitch prompt to clipboard for external web chat",
		"ru": "Скопировать промпт идей для битов Этапа 1 в буфер обмена для внешнего чата"
	},
	"postgen_review_title": {
		"en": "Review Extracted Updates",
		"ru": "Проверка извлечённых обновлений"
	},
	"postgen_apply_btn": {
		"en": "Apply Selected",
		"ru": "Применить выбранное"
	},
	"postgen_select_all_btn": {
		"en": "Select All",
		"ru": "Выбрать все"
	},
	"postgen_clear_all_btn": {
		"en": "Clear All",
		"ru": "Снять все"
	},
	"postgen_summary_fmt": {
		"en": "Found %d proposed update(s). Confirm items to sync in one undoable step:",
		"ru": "Найдено предложений: %d. Подтвердите пункты для синхронизации (1 шаг отмены):"
	},
	"postgen_strict_lore_warn": {
		"en": "Strict User Lore is enabled: highlighted entities do not exist in the current Game Bible.",
		"ru": "Включён строгий лор: выделенные сущности отсутствуют в текущей Библии игры."
	},
	"postgen_unregistered_badge": {
		"en": "New / Unregistered",
		"ru": "Новая / нет в Библии"
	},
	"postgen_sec_characters": {
		"en": "Proposed New Characters",
		"ru": "Предложенные новые персонажи"
	},
	"postgen_sec_locations": {
		"en": "Proposed New Locations",
		"ru": "Предложенные новые локации"
	},
	"postgen_sec_beat_tags": {
		"en": "Proposed Beat Entity Tags",
		"ru": "Предложенные теги сущностей в битах"
	},
	"postgen_sec_beat_updates": {
		"en": "Proposed Beat Synopsis / Pitch Updates",
		"ru": "Предложенные обновления синопсисов / питчей"
	},
	"postgen_tag_new": {
		"en": "new",
		"ru": "новая"
	},
	"postgen_tag_existing": {
		"en": "existing",
		"ru": "существует"
	},
	"postgen_field_notes": {
		"en": "Notes",
		"ru": "Заметки"
	},
	"postgen_field_title": {
		"en": "Title",
		"ru": "Заголовок"
	},
	"postgen_field_both": {
		"en": "Title + Notes",
		"ru": "Заголовок + заметки"
	},
	"postgen_sync_applied_fmt": {
		"en": "Synced %d entity(ies), %d tag(s), %d beat(s).",
		"ru": "Синхронизировано: сущностей %d, тегов %d, битов %d."
	},
	"postgen_manual_sync_btn": {
		"en": "Sync to Beats/Bible",
		"ru": "Синхр. с битами/библией"
	},
	"postgen_manual_sync_tip": {
		"en": "Extract beat updates and entities from the active draft and review before syncing",
		"ru": "Извлечь обновления битов и сущности из текущего текста и проверить перед синхронизацией"
	},
	"postgen_manual_sync_script_tip": {
		"en": "Extract unregistered speakers and locations from this Fountain scene into the Game Bible",
		"ru": "Извлечь незарегистрированных персонажей и локации из этой сцены Fountain в Библию игры"
	},
	"postgen_sync_empty_text": {
		"en": "Paste or write a draft before syncing to Beats/Bible.",
		"ru": "Вставьте или напишите текст перед синхронизацией с битами и Библией."
	},
	"postgen_sync_no_proposals": {
		"en": "No new entities or beat updates found in the active draft.",
		"ru": "Новых сущностей или обновлений битов в текущем тексте не найдено."
	},
	"history_chapter_fallback_fmt": {
		"en": "Chapter %d",
		"ru": "Глава %d"
	},
	"history_restore_full_label_fmt": {
		"en": "Restore full project (snapshot #%d)",
		"ru": "Восстановление всего проекта (снимок #%d)"
	},
	"history_restore_beat_label_fmt": {
		"en": "Restore beat %s (snapshot #%d)",
		"ru": "Восстановление бита %s (снимок #%d)"
	},
	"history_restore_chapter_label_fmt": {
		"en": "Restore chapter %s (snapshot #%d)",
		"ru": "Восстановление главы %s (снимок #%d)"
	},
	"history_restore_bible_label_fmt": {
		"en": "Restore Game Bible (snapshot #%d)",
		"ru": "Восстановление Библии игры (снимок #%d)"
	},
	"history_restore_gdd_label_fmt": {
		"en": "Restore One-Page GDD (snapshot #%d)",
		"ru": "Восстановление 1-стр. GDD (снимок #%d)"
	},
	"history_restore_script_label_fmt": {
		"en": "Restore screenplay (snapshot #%d)",
		"ru": "Восстановление сценария (снимок #%d)"
	},
	"history_import_screenplay_label_fmt": {
		"en": "Import screenplay (%d beats)",
		"ru": "Импорт сценария (битов: %d)"
	},
	"history_import_narrative_merge_fmt": {
		"en": "Import narrative (%d updated, %d added)",
		"ru": "Импорт нарратива (обновлено: %d, добавлено: %d)"
	},
	"script_import_err_file_not_found": {
		"en": "File not found",
		"ru": "Файл не найден"
	},
	"script_import_err_unsupported_ext_fmt": {
		"en": "Unsupported .%s",
		"ru": "Неподдерживаемый формат .%s"
	},
	"script_import_err_parse": {
		"en": "Parse error",
		"ru": "Ошибка разбора"
	},
	"script_import_err_failed": {
		"en": "Import failed",
		"ru": "Не удалось выполнить импорт"
	},
	"script_import_err_empty_fdx": {
		"en": "Empty FDX file",
		"ru": "Пустой файл FDX"
	},
	"script_import_err_fdx_xml_open_fmt": {
		"en": "Failed to open FDX XML (error %d)",
		"ru": "Не удалось открыть FDX XML (ошибка %d)"
	},
	"script_import_err_fdx_no_paragraphs": {
		"en": "No script paragraphs found in FDX file",
		"ru": "В файле FDX не найдено абзацев сценария"
	},
	"script_import_err_fdx_no_beats": {
		"en": "No beats parsed from FDX",
		"ru": "Из файла FDX не удалось извлечь биты"
	},
	"script_import_err_no_scenes_or_beats": {
		"en": "No scenes or beats found to import",
		"ru": "Не найдено сцен или битов для импорта"
	},
	"script_import_err_invalid_data": {
		"en": "Invalid import data",
		"ru": "Некорректные данные импорта"
	},
	"script_import_err_no_beats_in_script": {
		"en": "No beats found in imported screenplay",
		"ru": "В импортированном сценарии не найдено битов"
	},
	"script_import_err_no_beats_imported": {
		"en": "No beats imported",
		"ru": "Биты не были импортированы"
	},
	"script_import_err_narrative_empty": {
		"en": "Imported file is empty",
		"ru": "Импортируемый файл пуст"
	},
	"script_import_err_invalid_json": {
		"en": "Invalid JSON syntax",
		"ru": "Некорректный синтаксис JSON"
	},
	"script_import_err_invalid_dialect": {
		"en": "Unrecognized JSON narrative format",
		"ru": "Нераспознанный формат JSON-нарратива"
	},
	"script_import_err_no_beats_in_import": {
		"en": "No playable beats or nodes found in imported file",
		"ru": "В импортируемом файле не найдено битов или узлов"
	},
	"pacing_toggle_btn": {
		"en": "Pacing",
		"ru": "Темп"
	},
	"matrix_tools_toggle_btn": {
		"en": "Tools",
		"ru": "Инструменты"
	},
	"bank_options_toggle_btn": {
		"en": "Roll/Merge",
		"ru": "Бросок/Слияние"
	},
	"selection_count_fmt": {
		"en": "%d selected",
		"ru": "Выбрано: %d"
	},
	"bank_empty_drop_idle": {
		"en": "Beat Bank is empty. Drag beats here or pick up a beat (M / Enter) to return it.",
		"ru": "Банк битов пуст. Перетащите биты сюда или возьмите бит (M / Enter), чтобы вернуть его."
	},
	"bank_empty_drop_active": {
		"en": "Drop picked-up beat(s) here (M / Enter / Space)",
		"ru": "Поместить выбранные биты сюда (M / Enter / Пробел)"
	},
	"rename_btn": {
		"en": "Rename",
		"ru": "Переименовать"
	},
	"rename_project_title": {
		"en": "Rename Project",
		"ru": "Переименовать проект"
	},
	"rename_project_ph": {
		"en": "Enter new project title...",
		"ru": "Введите новое название проекта..."
	},
	"export_menu_btn": {
		"en": "Export ▾",
		"ru": "Экспорт ▾"
	},
	"export_item_bundle": {
		"en": "Bundle .kgb.zip",
		"ru": "Архив .kgb.zip"
	},
	"export_item_gdd": {
		"en": "One-Page GDD .md",
		"ru": "GDD на 1 стр. .md"
	},
	"export_item_project_json": {
		"en": "Project JSON",
		"ru": "JSON проекта"
	},
	"export_item_script_json": {
		"en": "Script JSON",
		"ru": "JSON сценария"
	},
	"export_item_csv": {
		"en": "CSV",
		"ru": "CSV"
	},
	"export_item_engines": {
		"en": "Game Engines...",
		"ru": "Игровые движки..."
	},
	"preset_info_tooltip": {
		"en": "Show or hide structure preset details",
		"ru": "Показать или скрыть описание пресета"
	},
	"preset_creator_lbl": {
		"en": "Creator",
		"ru": "Автор"
	},
	"preset_problem_lbl": {
		"en": "Problem Solved",
		"ru": "Решает задачу"
	},
	"preset_best_for_lbl": {
		"en": "Best For",
		"ru": "Лучше всего для"
	},
	"settings_glass_mode": {
		"en": "Glass Mode",
		"ru": "Режим стекла"
	},
	"sc_toggle_fullscreen": {
		"en": "Toggle fullscreen",
		"ru": "Полноэкранный режим"
	},
	"script_navigator_toggle_btn": {
		"en": "Navigator",
		"ru": "Навигатор"
	},
	"script_export_menu_btn": {
		"en": "Export ▾",
		"ru": "Экспорт ▾"
	},
	"script_export_menu_pdf": {
		"en": "PDF Screenplay (.pdf)",
		"ru": "Сценарий PDF (.pdf)"
	},
	"script_export_menu_html": {
		"en": "HTML Printable (.html)",
		"ru": "HTML для печати (.html)"
	},
	"script_export_menu_fountain": {
		"en": "Fountain (.fountain)",
		"ru": "Fountain (.fountain)"
	},
	"script_export_menu_fdx": {
		"en": "Final Draft (.fdx)",
		"ru": "Final Draft (.fdx)"
	},
	"script_export_menu_md": {
		"en": "Markdown (.md)",
		"ru": "Markdown (.md)"
	},
	"script_export_menu_json": {
		"en": "JSON (.json)",
		"ru": "JSON (.json)"
	},
	"script_export_menu_csv": {
		"en": "CSV (.csv)",
		"ru": "CSV (.csv)"
	},
	"script_export_filter_pdf": {
		"en": "PDF Screenplay",
		"ru": "Сценарий PDF"
	},
	"script_export_filter_fountain": {
		"en": "Fountain Screenplay",
		"ru": "Сценарий Fountain"
	},
	"script_export_filter_fdx": {
		"en": "Final Draft XML",
		"ru": "Сценарий Final Draft XML"
	},
	"script_export_filter_md": {
		"en": "Markdown",
		"ru": "Документ Markdown"
	},
	"script_export_filter_json": {
		"en": "JSON",
		"ru": "Файл JSON"
	},
	"script_export_filter_csv": {
		"en": "CSV",
		"ru": "Таблица CSV"
	},
	"script_export_filter_html": {
		"en": "Printable HTML",
		"ru": "HTML для печати"
	},
	"script_export_engines_sep": {
		"en": "Game Engines",
		"ru": "Игровые движки"
	},
	"script_new_beat_btn": {
		"en": "+ New Beat",
		"ru": "+ Новый бит"
	},
	"script_new_beat_default_title": {
		"en": "New Beat",
		"ru": "Новый бит"
	},
	"script_beat_added_fmt": {
		"en": "Added SEQ. %s",
		"ru": "Добавлен SEQ. %s"
	},
	"script_title_credits_item": {
		"en": "Title & Credits",
		"ru": "Титульный лист и авторы"
	},
	"script_title_credits_hint": {
		"en": "Saved with the project and emitted in Fountain, Final Draft, Printable HTML, and PDF exports.",
		"ru": "Сохраняется в проекте и попадает в экспорт Fountain, Final Draft, HTML и PDF."
	},
	"script_tp_screenplay_lbl": {
		"en": "Screenplay by:",
		"ru": "Сценарий:"
	},
	"script_tp_story_lbl": {
		"en": "Story by:",
		"ru": "Сюжет:"
	},
	"script_tp_based_on_lbl": {
		"en": "Based on:",
		"ru": "По мотивам:"
	},
	"project_template_lbl": {
		"en": "Project Template:",
		"ru": "Шаблон проекта:"
	},
	"ollama_url_lbl": {
		"en": "Server URL:",
		"ru": "URL сервера:"
	},
	"ollama_url_save_btn": {
		"en": "Save",
		"ru": "Сохранить"
	},
	"ollama_url_reset_btn": {
		"en": "Reset",
		"ru": "Сбросить"
	},
	"ollama_url_saved_fmt": {
		"en": "Ollama URL saved: %s",
		"ru": "URL Ollama сохранён: %s"
	},
	"ollama_url_env_hint_fmt": {
		"en": "Using OLLAMA_HOST: %s",
		"ru": "Используется OLLAMA_HOST: %s"
	},
	"ollama_url_remote_hint": {
		"en": "Remote HTTPS Ollama endpoint — local 'ollama serve' is hidden.",
		"ru": "Удалённый HTTPS-сервер Ollama — локальный запуск «ollama serve» скрыт."
	},
	"ollama_url_reset_fmt": {
		"en": "Ollama URL reset to %s",
		"ru": "URL Ollama сброшен на %s"
	},
	"custom_url_saved_fmt": {
		"en": "Base URL saved: %s",
		"ru": "Базовый URL сохранён: %s"
	},
	"tab_one_page_gdd": {
		"en": "One-Page GDD",
		"ru": "1-стр. GDD"
	},
	"gdd_url_title_ph": {
		"en": "Label / Title",
		"ru": "Название / метка"
	},
	"ref_link_title_ph": {
		"en": "Design Sheet",
		"ru": "Дизайн-документ"
	},
	"subtab_pacing": {
		"en": "Pacing Analytics",
		"ru": "Аналитика ритма"
	},
	"pacing_source_lbl": {
		"en": "Source:",
		"ru": "Источник:"
	},
	"pacing_active_project": {
		"en": "Active Project",
		"ru": "Активный проект"
	},
	"pacing_mode_valve": {
		"en": "Valve 40s Cadence",
		"ru": "Ритм Valve 40с"
	},
	"pacing_mode_indie": {
		"en": "Indie Chapter Beat-Set (3-5/Ch)",
		"ru": "Инди-набор битов (3-5/глава)"
	},
	"pacing_refresh_btn": {
		"en": "Refresh",
		"ru": "Обновить"
	},
	"pacing_indie_banner": {
		"en": "Indie pacing groups 3-5 signature beats per chapter, evolving the initial formula across chapters rather than enforcing a 40s timer.",
		"ru": "Инди-ритм опирается на 3-5 ключевых битов в главе, развивая исходную формулу от главы к главе вместо таймера 40с."
	},
	"pacing_valve_target_fmt": {
		"en": "Avg: %.1fs / beat (target ~%.0fs)",
		"ru": "Средн.: %.1fс / бит (цель ~%.0fс)"
	},
	"pacing_valve_no_duration": {
		"en": "Avg: N/A (project matrix)",
		"ru": "Средн.: н/д (матрица проекта)"
	},
	"pacing_freq_hdr": {
		"en": "Beat Frequency (All Sorted)",
		"ru": "Частота битов (все)"
	},
	"pacing_acts_hdr": {
		"en": "Per-Act Distribution",
		"ru": "Распределение по актам"
	},
	"pacing_indie_core_lbl": {
		"en": "Core Beat Set:",
		"ru": "Ядро битов:"
	},
	"pacing_indie_new_lbl": {
		"en": "New:",
		"ru": "Новые:"
	},
	"pacing_indie_evolved_lbl": {
		"en": "Evolved:",
		"ru": "Развитие:"
	},
	"pacing_indie_matrix_hdr": {
		"en": "Cross-Chapter Beat Evolution Matrix",
		"ru": "Матрица эволюции битов по главам"
	},
	"pacing_indie_chapters_fmt": {
		"en": "Chapters: %d",
		"ru": "Глав: %d"
	},
	"pacing_indie_occurrences_fmt": {
		"en": "Beat Occurrences: %d",
		"ru": "Вхождений битов: %d"
	},
	"pacing_indie_unique_fmt": {
		"en": "Unique Beats: %d",
		"ru": "Уникальных битов: %d"
	},
	"pacing_indie_reuse_fmt": {
		"en": "Evolution / Reuse: %d%%",
		"ru": "Развитие / повтор: %d%%"
	},
	"pacing_no_active_project": {
		"en": "No active project selected. Open a project or pick a timeline breakdown.",
		"ru": "Нет активного проекта. Откройте проект или выберите разбор таймлайна."
	},
	"pacing_no_chapters": {
		"en": "No chapters or beat entries found for this source.",
		"ru": "Для этого источника не найдено глав или битов."
	},
	"fw_hdr_quotes": {
		"en": "Quotes",
		"ru": "Цитаты"
	},
	"fw_hdr_case_studies": {
		"en": "Case Studies & Script Excerpts (Fair Use)",
		"ru": "Разборы и фрагменты сценариев (добросовестное использование)"
	},
	"fw_hdr_articles": {
		"en": "Articles & Guides",
		"ru": "Статьи и руководства"
	},
	"fw_hdr_videos": {
		"en": "YouTube Video Essays",
		"ru": "Видеоэссе на YouTube"
	},
	"fw_open_script_link": {
		"en": "Open Transcript / Script",
		"ru": "Открыть транскрипт / сценарий"
	},
	"fw_gdd_open_builder_btn": {
		"en": "Open in One-Page GDD Builder",
		"ru": "Открыть в конструкторе One-Page GDD"
	},
	"fw_script_excerpt_lbl": {
		"en": "Excerpt:",
		"ru": "Фрагмент:"
	},
	"fw_source_lbl": {
		"en": "Source:",
		"ru": "Источник:"
	},
	"install_media_pack_btn": {
		"en": "Install Media Pack (1-Click)",
		"ru": "Установить медиапак (1 клик)"
	},
	"cancel_media_pack_btn": {
		"en": "Cancel",
		"ru": "Отмена"
	},
	"media_pack_checking_release": {
		"en": "Checking latest release for media pack...",
		"ru": "Проверка последнего релиза медиапака..."
	},
	"media_pack_downloading_fmt": {
		"en": "Downloading media pack: %s",
		"ru": "Загрузка медиапака: %s"
	},
	"media_pack_download_cancelled": {
		"en": "Media pack download cancelled.",
		"ru": "Загрузка медиапака отменена."
	},
	"media_pack_asset_missing": {
		"en": "Media pack not yet uploaded on latest release. Use Import Local .zip or Open Media Folder.",
		"ru": "Медиапак ещё не загружен в последний релиз. Используйте Импорт .zip или Открыть папку."
	},
	"media_pack_download_failed": {
		"en": "Failed to download media pack. Try again or use Import Local .zip.",
		"ru": "Не удалось скачать медиапак. Повторите или используйте Импорт .zip."
	},
	"media_pack_untrusted_url": {
		"en": "Blocked untrusted media pack download URL.",
		"ru": "Заблокирован недоверенный URL загрузки медиапака."
	},
	"media_pack_rate_limited": {
		"en": "GitHub API rate limit reached. Try again later or use Import Local .zip.",
		"ru": "Превышен лимит GitHub API. Попробуйте позже или используйте Импорт .zip."
	},
	"tab.one_page_gdd": {
		"en": "One-Page GDD",
		"ru": "One-Page GDD"
	},
	"gdd.orient.wide": {
		"en": "Wide (Landscape)",
		"ru": "Широкий (Альбом)"
	},
	"gdd.orient.tall": {
		"en": "Tall (Portrait)",
		"ru": "Высокий (Портрет)"
	},
	"gdd.btn.sync": {
		"en": "Sync from Project",
		"ru": "Синхр. из проекта"
	},
	"gdd.btn.load_example": {
		"en": "Load 100% Example",
		"ru": "Загрузить пример"
	},
	"gdd.btn.reset": {
		"en": "Reset / Clear",
		"ru": "Очистить"
	},
	"gdd.btn.export": {
		"en": "Export ▾",
		"ru": "Экспорт ▾"
	},
	"gdd.export.pdf": {
		"en": "PDF (.pdf)",
		"ru": "PDF (.pdf)"
	},
	"gdd.export.md": {
		"en": "Markdown (.md)",
		"ru": "Markdown (.md)"
	},
	"gdd.export.html": {
		"en": "HTML (.html)",
		"ru": "HTML (.html)"
	},
	"gdd.export.txt": {
		"en": "Plain Text (.txt)",
		"ru": "Текст (.txt)"
	},
	"gdd.export.json": {
		"en": "JSON (.json)",
		"ru": "JSON (.json)"
	},
	"gdd.sec.glance": {
		"en": "At a Glance",
		"ru": "Краткая сводка"
	},
	"gdd.meta.game_name": {
		"en": "Game Name",
		"ru": "Название игры"
	},
	"gdd.meta.release_date": {
		"en": "Release Date",
		"ru": "Дата релиза"
	},
	"gdd.meta.genre": {
		"en": "Genre",
		"ru": "Жанр"
	},
	"gdd.meta.art_style": {
		"en": "Art Style",
		"ru": "Арт-стиль"
	},
	"gdd.meta.platform": {
		"en": "Platform",
		"ru": "Платформа"
	},
	"gdd.meta.price_scope": {
		"en": "Price / Scope",
		"ru": "Цена / Скоуп"
	},
	"gdd.meta.tagline": {
		"en": "Tagline",
		"ru": "Слоган"
	},
	"gdd.sec.executive_pitch": {
		"en": "Executive Pitch",
		"ru": "Питч / Концепт"
	},
	"gdd.sec.usps": {
		"en": "Unique Selling Points (USPs)",
		"ru": "Уникальные особенности (USPs)"
	},
	"gdd.sec.core_loop": {
		"en": "Core Gameplay Loop & 3-7s Verbs",
		"ru": "Базовый цикл и глаголы 3–7с"
	},
	"gdd.sec.mechanics_tools": {
		"en": "Mechanics & Signature Tools",
		"ru": "Механики и инструменты"
	},
	"gdd.sec.locations_flow": {
		"en": "Key Locations & 3-Zone Spatial Flow",
		"ru": "Локации и 3-зонный поток"
	},
	"gdd.sec.encounters_boss": {
		"en": "Enemies, Mixes & Climax",
		"ru": "Враги, миксы и кульминация"
	},
	"gdd.sec.story_beats": {
		"en": "Story & KGB Beat Skeleton",
		"ru": "Сюжет и биты КГБ"
	},
	"gdd.sec.objectives_agency": {
		"en": "Objectives & Player Agency",
		"ru": "Цели и свобода игрока"
	},
	"gdd.sec.presentation_scope": {
		"en": "Visual/Audio Readability & Scope",
		"ru": "Читаемость и границы скоупа"
	},
	"gdd.sec.reference_art": {
		"en": "Reference Art & Links",
		"ru": "Референсы и ссылки"
	},
	"gdd.ref.pick_board": {
		"en": "+ Pick from Ref Board",
		"ru": "+ Из доски референсов"
	},
	"gdd.ref.add_url": {
		"en": "+ Add URL",
		"ru": "+ Добавить URL"
	},
	"gdd.ref.remove": {
		"en": "Remove",
		"ru": "Удалить"
	},
	"gdd.ref.empty": {
		"en": "No reference art or links yet.",
		"ru": "Референсов и ссылок пока нет."
	},
	"gdd.ref.none_on_board": {
		"en": "No images or media links found on active chapter's Ref Board.",
		"ru": "На доске референсов активной главы нет изображений или ссылок."
	},
	"gdd.status.synced": {
		"en": "Synced project fields (kept filled text).",
		"ru": "Поля синхронизированы (текст сохранён)."
	},
	"gdd.status.loaded_example": {
		"en": "Loaded 100% example: Signal Zero.",
		"ru": "Загружен пример: Сигнал Ноль."
	},
	"gdd.status.reset": {
		"en": "One-Page GDD cleared.",
		"ru": "Одностраничный GDD очищен."
	},
	"gdd.status.saved": {
		"en": "Saved",
		"ru": "Сохранено"
	},
	"gdd.status.exported": {
		"en": "Exported: ",
		"ru": "Экспортировано: "
	},
	"gdd.status.export_failed": {
		"en": "Export failed.",
		"ru": "Ошибка экспорта."
	},
	"gdd.confirm.reset_title": {
		"en": "Reset One-Page GDD",
		"ru": "Очистить One-Page GDD"
	},
	"gdd.confirm.reset_body": {
		"en": "Clear all One-Page GDD fields for the active project? (Undo snapshot will be saved.)",
		"ru": "Очистить все поля One-Page GDD активного проекта? (Будет создан снимок отмены.)"
	},
	"gdd.dlg.add_url_title": {
		"en": "Add Reference URL",
		"ru": "Добавить ссылку-референс"
	},
	"gdd.dlg.url_label": {
		"en": "Label / Title",
		"ru": "Название"
	},
	"gdd.dlg.url_value": {
		"en": "URL (http/https) or local path",
		"ru": "URL (http/https) или путь"
	},
	"gdd.dlg.pick_title": {
		"en": "Pick from Ref Board",
		"ru": "Выбрать с доски референсов"
	},
	"gdd.preview.header": {
		"en": "ONE-PAGE GDD",
		"ru": "ОДНОСТРАНИЧНЫЙ GDD"
	},
	"open_project_folder_btn": {
		"en": "Open Project Folder",
		"ru": "Открыть папку проекта"
	},
	"open_project_folder_err": {
		"en": "Could not create project folder.",
		"ru": "Не удалось создать папку проекта."
	},
	"preset_info_click_tooltip": {
		"en": "Click for structure preset details",
		"ru": "Нажмите для деталей пресета структуры"
	},
	"ref_rescan_copy_btn": {
		"en": "Rescan & Copy",
		"ru": "Пересканировать и скопировать"
	},
	"ref_rescan_dialog_title": {
		"en": "Pick Folder to Re-link Missing Files",
		"ru": "Выберите папку для восстановления файлов"
	},
	"ref_rescan_status_fmt": {
		"en": "Copied %d, Re-linked %d, Missing %d",
		"ru": "Скопировано: %d, Перепривязано: %d, Не найдено: %d"
	},
	"ref_group_btn": {
		"en": "Group (C)",
		"ru": "Группа (C)"
	},
	"ref_add_note_btn": {
		"en": "+ Note",
		"ru": "+ Заметка"
	},
	"ref_note_default_title": {
		"en": "Note",
		"ru": "Заметка"
	},
	"ref_note_title_ph": {
		"en": "Note title...",
		"ru": "Заголовок заметки..."
	},
	"ref_note_body_ph": {
		"en": "Write sticky note...",
		"ru": "Текст заметки..."
	},
	"ref_note_color_tip": {
		"en": "Cycle note color",
		"ru": "Сменить цвет заметки"
	},
	"ref_ctx_align_row": {
		"en": "Align Row",
		"ru": "Выровнять в ряд"
	},
	"ref_ctx_tidy_grid": {
		"en": "Tidy Grid",
		"ru": "Упорядочить сеткой"
	},
	"ref_filter_links": {
		"en": "Links",
		"ru": "Ссылки"
	},
	"ref_add_link_btn": {
		"en": "+ Add Link",
		"ru": "+ Ссылка"
	},
	"ref_add_link_dialog_title": {
		"en": "Add Web Link Reference",
		"ru": "Добавить веб-ссылку"
	},
	"ref_link_title_lbl": {
		"en": "Title",
		"ru": "Название"
	},
	"ref_link_url_lbl": {
		"en": "URL",
		"ru": "URL"
	},
	"ref_link_notes_lbl": {
		"en": "Notes",
		"ru": "Заметки"
	},
	"ref_link_invalid_url": {
		"en": "Enter a valid http:// or https:// URL.",
		"ru": "Введите корректный URL (http:// или https://)."
	},
	"ref_link_copy_tip": {
		"en": "Copy URL",
		"ru": "Копировать URL"
	},
	"ref_link_copied": {
		"en": "URL copied",
		"ru": "URL скопирован"
	},
	"ref_no_links_refs": {
		"en": "No links yet. Use + Add Link.",
		"ru": "Ссылок пока нет. Нажмите + Ссылка."
	},
	"ref_badge_sheets": {
		"en": "Sheets",
		"ru": "Sheets"
	},
	"ref_badge_docs": {
		"en": "Docs",
		"ru": "Docs"
	},
	"ref_badge_youtube": {
		"en": "YouTube",
		"ru": "YouTube"
	},
	"ref_badge_github": {
		"en": "GitHub",
		"ru": "GitHub"
	},
	"ref_badge_miro": {
		"en": "Miro",
		"ru": "Miro"
	},
	"ref_badge_web": {
		"en": "Web",
		"ru": "Web"
	},
	"sc_find_navigator": {
		"en": "Focus sequence navigator search (expands navigator)",
		"ru": "Поиск в навигаторе сцен (раскрывает панель)"
	},
	"script_find_ph": {
		"en": "Find in beat...",
		"ru": "Найти в бите..."
	},
	"script_find_replace_ph": {
		"en": "Replace with...",
		"ru": "Заменить на..."
	},
	"script_find_prev_tip": {
		"en": "Previous match (Shift+Enter)",
		"ru": "Предыдущее совпадение (Shift+Enter)"
	},
	"script_find_next_tip": {
		"en": "Next match (Enter)",
		"ru": "Следующее совпадение (Enter)"
	},
	"script_find_case_tip": {
		"en": "Match case",
		"ru": "Учитывать регистр"
	},
	"script_find_close_tip": {
		"en": "Close find bar (Esc)",
		"ru": "Закрыть поиск (Esc)"
	},
	"script_find_replace_btn": {
		"en": "Replace",
		"ru": "Заменить"
	},
	"script_find_replace_all_btn": {
		"en": "Replace All",
		"ru": "Заменить все"
	},
	"script_find_count_fmt": {
		"en": "%d / %d",
		"ru": "%d / %d"
	}
}
