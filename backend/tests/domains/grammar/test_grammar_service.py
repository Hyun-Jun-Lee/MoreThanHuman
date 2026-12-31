import pytest

from domains.grammar.service import GrammarService
from shared.language import LearningLanguageContext


class FakeGrammarRepository:
    pass


@pytest.mark.parametrize("native,target", [("ko", "en"), ("en", "ko")])
def test_transcription_uncertainty_policy_applies_to_both_learning_languages(native, target):
    service = GrammarService(FakeGrammarRepository())
    prompt = service.build_grammar_prompt(
        "He want FCC.",
        previous_ai_message="Would you like coffee?",
        language_context=LearningLanguageContext(
            native_language=native, target_language=target, feedback_language=native,
        ),
    )

    # 인식 추측으로 뜻을 바꾸거나, 불확실한 단어 때문에 확실한 문법 오류까지 놓치지 않아요.
    assert "Do not count suspected transcription mistakes as language errors" in prompt
    assert "do not replace, delete, translate, or invent a spelling" in prompt
    assert "Correct only clear language errors that can be established independently" in prompt
    assert 'correct only "want" to "wants"; preserve FCC' in prompt
    assert "corrected_sentence identical to the user's response" in prompt
    assert 'Use "uninterpretable" only when the message as a whole has no recoverable meaning' in prompt
    # 기존의 추측·삭제 지침이 새 규칙과 충돌하지 않도록 확인해요.
    assert "Should be removed entirely" not in prompt
    assert '"know" might be "now"' not in prompt
    assert "remove nonsensical" not in prompt


def test_english_grammar_prompt_keeps_current_policy_shape():
    service = GrammarService(FakeGrammarRepository())

    prompt = service.build_grammar_prompt(
        "what you think?",
        previous_ai_message="What do you think about it?",
    )

    assert "Analyze the following English response" in prompt
    assert "Subject-verb agreement" in prompt
    assert "question formation" in prompt
    assert "articles" in prompt
    assert "prepositions" in prompt
    assert "Ignore uppercase/lowercase capitalization entirely" in prompt
    assert "Ignore punctuation, contraction apostrophes, pure spelling differences" in prompt
    assert "Ignore fillers, hesitations, repeated words, and self-corrections" in prompt
    assert "Do not correct, mention, or create errors for uppercase/lowercase capitalization." in prompt
    assert "Do not correct, mention, or create errors for transcript formatting artifacts:" in prompt
    assert '"i" vs "I"' in prompt
    assert "dont/don't" in prompt


def test_korean_grammar_prompt_uses_korean_policy_and_feedback_language():
    service = GrammarService(FakeGrammarRepository())
    context = LearningLanguageContext(
        native_language="en",
        target_language="ko",
        feedback_language="en",
    )

    prompt = service.build_grammar_prompt(
        "저는 학교 가요",
        previous_ai_message="오늘 어디에 가요?",
        language_context=context,
    )

    assert "Analyze the following Korean response" in prompt
    assert "particles" in prompt
    assert "honorific" in prompt
    assert "spacing" in prompt
    assert "로/으로" in prompt
    assert "Ignore spacing, punctuation, sentence-boundary formatting" in prompt
    assert "Do not correct, mention, or create errors for Korean transcript formatting artifacts:" in prompt
    assert "fillers, hesitations, repeated words, or self-corrections" in prompt
    assert "Omitted subjects, omitted objects, and short elliptical answers" in prompt
    assert "Explain issues in English" in prompt


def test_korean_grammar_prompt_can_use_chinese_feedback_language():
    service = GrammarService(FakeGrammarRepository())
    context = LearningLanguageContext(
        native_language="zh",
        target_language="ko",
        feedback_language="zh",
    )

    prompt = service.build_grammar_prompt(
        "저는 병원 가요",
        previous_ai_message="어디가 아프세요?",
        language_context=context,
    )

    assert "Analyze the following Korean response" in prompt
    assert "Explain issues in Chinese" in prompt
    assert '"corrected_sentence"' in prompt
    assert '"errors"' in prompt


def test_uninterpretable_input_has_no_invented_correction():
    service = GrammarService(FakeGrammarRepository())
    prompt = service.build_grammar_prompt("ㅁㅇㄴㄹ", "Do you prefer to relax?")
    assert 'return status "uninterpretable"' in prompt
    assert "Do not invent an answer" in prompt
    assert "A meaningful topic change is not a grammar error" in prompt

    result = service.parse_grammar_response(
        '{"status":"uninterpretable","has_errors":true,'
        '"corrected_sentence":"I prefer to relax.","errors":[]}'
    )
    assert result.status == "uninterpretable"
    assert result.has_errors is False
    assert result.corrected_sentence == ""
    assert result.errors == []
