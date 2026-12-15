from dataclasses import dataclass


DEFAULT_LOCALE = "en"
SUPPORTED_LOCALES = ("en", "es", "zh-Hans")


@dataclass(frozen=True)
class LanguagePreference:
    locale: str
    quality: float
    position: int


def resolve_locale(accept_language: str | None) -> str:
    if not accept_language:
        return DEFAULT_LOCALE

    preferences: list[LanguagePreference] = []
    for position, item in enumerate(accept_language.split(",")):
        language_range, *parameters = item.strip().split(";")
        quality = 1.0
        for parameter in parameters:
            key, separator, value = parameter.strip().partition("=")
            if separator and key.lower() == "q":
                try:
                    quality = float(value)
                except ValueError:
                    quality = 0.0
        if quality > 0:
            preferences.append(
                LanguagePreference(language_range, quality, position)
            )

    for preference in sorted(
        preferences,
        key=lambda item: (-item.quality, item.position),
    ):
        normalized = preference.locale.replace("_", "-").lower()
        if normalized.startswith("zh"):
            return "zh-Hans"
        if normalized.startswith("es"):
            return "es"
        if normalized.startswith("en") or normalized == "*":
            return "en"
    return DEFAULT_LOCALE
