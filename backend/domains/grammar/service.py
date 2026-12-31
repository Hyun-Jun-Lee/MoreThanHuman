"""
Grammar Service Layer
"""
import json
from typing import Protocol
from uuid import uuid4

import httpx

from config import get_grammar_model_config, get_settings
from domains.grammar.models import GrammarFeedbackModel
from domains.grammar.repository import GrammarRepository
from domains.grammar.schemas import GrammarAnalysis, GrammarFeedback, GrammarStats
from domains.llm.factory import LLMProviderFactory
from domains.llm.schemas import LLMMessage, LLMRequest
from shared.exceptions import ExternalAPIException, NotFoundException, RateLimitException
from shared.language import (
    LanguageCode,
    LearningLanguageContext,
    ensure_language_context,
    language_name,
)
from shared.language_prompt_policy import format_correction_priorities

settings = get_settings()


class MessageOwnershipRepository(Protocol):
    """메시지 소유권 검증에 필요한 저장소 인터페이스"""

    def ensure_message_belongs_to_user(self, message_id: str, user_id: str) -> None:
        """메시지가 사용자 소유가 아니면 NotFoundException을 발생시킨다."""


class GrammarService:
    """문법 서비스"""

    def __init__(
        self,
        repository: GrammarRepository,
        message_ownership_repository: MessageOwnershipRepository | None = None,
        *,
        http_client: httpx.AsyncClient | None = None,
    ):
        self.repository = repository
        self.message_ownership_repository = message_ownership_repository
        self.http_client = http_client

    async def check_grammar(
        self,
        text: str,
        previous_ai_message: str | None = None,
        language_context: LearningLanguageContext | None = None,
    ) -> GrammarFeedback:
        """
        문법 체크

        Args:
            text: 체크할 텍스트
            previous_ai_message: 바로 전 AI 메시지 (대화 맥락)

        Returns:
            문법 피드백
        """
        # LLM을 통한 문법 분석
        language_context = ensure_language_context(language_context)
        analysis = await self.analyze_grammar(text, previous_ai_message, language_context=language_context)

        return GrammarFeedback(
            id=str(uuid4()),
            message_id=str(uuid4()),  # 임시 ID, 실제로는 메시지 저장 시 설정
            original_text=text,
            corrected_text=analysis.corrected_sentence,
            has_errors=analysis.has_errors,
            status=analysis.status,
            errors=analysis.errors,
        )

    async def save_feedback(self, message_id: str, feedback: GrammarFeedback) -> str:
        """
        피드백 저장

        Args:
            message_id: 메시지 ID
            feedback: 문법 피드백

        Returns:
            저장된 피드백 ID
        """
        feedback_model = GrammarFeedbackModel(
            id=str(uuid4()),
            message_id=message_id,
            original_text=feedback.original_text,
            corrected_text=feedback.corrected_text,
            has_errors=feedback.has_errors,
            status=feedback.status,
            errors=[error.model_dump() for error in feedback.errors],
        )

        saved = self.repository.save(feedback_model)
        return saved.id

    def get_feedback(self, message_id: str, user_id: str | None = None) -> GrammarFeedback:
        """
        메시지 ID로 피드백 조회

        Args:
            message_id: 메시지 ID
            user_id: 사용자 ID. 제공되면 메시지 소유권을 먼저 확인한다.

        Returns:
            문법 피드백
        """
        if user_id and not self.message_ownership_repository:
            raise NotFoundException(f"Message {message_id} not found")
        if user_id and self.message_ownership_repository:
            self.message_ownership_repository.ensure_message_belongs_to_user(message_id, user_id)

        feedback = self.repository.find_by_message_id(message_id)
        return GrammarFeedback.model_validate(feedback)

    async def analyze_grammar(
        self,
        text: str,
        previous_ai_message: str | None = None,
        language_context: LearningLanguageContext | None = None,
    ) -> GrammarAnalysis:
        """
        LLM을 사용한 문법 분석

        Args:
            text: 분석할 텍스트
            previous_ai_message: 바로 전 AI 메시지 (대화 맥락)

        Returns:
            문법 분석 결과

        Raises:
            RateLimitException: Rate limit 도달
            ExternalAPIException: LLM API 호출 실패
        """
        # Get grammar-specific model configuration
        grammar_provider, grammar_model = get_grammar_model_config()

        # Create provider with grammar-specific settings
        provider = LLMProviderFactory.create_provider(grammar_provider, http_client=self.http_client)

        # Build prompt
        language_context = ensure_language_context(language_context)
        prompt = self.build_grammar_prompt(text, previous_ai_message, language_context=language_context)

        # Create request with grammar-specific model (최적화: 토큰 절반, 온도 낮춤)
        request = LLMRequest(
            messages=[LLMMessage(role="user", content=prompt)],
            model=grammar_model,
            max_tokens=500,  # 1000 → 500 (더 빠른 응답)
            temperature=0.1,  # 0.3 → 0.1 (더 일관되고 빠른 응답)
        )

        # Call provider
        response = await provider.chat_completion(request)
        return self.parse_grammar_response(response.content)

    def build_grammar_prompt(
        self,
        text: str,
        previous_ai_message: str | None = None,
        language_context: LearningLanguageContext | None = None,
    ) -> str:
        """
        문법 체크용 프롬프트 생성

        Args:
            text: 체크할 텍스트
            previous_ai_message: 바로 전 AI 메시지 (대화 맥락)

        Returns:
            프롬프트
        """
        language_context = ensure_language_context(language_context)
        target_name = language_name(language_context.target_language)
        feedback_name = language_name(language_context.feedback_language)
        correction_priorities = format_correction_priorities(language_context.target_language)
        context_part = ""
        if previous_ai_message:
            context_part = f"""
Context (previous AI message): "{previous_ai_message}"

IMPORTANT: Consider the conversation context when analyzing.
"""

        interpretation_rule = """First determine whether the user's own words have an interpretable meaning.
Random keystrokes or unreadable text with no recoverable meaning are uninterpretable.
For such input return status "uninterpretable", has_errors false, corrected_sentence "", and errors [].
Do not invent an answer from the previous AI message or topic. A meaningful topic change is not a grammar error.
Use context only to understand genuine ellipsis, never to replace what the user said.
For interpretable input return status "corrected" only for actual language errors, otherwise "natural".

TRANSCRIPTION UNCERTAINTY RULES (take priority over wording and naturalness corrections):
You only have text, not the original audio. You cannot verify a speech-recognition substitution.
Do not count suspected transcription mistakes as language errors or guess the intended word from context.
Preserve uncertain words, acronyms, proper names, and mixed-script terms exactly as written;
do not replace, delete, translate, or invent a spelling for them in corrected_sentence or errors.
An unfamiliar term alone does not make the whole sentence uninterpretable.
Correct only clear language errors that can be established independently of the uncertain term.
If uncertainty is the only issue in an otherwise interpretable sentence, return status "natural",
has_errors false, errors [], and corrected_sentence identical to the user's response.
Use "uninterpretable" only when the message as a whole has no recoverable meaning.
Examples:
- "Do you prefer coffee with FCC or without it?": preserve FCC; do not guess caffeine or acidity;
  return natural with no errors.
- "Hello, four years or to go?": a suspected transcription substitution alone is not a grammar error;
  preserve the input and return natural with no errors rather than guessing "for here".
- "I want 플레이트이트.": preserve the mixed-script term; do not invent "Plateate"; no errors.
- "He want FCC.": correct only "want" to "wants"; preserve FCC and report only subject-verb agreement.
"""

        if language_context.target_language == LanguageCode.KOREAN:
            return f"""Analyze the following Korean response for grammar and naturalness issues.
{context_part}
User's response: "{text}"

{interpretation_rule}

CRITICAL CORRECTION RULES:
1. The corrected sentence must stay in Korean and preserve the user's intent.
2. Check Korean-specific issues:
{correction_priorities}
3. Do not correct, mention, or create errors for Korean transcript formatting artifacts:
   - spacing differences unless they change meaning
   - punctuation, commas, periods, question marks, quotation marks, or sentence boundaries
   - fillers, hesitations, repeated words, or self-corrections that do not block meaning
   - pure spelling differences that may come from speech recognition
4. Focus Korean corrections on particles, verb endings, tense/aspect, sentence-final endings,
   honorific/formality level, natural Korean word order, and spoken phrasing.
5. Do not apply English grammar rules such as subject-verb agreement or sentence completeness to Korean.
   Omitted subjects, omitted objects, and short elliptical answers are natural when context is clear.
6. Explain issues in {feedback_name}.

Respond in JSON format:
{{
  "has_errors": true/false,
  "status": "natural"/"corrected"/"uninterpretable",
  "corrected_sentence": "fully corrected, natural Korean sentence",
  "errors": [
    {{
      "original": "incorrect part",
      "corrected": "correct part",
      "explanation": "brief explanation in {feedback_name}"
    }}
  ]
}}

If there are no errors, return has_errors: false and an empty errors array.
Keep explanations concise and helpful."""

        if language_context.target_language == LanguageCode.ENGLISH:
            return f"""Analyze the following English response for grammar errors.
{context_part}
NATURAL CONVERSATIONAL RESPONSES (Do NOT mark as errors):
- Short responses like "Went to the park" are natural replies to questions like "What did you do?"
- Elliptical answers that omit subjects/verbs when context is clear
- Casual expressions like "gonna", "wanna", "yeah", "nope" in informal conversation
- Fillers, hesitations, repeated words, and self-corrections unless they block meaning

MUST CHECK FOR THESE ERRORS:
{correction_priorities}

User's response: "{text}"

{interpretation_rule}

CRITICAL CORRECTION RULES:
1. Correct only interpretable input while preserving the user's expressed meaning; natural short answers need no correction
2. Apply the transcription uncertainty rules above before making any wording correction.
3. Do not correct, mention, or create errors for uppercase/lowercase capitalization.
   Speech transcripts may not preserve capitalization, so ignore sentence starts, "i" vs "I",
   proper nouns, names, acronyms, and titles.
4. Do not correct, mention, or create errors for transcript formatting artifacts:
   - punctuation, commas, periods, question marks, quotation marks, or hyphens
   - apostrophes or contraction spelling such as dont/don't and lets/let's
   - pure spelling differences that may come from speech recognition
   - sentence boundary formatting, run-on sentences, or comma splices caused only by missing punctuation
   - fillers, hesitations, repeated words, or self-corrections that do not block meaning
5. When writing corrected_sentence, preserve the user's original capitalization and punctuation unless the text changes
   for a non-capitalization grammar, wording, or meaning reason.
6. Fix only clear non-formatting language errors without changing the user's expressed meaning
7. Examples:
   - "what you think where is best" → "what do you think is the best" (fix question structure)
   - "other groups you know" → "what other groups do you know" (add missing question word)

Respond in JSON format:
{{
  "has_errors": true/false,
  "status": "natural"/"corrected"/"uninterpretable",
  "corrected_sentence": "fully corrected, meaningful sentence",
  "errors": [
    {{
      "original": "incorrect part",
      "corrected": "correct part",
      "explanation": "brief explanation in {feedback_name}"
    }}
  ]
}}

If there are no errors, return has_errors: false and an empty errors array.
Keep explanations concise and helpful."""

        return f"""Analyze the following {target_name} response for grammar and naturalness issues.
{context_part}
User's response: "{text}"

{interpretation_rule}

CRITICAL CORRECTION RULES:
1. The corrected sentence must stay in {target_name} and preserve the user's intent.
2. Check target-language issues:
{correction_priorities}
3. Explain issues in {feedback_name}.

Respond in JSON format:
{{
  "has_errors": true/false,
  "status": "natural"/"corrected"/"uninterpretable",
  "corrected_sentence": "fully corrected, natural {target_name} sentence",
  "errors": [
    {{
      "original": "incorrect part",
      "corrected": "correct part",
      "explanation": "brief explanation in {feedback_name}"
    }}
  ]
}}

If there are no errors, return has_errors: false and an empty errors array.
Keep explanations concise and helpful."""

    def parse_grammar_response(self, response: str) -> GrammarAnalysis:
        """
        LLM 응답 파싱

        Args:
            response: LLM 응답

        Returns:
            문법 분석 결과
        """
        try:
            # JSON 추출 (마크다운 코드 블록 제거)
            if "```json" in response:
                response = response.split("```json")[1].split("```")[0].strip()
            elif "```" in response:
                response = response.split("```")[1].split("```")[0].strip()

            data = json.loads(response)

            status = data.get("status")
            if status not in ("natural", "corrected", "uninterpretable"):
                status = "corrected" if data.get("has_errors", False) else "natural"
            if status == "uninterpretable":
                return GrammarAnalysis(status=status, has_errors=False, errors=[], corrected_sentence="")
            status = "corrected" if data.get("has_errors", False) else "natural"
            return GrammarAnalysis(
                status=status,
                has_errors=data.get("has_errors", False),
                errors=[error for error in data.get("errors", [])],
                corrected_sentence=data.get("corrected_sentence", ""),
            )
        except (json.JSONDecodeError, KeyError):
            # 파싱 실패 시 에러 없음으로 처리
            return GrammarAnalysis(
                has_errors=False, errors=[], corrected_sentence=""
            )
