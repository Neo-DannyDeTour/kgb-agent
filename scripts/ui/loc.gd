## Static EN/RU localization dictionary and lookup helper for all UI chrome.
class_name Loc
extends RefCounted

## Additional v2 tab/feature localization keys loaded from [LocV2].
const LocV2Cls = preload("res://scripts/ui/loc_v2.gd")

## Bilingual translation table (`key -> {"en": String, "ru": String}`).
const STRINGS: Dictionary = {
	"app_title": {
		"en": "KGB Narrative Studio",
		"ru": "КГБ Студия"
	},
	"tab_projects": {
		"en": "Projects",
		"ru": "Проекты"
	},
	"no_active_project": {
		"en": "No Project",
		"ru": "Нет проекта"
	},
	"active_project_prefix": {
		"en": "Project",
		"ru": "Проект"
	},
	"projects_new_hdr": {
		"en": "New Project",
		"ru": "Новый проект"
	},
	"project_title_lbl": {
		"en": "Title:",
		"ru": "Название:"
	},
	"project_title_ph": {
		"en": "Project title (e.g. Ravenholm Escape)...",
		"ru": "Название проекта (напр., Побег из Рейвенхольма)..."
	},
	"project_acts_lbl": {
		"en": "Acts:",
		"ru": "Акты:"
	},
	"project_cols_lbl": {
		"en": "Cols/Act:",
		"ru": "Кол./акт:"
	},
	"project_rows_lbl": {
		"en": "Rows:",
		"ru": "Строк:"
	},
	"project_premise_lbl": {
		"en": "Premise / Logline:",
		"ru": "Завязка / логлайн:"
	},
	"project_premise_ph": {
		"en": "Core conflict, setting hook, or 1-sentence pitch...",
		"ru": "Основной конфликт, крючок сеттинга или питч в 1 фразу..."
	},
	"create_open_project_btn": {
		"en": "Create & Open Project",
		"ru": "Создать и открыть проект"
	},
	"recent_projects_hdr": {
		"en": "Recent Projects & History",
		"ru": "Недавние проекты и история"
	},
	"open_btn": {
		"en": "Open",
		"ru": "Открыть"
	},
	"duplicate_btn": {
		"en": "Duplicate",
		"ru": "Дублировать"
	},
	"delete_btn": {
		"en": "Delete",
		"ru": "Удалить"
	},
	"export_gdd_btn": {
		"en": "Export 1-Page GDD",
		"ru": "Экспорт 1-стр. GDD"
	},
	"no_projects_hint": {
		"en": "No projects yet. Create a new project on the left to begin.",
		"ru": "Проектов пока нет. Создайте новый проект слева, чтобы начать."
	},
	"confirm_delete_project": {
		"en": "Delete this project? This cannot be undone.",
		"ru": "Удалить этот проект? Это действие нельзя отменить."
	},
	"tab_beat_studio": {
		"en": "Beat Studio",
		"ru": "Биты"
	},
	"tab_55_beats": {
		"en": "55 Beats",
		"ru": "55 битов"
	},
	"tab_propp_lab": {
		"en": "Propp Lab",
		"ru": "Пропп"
	},
	"tab_frameworks_craft": {
		"en": "Frameworks & Craft",
		"ru": "Структуры"
	},
	"tab_settings": {
		"en": "Settings",
		"ru": "Настройки"
	},
	"lang_btn_prefix": {
		"en": "Lang",
		"ru": "Язык"
	},
	"status_ollama_ok": {
		"en": "Ollama connected",
		"ru": "Ollama подключена"
	},
	"status_ollama_err": {
		"en": "Ollama disconnected",
		"ru": "Ollama не подключена"
	},
	"status_ollama_no_model": {
		"en": "Ollama connected, no active model installed. Click to pull a model in AI Settings",
		"ru": "Ollama подключена, активная модель не установлена. Нажмите, чтобы скачать модель"
	},
	"status_gemini_ok": {
		"en": "Google AI Studio key ready",
		"ru": "Ключ Google AI Studio готов"
	},
	"status_gemini_err": {
		"en": "Google AI Studio API key missing",
		"ru": "Отсутствует ключ Google AI Studio"
	},
	"status_streaming": {
		"en": "AI generation in progress...",
		"ru": "Идёт генерация ИИ..."
	},
	"stage_1_btn": {
		"en": "1. Beats & Table",
		"ru": "1. Биты и таблица"
	},
	"stage_2_btn": {
		"en": "2. World, Mission & Macros",
		"ru": "2. Мир, миссия и макрос"
	},
	"stage_3_btn": {
		"en": "3. Review & Write",
		"ru": "3. Промпт и генерация"
	},
	"beats_count_lbl": {
		"en": "Beats:",
		"ru": "Биты:"
	},
	"merge_pct_lbl": {
		"en": "Merge%:",
		"ru": "Слияние%:"
	},
	"roll_beats_btn": {
		"en": "Roll Beats",
		"ru": "Бросить биты"
	},
	"add_beat_btn": {
		"en": "+ Add Beat",
		"ru": "+ Бит"
	},
	"add_5_beats_btn": {
		"en": "+5 Beats",
		"ru": "+5 битов"
	},
	"clear_btn": {
		"en": "Clear",
		"ru": "Очистить"
	},
	"hl2_template_btn": {
		"en": "HL2 30-Beat Template",
		"ru": "Шаблон HL2 (30 битов)"
	},
	"col_num": {"en": "#", "ru": "#"},
	"col_drag": {"en": "Drag", "ru": "Тащить"},
	"col_lock": {"en": "Lock", "ru": "Блок"},
	"col_beat_1": {"en": "Beat 1", "ru": "Бит 1"},
	"col_beat_2": {"en": "Beat 2 (opt)", "ru": "Бит 2 (опц.)"},
	"col_beat_3": {"en": "Beat 3 (opt)", "ru": "Бит 3 (опц.)"},
	"col_notes": {"en": "Notes", "ru": "Заметки"},
	"col_actions": {"en": "Actions", "ru": "Действия"},
	"none_option": {"en": "— None —", "ru": "— Нет —"},
	"reroll_btn": {"en": "Reroll", "ru": "Переброс"},
	"lib_btn": {"en": "Lib", "ru": "Библ."},
	"backtracking_drawer_title": {
		"en": "Backtracking #31 Modifiers (select rules to enforce):",
		"ru": "Правила бэктрекинга #31 (выберите активные):"
	},
	"approve_beats_btn": {
		"en": "Approve Beats  →",
		"ru": "Утвердить биты  →"
	},
	"world_setting_lbl": {
		"en": "World & Setting",
		"ru": "Мир и сеттинг"
	},
	"enemies_factions_lbl": {
		"en": "Enemies & Factions",
		"ru": "Враги и фракции"
	},
	"protagonist_lbl": {
		"en": "Protagonist & Mechanics",
		"ru": "Протагонист и механики"
	},
	"story_mission_lbl": {
		"en": "Existing Story / Mission Draft",
		"ru": "Черновик сюжета / миссии"
	},
	"tone_constraints_lbl": {
		"en": "Tone & Constraints",
		"ru": "Тон и ограничения"
	},
	"strict_lore_check": {
		"en": "Iterate strictly on my notes (don't invent unless asked)",
		"ru": "Строго следовать моим заметкам (не выдумывать лишнего)"
	},
	"macro_framework_lbl": {
		"en": "Macro Framework:",
		"ru": "Макроструктура:"
	},
	"macro_subtype_lbl": {
		"en": "Subtype / Variant:",
		"ru": "Подтип / Вариант:"
	},
	"macro_tooltip": {
		"en": "High-level story skeleton (Campbell, Harmon, Propp, Aristotle, etc.) "
		+ "guiding how your beat sequence escalates across acts.",
		"ru": "Верхнеуровневый каркас истории (Кэмпбелл, Хармон, Пропп, Аристотель и др.), "
		+ "задающий общую дугу эскалации битов."
	},
	"subtype_tooltip": {
		"en": "Specific cycle, dramatic situation, plot archetype, or Random selection "
		+ "within the chosen Macro Framework.",
		"ru": "Конкретный цикл, драматическая ситуация, архетип сюжета или случайный выбор "
		+ "внутри выбранной макроструктуры."
	},
	"macro_none": {"en": "None (Pure KGB)", "ru": "Нет (Чистый КГБ)"},
	"macro_random": {"en": "Random", "ru": "Случайно"},
	"macro_aristotle": {"en": "Aristotle (6 Elements)", "ru": "Аристотель (6 элементов)"},
	"accept_world_btn": {
		"en": "Accept World & Macros  →",
		"ru": "Принять мир и макрос  →"
	},
	"prompt_preview_lbl": {
		"en": "AI Prompt Preview (Editable)",
		"ru": "Предпросмотр промпта ИИ (редактируемый)"
	},
	"rebuild_prompt_btn": {
		"en": "Rebuild Prompt",
		"ru": "Пересобрать промпт"
	},
	"start_writing_btn": {
		"en": "Start Writing  →",
		"ru": "Начать генерацию  →"
	},
	"narrative_output_lbl": {
		"en": "Narrative Output",
		"ru": "Результат генерации"
	},
	"stop_btn": {"en": "Stop", "ru": "Стоп"},
	"copy_btn": {"en": "Copy", "ru": "Копировать"},
	"save_session_btn": {"en": "Save Session", "ru": "Сохранить сессию"},
	"load_session_btn": {"en": "Load Session", "ru": "Загрузить сессию"},
	"export_md_btn": {"en": "Export .md", "ru": "Экспорт .md"},
	"subtab_catalog": {"en": "55 Beats Catalog", "ru": "Каталог 55 битов"},
	"subtab_timeline": {"en": "Timeline Breakdowns", "ru": "Таймлайны разборов"},
	"subtab_sources": {"en": "Video Sources & Credits", "ru": "Источники видео"},
	"search_placeholder": {"en": "Search...", "ru": "Поиск..."},
	"all_categories": {"en": "All Categories", "ru": "Все категории"},
	"design_role_hdr": {"en": "Design Role", "ru": "Роль в дизайне"},
	"examples_hdr": {"en": "Concrete Examples", "ru": "Примеры"},
	"game_refs_hdr": {
		"en": "Analyzed Game References",
		"ru": "Референсы из разобранных игр"
	},
	"add_to_studio_btn": {
		"en": "Add to Beat Studio",
		"ru": "Добавить в студию"
	},
	"clip_prefix": {"en": "Clip", "ru": "Клип"},
	"open_yt_btn": {"en": "Open YouTube", "ru": "Открыть YouTube"},
	"play_btn": {"en": "Play", "ru": "Пуск"},
	"pause_btn": {"en": "Pause", "ru": "Пауза"},
	"loop_btn": {"en": "Loop", "ru": "Повтор"},
	"mute_btn": {"en": "Mute", "ru": "Выкл. звук"},
	"unmute_btn": {"en": "Unmute", "ru": "Вкл. звук"},
	"attach_clip_btn": {"en": "Attach Clip", "ru": "Прикрепить"},
	"no_source_btn": {"en": "No Source", "ru": "Нет источника"},
	"speed_lbl": {"en": "Speed:", "ru": "Скорость:"},
	"breakdown_lbl": {"en": "Breakdown:", "ru": "Разбор:"},
	"new_breakdown_btn": {"en": "+ New", "ru": "+ Новый"},
	"save_btn": {"en": "Save", "ru": "Сохранить"},
	"reset_btn": {"en": "Reset", "ru": "Сбросить"},
	"export_jsonl_btn": {"en": "Export JSONL", "ru": "Экспорт JSONL"},
	"yt_at_time_btn": {"en": "YouTube @ Time", "ru": "YouTube @ Время"},
	"add_at_playhead_btn": {"en": "+ Add Beat at Playhead", "ru": "+ Бит на курсор"},
	"reset_zoom_btn": {"en": "Reset Zoom", "ru": "Сброс зума"},
	"zoom_lbl": {"en": "Zoom:", "ru": "Зум:"},
	"pacing_analytics_hdr": {
		"en": "Pacing Analytics",
		"ru": "Аналитика темпа"
	},
	"subtab_propp_ref": {
		"en": "Notation & 31 Functions",
		"ru": "Нотация и 31 функция"
	},
	"subtab_propp_split": {
		"en": "Worked Examples (Split View)",
		"ru": "Примеры разбора (сплит)"
	},
	"subtab_propp_builder": {
		"en": "How to Write & Formula Builder",
		"ru": "Как писать и конструктор формул"
	},
	"clone_formula_btn": {
		"en": "Clone to Formula Builder",
		"ru": "В конструктор формул"
	},
	"send_formula_btn": {
		"en": "Send to Beat Studio",
		"ru": "Отправить в студию"
	},
	"subtab_fw_list": {
		"en": "Story Frameworks",
		"ru": "Нарративные структуры"
	},
	"subtab_craft": {
		"en": "Stranger Things & Literature Craft",
		"ru": "Stranger Things и литература"
	},
	"subtab_formalism": {
		"en": "Russian Formalists & Classics",
		"ru": "Русский формализм и классика"
	},
	"subtab_books": {
		"en": "Book Boulevard",
		"ru": "Книжный бульвар"
	},
	"use_in_studio_btn": {
		"en": "Use in Beat Studio",
		"ru": "Использовать в студии"
	},
	"general_export_hdr": {
		"en": "General & Export Settings",
		"ru": "Общие настройки и экспорт"
	},
	"md_export_dir_lbl": {
		"en": ".md Export Folder:",
		"ru": "Папка экспорта .md:"
	},
	"browse_btn": {"en": "Browse...", "ru": "Обзор..."},
	"reset_downloads_btn": {
		"en": "Reset (~/Downloads)",
		"ru": "Сброс (~/Downloads)"
	},
	"active_provider_hdr": {
		"en": "Active AI Provider & Model",
		"ru": "Активный провайдер и модель"
	},
	"beats_summary_fmt": {"en": "%d beats", "ru": "%d битов"},
	"acts_lbl": {"en": "Acts:", "ru": "Акты:"},
	"cols_per_act_lbl": {"en": "Cols/Act:", "ru": "Кол./акт:"},
	"rows_lbl": {"en": "Rows:", "ru": "Строк:"},
	"act_hdr_fmt": {"en": "Act %d", "ru": "Акт %d"},
	"clear_matrix_btn": {"en": "Clear Table", "ru": "Очистить таблицу"},
	"save_project_btn": {"en": "Save Project", "ru": "Сохранить проект"},
	"beat_bank_hdr": {
		"en": "Saved Generated Beats (Drag to Table)",
		"ru": "Банк битов (тащите в таблицу)"
	},
	"roll_to_bank_btn": {"en": "Roll to Bank", "ru": "В банк"},
	"clear_bank_btn": {"en": "Clear Bank", "ru": "Очистить банк"},
	"click_or_drop_beat": {"en": "+ Custom / Drop", "ru": "+ Свой / Бросить"},
	"edit_cell_title": {"en": "Edit Beat Slot", "ru": "Редактировать ячейку"},
	"custom_title_ph": {
		"en": "Custom beat title (optional if using KGB beats)...",
		"ru": "Своё название бита (опц., если выбраны биты КГБ)..."
	},
	"optional_kgb_lbl": {
		"en": "Optional KGB Beat Tags:",
		"ru": "Теги битов КГБ (опц.):"
	},
	"notes_ph": {"en": "Notes...", "ru": "Заметки..."},
	"edit_btn": {"en": "Edit", "ru": "Изм."},
	"all_general": {"en": "All / General", "ru": "Все / Общий"},
	"world_ph": {
		"en": "Location, era, atmosphere, rules of the world...",
		"ru": "Локация, эпоха, атмосфера, правила мира..."
	},
	"enemies_ph": {
		"en": "Antagonists, enemy types, hazards, factions...",
		"ru": "Антагонисты, типы врагов, угрозы, фракции..."
	},
	"protagonist_ph": {
		"en": "Player character, weapons, tools, traversal verbs...",
		"ru": "Герой, оружие, гаджеты, способы перемещения..."
	},
	"tone_ph": {
		"en": "Pacing, genre tone, budget/scope constraints...",
		"ru": "Темп, тон жанра, рамки и ограничения..."
	},
	"story_mission_ph": {
		"en": "Paste existing plot outline, level flow, or Propp notes...",
		"ru": "Вставьте черновик сюжета, план уровня или заметки Проппа..."
	},
	"prompt_ph": {
		"en": "Prompt assembled from Stage 1 + Stage 2 will appear here...",
		"ru": "Здесь появится промпт, собранный из этапов 1 и 2..."
	},
	"session_name_ph": {"en": "Session name...", "ru": "Имя сессии..."},
	"idle_lbl": {"en": "Idle", "ru": "Ожидание"},
	"streaming_lbl": {"en": "Streaming...", "ru": "Генерация..."},
	"thinking_lbl": {"en": "Thinking...", "ru": "Думает..."},
	"export_one_page_gdd_btn": {
		"en": "Export 1-Page GDD",
		"ru": "Экспорт 1-стр. GDD"
	},
	"status_ready": {"en": "Ready.", "ru": "Готово."},
	"status_prompt_assembled": {"en": "Prompt assembled.", "ru": "Промпт собран."},
	"status_stage1_empty": {
		"en": "Stage 1 table is empty.",
		"ru": "Таблица этапа 1 пуста."
	},
	"status_copied_fmt": {
		"en": "Copied %d characters to clipboard.",
		"ru": "Скопировано символов: %d."
	},
	"status_saved_project": {"en": "Project saved.", "ru": "Проект сохранён."},
	"status_exported_md": {
		"en": "Exported Markdown.",
		"ru": "Экспорт Markdown выполнен."
	},
	"status_gen_done": {"en": "Generation complete.", "ru": "Генерация завершена."},
	"status_gen_stopped": {"en": "Generation stopped.", "ru": "Генерация остановлена."},
	"subtab_gdd": {"en": "One-Page GDD", "ru": "Одностраничный GDD"},
	"open_source_btn": {"en": "Open Source Article", "ru": "Открыть источник"},
	"all_types": {"en": "All Types", "ru": "Все типы"},
	"all_sections": {"en": "All Sections", "ru": "Все разделы"},
	"all_statuses": {"en": "All Statuses", "ru": "Все статусы"},
	"prev_btn": {"en": "Prev", "ru": "Назад"},
	"next_btn": {"en": "Next", "ru": "Вперёд"},
	"page_fmt": {"en": "Page %d / %d", "ru": "Стр. %d / %d"},
	"matching_entries_fmt": {
		"en": "%d matching entries",
		"ru": "Найдено: %d"
	},
	"open_link_btn": {"en": "Open", "ru": "Открыть"},
	"copy_template_btn": {"en": "Copy Template", "ru": "Копировать шаблон"},
	"export_example_gdd_btn": {
		"en": "Export Example .md",
		"ru": "Экспорт примера .md"
	},
	"framework_search_ph": {
		"en": "Filter stages, situations, plots, or shapes...",
		"ru": "Поиск по этапам, ситуациям, сюжетам или формам..."
	},
	"book_search_ph": {
		"en": "Search Book Boulevard by title, author, section, or notes...",
		"ru": "Поиск по названию, автору, разделу или заметкам..."
	},
	"lock_short": {"en": "Lck", "ru": "Блк"},
	"unlock_short": {"en": "Unl", "ru": "Откр"},
	"drag_row_tip": {
		"en": "Drag row to reorder",
		"ru": "Перетащите строку для сортировки"
	},
	"source_prefix": {"en": "Source", "ru": "Источник"},
	"clip_none_fallback": {
		"en": "No clip assigned for this beat.\nDrop an MP4/WebM/GIF here to attach.",
		"ru": "Для этого бита нет клипа.\nПеретащите сюда MP4/WebM/GIF."
	},
	"video_none_readonly_yt": {
		"en": "No local video linked for this breakdown.\nUse Link Local Video or watch on YouTube.",
		"ru": (
			"Локальное видео не привязано к разбору.\n"
			+ "Нажмите «Привязать видео» или смотрите на YouTube."
		)
	},
	"video_none_readonly": {
		"en": (
			"No local video linked for this breakdown.\n"
			+ "Use Link Local Video to attach an MP4 or WebM file."
		),
		"ru": (
			"Локальное видео не привязано к разбору.\n"
			+ "Нажмите «Привязать видео», чтобы выбрать MP4 или WebM."
		)
	},
	"ffmpeg_missing_fallback": {
		"en": (
			"Inline MP4 playback is unavailable on this platform.\n"
			+ "Watch this reference clip on YouTube instead."
		),
		"ru": (
			"Встроенное воспроизведение MP4 недоступно на этой платформе.\n"
			+ "Смотрите этот референс-клип на YouTube."
		)
	},
	"clip_not_found_fmt": {
		"en": "Clip file not found:\n%s",
		"ru": "Файл клипа не найден:\n%s"
	},
	"clip_media_pack_missing_fmt": {
		"en": (
			"Optional media pack not installed (%s).\n"
			+ "Download KGB_Agent-media-pack-clips.zip from GitHub Releases and click "
			+ "Import Media Pack (.zip), or watch on YouTube below."
		),
		"ru": (
			"Дополнительный медиапак не установлен (%s).\n"
			+ "Скачайте KGB_Agent-media-pack-clips.zip с GitHub Releases и нажмите "
			+ "«Импорт медиапака (.zip)» или смотрите на YouTube ниже."
		)
	},
	"get_media_pack_btn": {"en": "Get Media Pack", "ru": "Скачать медиапак"},
	"import_media_pack_btn": {
		"en": "Import Media Pack (.zip)",
		"ru": "Импорт медиапака (.zip)"
	},
	"open_media_folder_btn": {"en": "Open Media Folder", "ru": "Открыть папку медиа"},
	"media_pack_dialog_title": {
		"en": "Import Media Pack (.zip)",
		"ru": "Импорт медиапака (.zip)"
	},
	"media_pack_dialog_ok": {"en": "Import", "ru": "Импортировать"},
	"media_pack_importing": {
		"en": "Importing media pack...",
		"ru": "Импорт медиапака..."
	},
	"media_pack_importing_fmt": {
		"en": "Importing media pack... (%s)",
		"ru": "Импорт медиапака... (%s)"
	},
	"media_pack_import_failed": {
		"en": "Could not open media pack ZIP archive.",
		"ru": "Не удалось открыть ZIP-архив медиапака."
	},
	"media_pack_import_unsafe": {
		"en": "Media pack rejected: archive contains unsafe paths.",
		"ru": "Медиапак отклонён: архив содержит небезопасные пути."
	},
	"media_pack_import_no_clips": {
		"en": "No valid MP4 clips found in the selected ZIP archive.",
		"ru": "В выбранном ZIP-архиве не найдено подходящих MP4-клипов."
	},
	"media_pack_import_limits": {
		"en": "Media pack rejected: archive exceeds safety size or file count limits.",
		"ru": "Медиапак отклонён: превышены безопасные лимиты размера или числа файлов."
	},
	"media_pack_import_write_failed": {
		"en": "Failed to write extracted clips to the media folder.",
		"ru": "Не удалось сохранить распакованные клипы в папку медиа."
	},
	"media_pack_import_done_missing_fmt": {
		"en": "Imported %s clip(s), but the selected clip is still missing.",
		"ru": "Импортировано клипов: %s, но выбранный клип всё ещё отсутствует."
	},
	"ffmpeg_init_failed": {
		"en": "Could not start inline video playback for this clip.",
		"ru": "Не удалось запустить встроенное воспроизведение клипа."
	},
	"ffmpeg_unavailable": {
		"en": "Inline video playback is unavailable on this platform.",
		"ru": "Встроенное воспроизведение видео недоступно на этой платформе."
	},
	"watch_yt_fallback_btn": {
		"en": "Watch on YouTube",
		"ru": "Смотреть на YouTube"
	},
	"select_clip_fallback": {
		"en": "Select a beat or video breakdown to play.",
		"ru": "Выберите бит или видеоразбор для показа."
	},
	"gif_converting": {
		"en": "Converting GIF to MP4 via ffmpeg...",
		"ru": "Конвертация GIF в MP4 через ffmpeg..."
	},
	"gif_convert_failed": {
		"en": "GIF conversion failed. Ensure ffmpeg is installed.",
		"ru": "Ошибка конвертации GIF. Проверьте ffmpeg."
	},
	"clip_copying": {
		"en": "Copying video clip...",
		"ru": "Копирование видеоклипа..."
	},
	"clip_import_failed": {
		"en": "Failed to import custom video clip.",
		"ru": "Не удалось импортировать пользовательский видеоклип."
	},
	"attach_dialog_title": {
		"en": "Attach Custom Video or GIF Clip",
		"ru": "Прикрепить видео или GIF-клип"
	},
	"attach_ok_btn": {"en": "Attach", "ru": "Прикрепить"},
	"no_matching_beats": {"en": "No matching beats", "ru": "Биты не найдены"},
	"adjust_filters_hint": {
		"en": "Adjust search query or category filter.",
		"ru": "Измените поисковый запрос или фильтр категории."
	},
	"custom_tag": {"en": "Custom", "ru": "Свой"},
	"yt_refs_lbl": {"en": "YT Refs:", "ru": "Ссылки YT:"},
	"videos_count_fmt": {"en": "%d videos indexed", "ru": "Видео в базе: %d"},
	"untitled_video": {"en": "Untitled Video", "ru": "Видео без названия"},
	"unknown_author": {"en": "Unknown", "ru": "Неизвестно"},
	"video_meta_fmt": {
		"en": "Author: %s  |  Duration: %ds  |  Status: %s  |  Beats: %s",
		"ru": "Автор: %s  |  Длит.: %dс  |  Статус: %s  |  Биты: %s"
	},
	"general_tag": {"en": "General", "ru": "Общее"},
	"no_breakdowns": {"en": "(No breakdowns)", "ru": "(Нет разборов)"},
	"full_video_fmt": {"en": "Full Video: %s", "ru": "Полное видео: %s"},
	"playing_local_video_fmt": {
		"en": "Playing full local video: %s",
		"ru": "Локальное видео: %s"
	},
	"video_not_local_fmt": {
		"en": "Video not local (user://videos/%s)",
		"ru": "Видео не найдено локально (user://videos/%s)"
	},
	"local_video_missing_hint": {
		"en": "Local full video missing — click YouTube @ Time or Link Local Video.",
		"ru": "Локальное видео отсутствует — нажмите YouTube @ Время или «Привязать видео»."
	},
	"local_video_missing_no_yt_hint": {
		"en": "Local full video missing — click Link Local Video to attach one.",
		"ru": "Локальное видео отсутствует — нажмите «Привязать видео»."
	},
	"link_local_video_btn": {
		"en": "Link Local Video",
		"ru": "Привязать видео"
	},
	"link_video_dialog_title": {
		"en": "Link Local Breakdown Video",
		"ru": "Привязать локальное видео разбора"
	},
	"link_video_ok_btn": {"en": "Link Video", "ru": "Привязать"},
	"linked_video_fmt": {
		"en": "Linked local video: %s",
		"ru": "Привязано локальное видео: %s"
	},
	"linking_video_copying": {
		"en": "Copying local video...",
		"ru": "Копирование локального видео..."
	},
	"link_video_failed": {
		"en": "Failed to link local video file.",
		"ru": "Не удалось привязать локальный видеофайл."
	},
	"total_beats_fmt": {"en": "Total Beats: %d", "ru": "Всего битов: %d"},
	"unique_beats_fmt": {"en": "Unique: %d / 55", "ru": "Уникальных: %d / 55"},
	"avg_pacing_fmt": {
		"en": "Avg Pacing: %.1fs / beat",
		"ru": "Средний темп: %.1fс / бит"
	},
	"assigned_lbl": {"en": "Assigned:", "ru": "Назначено:"},
	"none_paren": {"en": "(none)", "ru": "(нет)"},
	"timeline_hint": {
		"en": "Wheel: zoom | Double-click: seek",
		"ru": "Колесо: зум | Двойной клик: переход"
	},
	"entry_editor_hdr": {"en": "ENTRY EDITOR", "ru": "РЕДАКТОР МЕТКИ"},
	"start_sec_lbl": {"en": "Start (s):", "ru": "Старт (с):"},
	"end_sec_lbl": {"en": "End (s):", "ru": "Конец (с):"},
	"seek_btn": {"en": "Seek", "ru": "Перейти"},
	"label_lbl": {"en": "Label:", "ru": "Метка:"},
	"entry_label_ph": {
		"en": "Short scene or mechanic description...",
		"ru": "Краткое описание сцены или механики..."
	},
	"add_tag_btn": {"en": "+ Tag", "ru": "+ Тег"},
	"entry_notes_ph": {
		"en": "Detailed beat analysis notes...",
		"ru": "Подробные заметки разбора бита..."
	},
	"new_breakdown_title": {"en": "New Video Breakdown", "ru": "Новый видеоразбор"},
	"bd_id_ph": {"en": "Video ID (e.g. re4_village)", "ru": "ID видео (напр. re4_village)"},
	"bd_title_ph": {"en": "Video Title", "ru": "Название видео"},
	"bd_author_ph": {
		"en": "Author / Channel (e.g. Bolloxed)",
		"ru": "Автор / канал (напр. Bolloxed)"
	},
	"bd_url_ph": {
		"en": "YouTube URL (https://www.youtube.com/watch?v=...)",
		"ru": "Ссылка YouTube (https://www.youtube.com/watch?v=...)"
	},
	"bd_local_ph": {
		"en": "Optional local filename in user://videos/ (e.g. my_video.mp4)",
		"ru": "Локальный файл в user://videos/ (опц., напр. my_video.mp4)"
	},
	"bd_duration_prefix": {"en": "Duration (s): ", "ru": "Длительность (с): "},
	"created_breakdown_fmt": {
		"en": "Created custom breakdown '%s'.",
		"ru": "Создан разбор «%s»."
	},
	"saved_breakdown_fmt": {
		"en": "Saved breakdown: %s",
		"ru": "Разбор сохранён: %s"
	},
	"reset_breakdown_fmt": {
		"en": "Reset breakdown '%s' to default.",
		"ru": "Разбор «%s» сброшен к исходному."
	},
	"exported_md_fmt": {
		"en": "Exported Markdown: %s",
		"ru": "Экспорт Markdown: %s"
	},
	"jsonl_error_fmt": {
		"en": "JSONL Export Error: %s",
		"ru": "Ошибка экспорта JSONL: %s"
	},
	"jsonl_exported_fmt": {
		"en": "Exported %d records -> %s",
		"ru": "Экспортировано записей: %d -> %s"
	},
	"no_yt_url": {
		"en": "No YouTube URL configured for this breakdown.",
		"ru": "Для этого разбора не указана ссылка YouTube."
	},
	"opened_yt_fmt": {
		"en": "Opened YouTube @ %s",
		"ru": "Открыт YouTube @ %s"
	},
	"invalid_url_blocked": {
		"en": "Blocked invalid URL (only http:// and https:// links are allowed).",
		"ru": "Заблокирована некорректная ссылка (разрешены только http:// и https://)."
	},
	"new_beat_default": {"en": "New Beat", "ru": "Новый бит"},
	"archetypes_hdr": {
		"en": "7 CHARACTER ARCHETYPES",
		"ru": "7 АРХЕТИПОВ ПЕРСОНАЖЕЙ"
	},
	"notation_hdr": {
		"en": "ALGEBRAIC NOTATION GUIDE",
		"ru": "СПРАВОЧНИК АЛГЕБРАИЧЕСКОЙ НОТАЦИИ"
	},
	"propp_search_ph": {
		"en": "Search 31 Propp functions by symbol, name, or game example...",
		"ru": "Поиск по 31 функции Проппа (символ, название, пример)..."
	},
	"all_phases": {"en": "All Phases", "ru": "Все фазы"},
	"worked_example_lbl": {"en": "Worked Example:", "ru": "Пример разбора:"},
	"story_col_hdr": {
		"en": "STORY TEXT (Click a segment to sync)",
		"ru": "ТЕКСТ ИСТОРИИ (нажмите фрагмент для синхронизации)"
	},
	"formula_col_hdr": {
		"en": "PROPP ALGEBRAIC FORMULA (Click to sync)",
		"ru": "ФОРМУЛА ПРОППА (нажмите для синхронизации)"
	},
	"propp_guide_hdr": {
		"en": "HOW TO WRITE STORIES WITH PROPP ALGEBRA",
		"ru": "КАК ПИСАТЬ ИСТОРИИ ПО АЛГЕБРЕ ПРОППА"
	},
	"propp_palette_hdr": {
		"en": "CLICKABLE PROPP SYMBOL PALETTE",
		"ru": "ПАЛИТРА СИМВОЛОВ ПРОППА"
	},
	"propp_formula_ph": {
		"en": "Enter Propp formula (e.g. α γ δ A B C ↑ D E F H I K ↓ W)...",
		"ru": "Введите формулу Проппа (напр. α γ δ A B C ↑ D E F H I K ↓ W)..."
	},
	"examples_prefix_fmt": {"en": "Examples: %s", "ru": "Примеры: %s"},
	"subtypes_prefix": {"en": "Subtypes: ", "ru": "Подтипы: "},
	"game_example_prefix": {"en": "Game Example: ", "ru": "Пример из игры: "},
	"formula_prefix_fmt": {"en": "Formula: %s", "ru": "Формула: %s"},
	"step_fmt": {"en": "Step %d: %s", "ru": "Шаг %d: %s"},
	"seq_separator": {
		"en": "Sequence Separator",
		"ru": "Разделитель последовательности"
	},
	"warnings_prefix": {"en": "Warnings: ", "ru": "Предупреждения: "},
	"propp_valid_fmt": {
		"en": "Valid Propp formula (%d functions, %d KGB beats mapped).",
		"ru": "Формула Проппа верна (функций: %d, битов КГБ: %d)."
	},
	"propp_empty_hint": {
		"en": "Enter Propp symbols to generate an outline.",
		"ru": "Введите символы Проппа для построения плана."
	},
	"propp_outline_hdr": {
		"en": "Plain-English Functional Outline:",
		"ru": "Функциональный план истории:"
	},
	"propp_mapped_beats_hdr": {
		"en": "Mapped KGB 55 Beats:",
		"ru": "Сопоставленные 55 битов КГБ:"
	},
	"propp_ex_search_ph": {
		"en": "Search examples by title, Afanasyev #, Propp ref, or formula...",
		"ru": "Поиск примеров по названию, № Афанасьева, Проппу или формуле..."
	},
	"propp_cat_all": {
		"en": "All Categories",
		"ru": "Все категории"
	},
	"propp_cat_appendix": {
		"en": "Propp Appendix III (Wonder Tales)",
		"ru": "Приложение III Проппа (Волшебные сказки)"
	},
	"propp_cat_folk": {
		"en": "Non-Wonder Folk Tales",
		"ru": "Неволшебные народные сказки"
	},
	"propp_cat_modern": {
		"en": "Modern Film & Game",
		"ru": "Современное кино и игры"
	},
	"propp_genre_note_prefix": {
		"en": "Genre Note: ",
		"ru": "Жанровая заметка: "
	},
	"propp_no_matches": {
		"en": "No worked examples match the current filter.",
		"ru": "Нет примеров, соответствующих текущему фильтру."
	},
	"ollama_mode_btn": {
		"en": "Local Ollama (Private / Offline)",
		"ru": "Локальная Ollama (приватно / офлайн)"
	},
	"gemini_mode_btn": {
		"en": "Google AI Studio (Gemini)",
		"ru": "Google AI Studio (Gemini)"
	},
	"export_dir_dialog_title": {
		"en": "Select Markdown Export Directory",
		"ru": "Выберите папку для экспорта Markdown"
	},
	"select_current_folder": {
		"en": "Select Current Folder",
		"ru": "Выбрать текущую папку"
	},
	"ollama_hdr": {
		"en": "LOCAL OLLAMA & HARDWARE TIERING",
		"ru": "ЛОКАЛЬНАЯ OLLAMA И ПРОФИЛЬ ЖЕЛЕЗА"
	},
	"refresh_btn": {"en": "Refresh", "ru": "Обновить"},
	"launch_serve_btn": {
		"en": "Launch ollama serve",
		"ru": "Запустить ollama serve"
	},
	"copy_install_btn": {
		"en": "Copy Install Cmd",
		"ru": "Копировать установку"
	},
	"installed_lbl": {"en": "Installed:", "ru": "Установлено:"},
	"use_model_btn": {"en": "Use Model", "ru": "Выбрать"},
	"evict_vram_btn": {
		"en": "Evict VRAM (keep_alive: 0)",
		"ru": "Очистить VRAM (keep_alive: 0)"
	},
	"custom_pull_ph": {
		"en": "Custom Ollama tag (e.g. llama3.1:8b or qwen2.5:14b)...",
		"ru": "Свой тег Ollama (напр. llama3.1:8b или qwen2.5:14b)..."
	},
	"pull_tag_btn": {"en": "Pull Tag", "ru": "Скачать тег"},
	"cancel_pull_btn": {"en": "Cancel Pull", "ru": "Отменить"},
	"catalog_hdr": {
		"en": "TIERED NARRATIVE MODEL CATALOG",
		"ru": "КАТАЛОГ МОДЕЛЕЙ ПО УРОВНЯМ ЖЕЛЕЗА"
	},
	"gemini_hdr": {
		"en": "GOOGLE AI STUDIO (GEMINI)",
		"ru": "GOOGLE AI STUDIO (GEMINI)"
	},
	"api_key_lbl": {
		"en": "API Key (encrypted in user://secrets.cfg, or set env var):",
		"ru": "API-ключ (шифруется в user://secrets.cfg или через переменную среды):"
	},
	"api_key_env_lbl_fmt": {
		"en": "API Key (from env %s — takes precedence over saved key):",
		"ru": "API-ключ (из переменной %s — имеет приоритет над сохранённым):"
	},
	"api_key_env_ph_fmt": {
		"en": "Using %s from environment",
		"ru": "Используется %s из окружения"
	},
	"show_btn": {"en": "Show", "ru": "Показать"},
	"hide_btn": {"en": "Hide", "ru": "Скрыть"},
	"save_key_btn": {"en": "Save Key", "ru": "Сохранить ключ"},
	"model_preset_lbl": {"en": "Model Preset:", "ru": "Пресет модели:"},
	"custom_model_id_lbl": {
		"en": "Or Custom Model ID:",
		"ru": "Или свой ID модели:"
	},
	"custom_model_ph": {
		"en": "e.g. gemini-2.5-flash",
		"ru": "напр. gemini-2.5-flash"
	},
	"use_id_btn": {"en": "Use ID", "ru": "Применить ID"},
	"test_connection_btn": {
		"en": "Test Connection",
		"ru": "Проверить связь"
	},
	"not_tested_lbl": {"en": "Not tested.", "ru": "Не проверялось."},
	"gemini_tip_lbl": {
		"en": "Tip: Gemini 2.5 Pro and Gemini 2.5 Flash handle long "
		+ "IF -> BUT -> THEREFORE chains with strong adherence.",
		"ru": "Совет: Gemini 2.5 Pro и Gemini 2.5 Flash хорошо держат длинные "
		+ "цепочки IF -> BUT -> THEREFORE."
	},
	"ram_total_fmt": {"en": "%.1f GiB total", "ru": "%.1f ГиБ всего"},
	"ram_unknown": {"en": "Unknown RAM", "ru": "ОЗУ неизвестно"},
	"ram_free_fmt": {"en": " (%.1f GiB free)", "ru": " (%.1f ГиБ своб.)"},
	"hw_readout_fmt": {
		"en": "OS: %s  |  RAM: %s  |  GPU: %s  |  Tier %d",
		"ru": "ОС: %s  |  ОЗУ: %s  |  GPU: %s  |  Уровень %d"
	},
	"active_provider_fmt": {
		"en": "Active: %s / %s",
		"ru": "Активно: %s / %s"
	},
	"provider_gemini_name": {"en": "Google AI Studio", "ru": "Google AI Studio"},
	"provider_ollama_name": {"en": "Local Ollama", "ru": "Локальная Ollama"},
	"recommended_tag": {"en": " [Recommended]", "ru": " [Рекомендуется]"},
	"installed_tag": {"en": " [Installed]", "ru": " [Установлена]"},
	"tier_label_fmt": {"en": "Tier %d", "ru": "Уровень %d"},
	"use_btn": {"en": "Use", "ru": "Выбрать"},
	"pull_btn": {"en": "Pull", "ru": "Скачать"},
	"no_installed_models": {
		"en": "(No installed models detected)",
		"ru": "(Установленные модели не найдены)"
	},
	"active_model_missing_fmt": {
		"en": "(Not installed: %s)",
		"ru": "(Не установлена: %s)"
	},
	"daemon_checking": {
		"en": "Daemon: Checking...",
		"ru": "Демон: Проверка..."
	},
	"daemon_probing": {
		"en": "Daemon: Probing...",
		"ru": "Демон: Опрос..."
	},
	"daemon_connected": {
		"en": "Daemon: Connected (127.0.0.1:11434)",
		"ru": "Демон: Подключен (127.0.0.1:11434)"
	},
	"daemon_offline_fmt": {
		"en": "Daemon: Offline (%s)",
		"ru": "Демон: Не в сети (%s)"
	},
	"launched_serve_fmt": {
		"en": "Launched ollama serve (PID %d). Probing connection...",
		"ru": "Запущен ollama serve (PID %d). Проверка подключения..."
	},
	"launch_serve_err": {
		"en": "Failed to launch ollama serve. Is ollama installed?",
		"ru": "Не удалось запустить ollama serve. Установлена ли ollama?"
	},
	"copied_cmd_fmt": {"en": "Copied: %s", "ru": "Скопировано: %s"},
	"vram_evicted_msg": {
		"en": "Sent VRAM eviction (keep_alive: 0).",
		"ru": "Отправлена очистка VRAM (keep_alive: 0)."
	},
	"enter_model_tag_hint": {
		"en": "Enter a model tag first.",
		"ru": "Сначала введите тег модели."
	},
	"pulling_fmt": {"en": "Pulling %s...", "ru": "Скачивание %s..."},
	"pull_cancelled": {"en": "Pull cancelled.", "ru": "Скачивание отменено."},
	"api_key_saved": {"en": "API key saved.", "ru": "API-ключ сохранён."},
	"api_key_env_active_fmt": {
		"en": "Using %s from environment (not written to disk).",
		"ru": "Используется %s из окружения (не записывается на диск)."
	},
	"api_key_saved_env_note_fmt": {
		"en": "API key saved (note: %s env var takes precedence on startup while set).",
		"ru": "API-ключ сохранён (переменная %s имеет приоритет при запуске, пока задана)."
	},
	"testing_model_fmt": {"en": "Testing %s...", "ru": "Проверка %s..."},
	"pulled_ok_fmt": {
		"en": "Pulled %s successfully!",
		"ru": "Модель %s успешно скачана!"
	},
	"pull_failed_fmt": {
		"en": "Pull failed (%s): %s",
		"ru": "Ошибка скачивания (%s): %s"
	},
	"cat_combat": {
		"en": "Combat & Encounters",
		"ru": "Бои и столкновения"
	},
	"cat_exploration": {
		"en": "Exploration & Level Design",
		"ru": "Исследование и дизайн уровней"
	},
	"cat_onboarding": {
		"en": "Onboarding & Narrative",
		"ru": "Онбординг и нарратив"
	},
	"cat_optional": {
		"en": "Optional, Meta & Rewards",
		"ru": "Опциональное, мета и награды"
	},
	"cat_pacing": {
		"en": "Pacing, Tension & Presentation",
		"ru": "Темп, напряжение и подача"
	},
	"cat_puzzles": {
		"en": "Puzzles, Friction & Mechanics",
		"ru": "Головоломки, трение и механики"
	}
}

## Maps English beat category names to localization keys.
const CATEGORY_KEYS: Dictionary = {
	"Combat & Encounters": "cat_combat",
	"Exploration & Level Design": "cat_exploration",
	"Onboarding & Narrative": "cat_onboarding",
	"Optional, Meta & Rewards": "cat_optional",
	"Pacing, Tension & Presentation": "cat_pacing",
	"Puzzles, Friction & Mechanics": "cat_puzzles"
}


## Returns localized text for `key` in `lang` (defaults to active `DataStore.language`).
static func t(key: String, lang: String = "") -> String:
	var use_lang: String = lang
	if use_lang.is_empty():
		var loop: MainLoop = Engine.get_main_loop()
		if loop is SceneTree:
			var ds: Node = (loop as SceneTree).root.get_node_or_null(^"DataStore")
			if ds != null:
				use_lang = str(ds.get(&"language"))
		if use_lang.is_empty():
			use_lang = "en"
	var entry_var: Variant = STRINGS.get(key)
	if entry_var == null:
		entry_var = LocV2Cls.STRINGS_V2.get(key)
	if entry_var is Dictionary:
		var entry: Dictionary = entry_var
		var localized_var: Variant = entry.get(use_lang)
		if localized_var != null:
			var localized: String = str(localized_var)
			if not localized.is_empty():
				return localized
		var fallback_var: Variant = entry.get("en")
		if fallback_var != null:
			return str(fallback_var)
	return key


## Returns localized display label for a beat category string.
static func translate_category(cat: String, lang: String = "") -> String:
	var key_var: Variant = CATEGORY_KEYS.get(cat)
	if key_var != null:
		return t(str(key_var), lang)
	return cat
