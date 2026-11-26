extends Node
## Dynamic locale switching, cultural currency/unit formatting, and RTL helpers.
##
## Registered as Autoload singleton `LocalizationManager`.
## Full formatting and CSV/locale logic is implemented in Stage 2 (Trilha 2E / T2E.1).

signal locale_changed(new_locale: String)

const SUPPORTED_LOCALES: Array[String] = ["pt_BR", "en", "es"]
const DEFAULT_LOCALE: String = "pt_BR"
const RTL_LOCALES: Array[String] = ["ar", "he", "fa", "ur"]


## Switches the active `TranslationServer` locale and emits `locale_changed`.
func set_locale(locale_code: String) -> void:
	TranslationServer.set_locale(locale_code)
	locale_changed.emit(locale_code)


## Returns the currently active locale code.
func get_locale() -> String:
	return TranslationServer.get_locale()


## Returns true if `locale_code` (or the current locale if empty) uses Right-to-Left layout.
func is_rtl_locale(locale_code: String = "") -> bool:
	var target: String = locale_code if not locale_code.is_empty() else get_locale()
	for rtl_prefix: String in RTL_LOCALES:
		if target == rtl_prefix or target.begins_with(rtl_prefix + "_"):
			return true
	return false


## Formats a BRL currency amount respecting locale decimal separator (`UI_CURRENCY_BRL`).
func format_currency(amount_brl: float) -> String:
	var formatted_num: String = "%.2f" % amount_brl
	if get_locale() in ["pt_BR", "es"]:
		formatted_num = formatted_num.replace(".", ",")
	return tr("UI_CURRENCY_BRL").format({"value": formatted_num})


## Formats a weight in kilograms using `UI_UNIT_KG`.
func format_weight_kg(weight_kg: float) -> String:
	var formatted_num: String = "%.1f" % weight_kg
	if get_locale() in ["pt_BR", "es"]:
		formatted_num = formatted_num.replace(".", ",")
	return tr("UI_UNIT_KG").format({"value": formatted_num})


## Formats a liquid volume in liters using `UI_UNIT_LITERS`.
func format_liters(liters: float) -> String:
	var formatted_num: String = "%.1f" % liters
	if get_locale() in ["pt_BR", "es"]:
		formatted_num = formatted_num.replace(".", ",")
	return tr("UI_UNIT_LITERS").format({"value": formatted_num})


## Formats a duration in minutes into localized hours/minutes (`UI_DURATION_HM` / `UI_DURATION_M`).
func format_duration_minutes(total_minutes: int) -> String:
	var hours: int = int(total_minutes / 60)
	var mins: int = total_minutes % 60
	if hours > 0:
		return tr("UI_DURATION_HM").format({"hours": hours, "mins": mins})
	return tr("UI_DURATION_M").format({"mins": mins})
