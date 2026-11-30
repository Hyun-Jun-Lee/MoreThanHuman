"""발행 주제에 저장할 대화 방향과 첫 질문을 검증해요."""

from shared.language_prompt_policy import format_topic_prep_priorities
from shared.language import LanguageCode


DIRECTION_VALUES = ("CASUAL_CHAT", "DEBATE", "EXPLANATION_PRACTICE")


def _uses_language(value: str, language: str) -> bool:
    has_korean = any("가" <= char <= "힣" for char in value)
    has_english = any("a" <= char.lower() <= "z" for char in value)
    return has_korean if language == "ko" else has_english and not has_korean


def validate_prepared_directions(value: object, native: str, target: str) -> list[dict]:
    """방향 3개와 각 방향의 질문·번역 3개가 모두 완전해야 해요."""
    if not isinstance(value, dict) or not isinstance(value.get("directions"), list):
        raise ValueError("invalid_prepared_directions")
    raw = value["directions"]
    if len(raw) != 3 or {item.get("direction") for item in raw if isinstance(item, dict)} != set(DIRECTION_VALUES):
        raise ValueError("invalid_prepared_directions")
    normalized = []
    seen_questions = set()
    for item in raw:
        if not isinstance(item, dict):
            raise ValueError("invalid_prepared_directions")
        title, description = item.get("title"), item.get("description")
        questions, translations = item.get("first_questions"), item.get("first_question_translations")
        if (not isinstance(title, str) or not 2 <= len(title.strip()) <= 100
                or not isinstance(description, str) or not 2 <= len(description.strip()) <= 300
                or not _uses_language(title, native) or not _uses_language(description, native)
                or not isinstance(questions, list) or len(questions) != 3
                or not isinstance(translations, list) or len(translations) != 3):
            raise ValueError("invalid_prepared_directions")
        clean_questions = []
        clean_translations = []
        for question, translation in zip(questions, translations):
            if not isinstance(question, str) or not isinstance(translation, str):
                raise ValueError("invalid_prepared_directions")
            question, translation = " ".join(question.split()), " ".join(translation.split())
            key = question.casefold()
            if (not 8 <= len(question) <= 180 or not question.endswith(("?", "？"))
                    or not _uses_language(question, target) or key in seen_questions
                    or not 2 <= len(translation) <= 300 or not _uses_language(translation, native)
                    or any(token in text for text in (question, translation) for token in ("http://", "https://", "@"))):
                raise ValueError("invalid_prepared_directions")
            seen_questions.add(key)
            clean_questions.append(question)
            clean_translations.append(translation)
        normalized.append({
            "direction": item["direction"], "title": title.strip(),
            "description": description.strip(), "first_questions": clean_questions,
            "first_question_translations": clean_translations,
        })
    return normalized


def validate_prepared_card(value: object, native: str, target: str) -> dict:
    if not isinstance(value, dict) or not isinstance(value.get("summary"), str):
        raise ValueError("invalid_prepared_card")
    summary = " ".join(value["summary"].split())
    if not 8 <= len(summary) <= 1000 or not _uses_language(summary, native):
        raise ValueError("invalid_prepared_card")
    return {
        "summary": summary,
        "directions": validate_prepared_directions(value, native, target),
    }


def preparation_priorities(target: str) -> str:
    return format_topic_prep_priorities(
        LanguageCode.ENGLISH if target == "en" else LanguageCode.KOREAN
    )
