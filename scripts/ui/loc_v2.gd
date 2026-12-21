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
		"en": "Shortcuts: {mod}+Z Undo | {mod}+Y / {mod}+Shift+Z Redo",
		"ru": "Клавиши: {mod}+Z Отмена | {mod}+Y / {mod}+Shift+Z Повтор"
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
		"en": "Shift+Click: range | {mod}+Click: toggle",
		"ru": "Shift+Клик: диапазон | {mod}+Клик: выбор"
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
		"en": "Reference Board & Timeline",
		"ru": "Доска референсов и таймлайн"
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
	}
}
