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
	"script_export_md": {"en": "Export .md", "ru": "Экспорт .md"},
	"script_export_html": {"en": "Export HTML/PDF", "ru": "Экспорт HTML/PDF"},
	"script_comments_lbl": {"en": "Beat Notes & Comments", "ru": "Заметки и комментарии"},
	"script_ai_draft_btn": {"en": "AI Draft Scene", "ru": "Черновик ИИ"},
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
		"en": "Shortcuts: Ctrl+Z Undo | Ctrl+Y / Ctrl+Shift+Z Redo",
		"ru": "Клавиши: Ctrl+Z Отмена | Ctrl+Y / Ctrl+Shift+Z Повтор"
	},
	"history_confirm_clear": {
		"en": "Clear all earlier history snapshots and keep only current state?",
		"ru": "Удалить все прошлые снимки истории и оставить только текущее состояние?"
	},
	"history_initial_state": {"en": "Initial State", "ru": "Начальное состояние"},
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
		"en": "Shift+Click: range | Ctrl+Click: toggle",
		"ru": "Shift+Клик: диапазон | Ctrl+Клик: выбор"
	},
	"script_credit_lbl": {"en": "Credit:", "ru": "Авторство:"},
	"script_author_lbl": {"en": "Author:", "ru": "Автор:"},
	"script_author_ph": {"en": "Author name...", "ru": "Имя автора..."},
	"fetch_models_btn": {"en": "Fetch Models", "ru": "Загрузить модели"},
	"fetching_models_msg": {
		"en": "Fetching live Gemini models...",
		"ru": "Загрузка списка моделей Gemini..."
	},
	"fetched_models_fmt": {
		"en": "Loaded %d live models.",
		"ru": "Загружено моделей: %d."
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
	}
}
