extends Node
## Dynamic locale switching, cultural currency/unit formatting, RTL helpers,
## and resilient runtime translation loading for *72 Horas* (`BR 72`).
##
## Registered as Autoload singleton `LocalizationManager`.

signal locale_changed(new_locale: String)

const SUPPORTED_LOCALES: Array[String] = ["pt_BR", "en", "es"]
const DEFAULT_LOCALE: String = "pt_BR"
const RTL_LOCALES: Array[String] = ["ar", "he", "fa", "ur"]
const CSV_PATH: String = "res://localization/translations.csv"
const TRANSLATION_RES_TEMPLATE: String = "res://localization/translations.%s.translation"

const _COMMA_DECIMAL_LOCALES: Array[String] = ["pt_BR", "pt", "es"]

var _translations_loaded: bool = false


func _ready() -> void:
	ensure_translations_loaded()
	var initial_locale: String = _normalize_locale(TranslationServer.get_locale())
	TranslationServer.set_locale(initial_locale)


## Ensures all supported locale tables are registered in `TranslationServer`.
## Loads compiled `.translation` resources when available, falling back to
## runtime RFC 4180 CSV parsing of `res://localization/translations.csv`.
func ensure_translations_loaded() -> void:
	if _translations_loaded and _all_supported_locales_loaded():
		return

	for locale_code: String in SUPPORTED_LOCALES:
		if _is_locale_loaded(locale_code):
			continue
		var compiled_path: String = TRANSLATION_RES_TEMPLATE % locale_code
		if ResourceLoader.exists(compiled_path):
			var loaded_res: Resource = ResourceLoader.load(compiled_path)
			if loaded_res is Translation:
				TranslationServer.add_translation(loaded_res as Translation)

	if not _all_supported_locales_loaded():
		_load_translations_from_csv(CSV_PATH)

	_translations_loaded = _all_supported_locales_loaded()


## Switches the active `TranslationServer` locale and emits `locale_changed`.
func set_locale(locale_code: String) -> void:
	ensure_translations_loaded()
	var normalized: String = _normalize_locale(locale_code)
	TranslationServer.set_locale(normalized)
	locale_changed.emit(normalized)


## Returns the currently active locale code.
func get_locale() -> String:
	return TranslationServer.get_locale()


## Cycles through `SUPPORTED_LOCALES` in order (`pt_BR` -> `en` -> `es` -> `pt_BR`)
## and returns the newly selected locale code.
func cycle_locale() -> String:
	var current: String = _normalize_locale(get_locale())
	var idx: int = SUPPORTED_LOCALES.find(current)
	var next_idx: int = (idx + 1) % SUPPORTED_LOCALES.size()
	var next_locale: String = SUPPORTED_LOCALES[next_idx]
	set_locale(next_locale)
	return next_locale


## Returns the native display label for `locale_code` (or current locale if empty).
func get_locale_display_name(locale_code: String = "") -> String:
	var target: String = _normalize_locale(locale_code if not locale_code.is_empty() else get_locale())
	match target:
		"pt_BR":
			return tr("UI_LANG_PT_BR")
		"en":
			return tr("UI_LANG_EN")
		"es":
			return tr("UI_LANG_ES")
		_:
			return target


## Returns true if `locale_code` (or the current locale if empty) uses Right-to-Left layout.
func is_rtl_locale(locale_code: String = "") -> bool:
	var target: String = locale_code if not locale_code.is_empty() else get_locale()
	for rtl_prefix: String in RTL_LOCALES:
		if target == rtl_prefix or target.begins_with(rtl_prefix + "_"):
			return true
	return false


## Formats a BRL currency amount respecting locale decimal separator (`UI_CURRENCY_BRL`).
func format_currency(amount_brl: float) -> String:
	var formatted_num: String = _format_decimal(amount_brl, 2)
	return tr("UI_CURRENCY_BRL").format({"value": formatted_num})


## Formats a weight in kilograms using `UI_UNIT_KG`.
func format_weight_kg(weight_kg: float) -> String:
	var formatted_num: String = _format_decimal(weight_kg, 1)
	return tr("UI_UNIT_KG").format({"value": formatted_num})


## Alias for `format_weight_kg(kg)`.
func format_weight(kg: float) -> String:
	return format_weight_kg(kg)


## Formats a liquid volume in liters using `UI_UNIT_LITERS`.
func format_liters(liters: float) -> String:
	var formatted_num: String = _format_decimal(liters, 1)
	return tr("UI_UNIT_LITERS").format({"value": formatted_num})


## Formats a duration in minutes into localized hours/minutes (`UI_DURATION_HM` / `UI_DURATION_M`).
func format_duration_minutes(total_minutes: int) -> String:
	var safe_minutes: int = maxi(0, total_minutes)
	var hours: int = int(safe_minutes / 60)
	var mins: int = safe_minutes % 60
	if hours > 0:
		return tr("UI_DURATION_HM").format({"hours": hours, "mins": "%02d" % mins})
	return tr("UI_DURATION_M").format({"mins": mins})


## Alias for `format_duration_minutes(minutes)`.
func format_duration(minutes: int) -> String:
	return format_duration_minutes(minutes)


func _format_decimal(value: float, decimals: int) -> String:
	var format_spec: String = "%%.%df" % decimals
	var formatted_num: String = format_spec % value
	if _uses_comma_decimal():
		formatted_num = formatted_num.replace(".", ",")
	return formatted_num


func _uses_comma_decimal() -> bool:
	var current: String = get_locale()
	for prefix: String in _COMMA_DECIMAL_LOCALES:
		if current == prefix or current.begins_with(prefix + "_"):
			return true
	return false


func _normalize_locale(locale_code: String) -> String:
	if locale_code.is_empty():
		return DEFAULT_LOCALE
	if SUPPORTED_LOCALES.has(locale_code):
		return locale_code
	var lower: String = locale_code.to_lower()
	if lower.begins_with("pt"):
		return "pt_BR"
	if lower.begins_with("en"):
		return "en"
	if lower.begins_with("es"):
		return "es"
	return DEFAULT_LOCALE


func _is_locale_loaded(locale_code: String) -> bool:
	var loaded: PackedStringArray = TranslationServer.get_loaded_locales()
	return loaded.has(locale_code)


func _all_supported_locales_loaded() -> bool:
	for locale_code: String in SUPPORTED_LOCALES:
		if not _is_locale_loaded(locale_code):
			return false
	return true


func _load_translations_from_csv(csv_path: String) -> void:
	if not FileAccess.file_exists(csv_path):
		push_warning("LocalizationManager: CSV file not found at '%s'." % csv_path)
		return

	var file: FileAccess = FileAccess.open(csv_path, FileAccess.READ)
	if file == null:
		push_warning("LocalizationManager: Failed to open '%s'." % csv_path)
		return

	var header: PackedStringArray = file.get_csv_line()
	if header.size() < 2:
		file.close()
		return

	var translations_by_col: Dictionary = {}
	for col_idx: int in range(1, header.size()):
		var col_locale: String = header[col_idx].strip_edges()
		if col_locale.is_empty() or _is_locale_loaded(col_locale):
			continue
		var trans: Translation = Translation.new()
		trans.locale = col_locale
		translations_by_col[col_idx] = trans

	if translations_by_col.is_empty():
		file.close()
		return

	while not file.eof_reached():
		var row: PackedStringArray = file.get_csv_line()
		if row.size() < 2:
			continue
		var key: String = row[0].strip_edges()
		if key.is_empty():
			continue
		for col_idx: int in translations_by_col.keys():
			if col_idx < row.size():
				var trans: Translation = translations_by_col[col_idx] as Translation
				trans.add_message(StringName(key), StringName(row[col_idx]))

	file.close()

	for trans: Translation in translations_by_col.values():
		TranslationServer.add_translation(trans)
