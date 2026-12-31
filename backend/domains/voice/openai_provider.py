"""
OpenAI Voice Provider
"""
import httpx

from config import get_settings
from domains.voice.provider import VoiceProvider
from domains.voice.schemas import VoiceSynthesisResult, VoiceTranscriptionResult
from shared.exceptions import AppException, ExternalAPIException, RateLimitException

settings = get_settings()


class OpenAIVoiceProvider(VoiceProvider):
    """OpenAI Audio API Provider"""

    def __init__(self, http_client: httpx.AsyncClient, *, voice: str | None = None, speed: float | None = None):
        self.http_client = http_client
        self.api_key = settings.openai_api_key
        self.voice = voice or settings.tts_voice
        self.speed = settings.tts_speed if speed is None else speed
        self.transcriptions_url = "https://api.openai.com/v1/audio/transcriptions"
        self.speech_url = "https://api.openai.com/v1/audio/speech"

    def _headers(self) -> dict[str, str]:
        if not self.api_key:
            raise AppException("OPENAI_API_KEY is required for voice features.")
        return {"Authorization": f"Bearer {self.api_key}"}

    async def transcribe_audio(
        self,
        *,
        filename: str,
        content_type: str,
        audio_bytes: bytes,
        language: str | None = None,
        prompt: str | None = None,
    ) -> VoiceTranscriptionResult:
        """OpenAI STT API 호출"""
        files = {"file": (filename, audio_bytes, content_type)}
        data = {"model": settings.stt_model}
        if language:
            data["language"] = language
        if prompt:
            data["prompt"] = prompt

        try:
            response = await self.http_client.post(
                self.transcriptions_url,
                headers=self._headers(),
                files=files,
                data=data,
                timeout=settings.voice_provider_timeout_seconds,
            )
            response.raise_for_status()
            payload = response.json()
            return VoiceTranscriptionResult(text=str(payload.get("text", "")))
        except httpx.HTTPStatusError as e:
            status_code = e.response.status_code if e.response is not None else None
            if status_code == 429:
                raise RateLimitException(
                    "STT provider rate limit reached. Please try again later.",
                    details={"provider": self.get_provider_name()},
                )
            raise ExternalAPIException(
                "OpenAI transcription failed.",
                details={"provider": self.get_provider_name(), "status_code": status_code},
            )
        except httpx.HTTPError as e:
            raise ExternalAPIException(
                "OpenAI transcription failed.",
                details={"provider": self.get_provider_name(), "error_type": type(e).__name__},
            )

    async def synthesize_speech(self, *, text: str) -> VoiceSynthesisResult:
        """OpenAI TTS API 호출"""
        try:
            response = await self.http_client.post(
                self.speech_url,
                headers={**self._headers(), "Content-Type": "application/json"},
                json={
                    "model": settings.tts_model,
                    "voice": self.voice,
                    "input": text,
                    "response_format": settings.tts_response_format,
                    "speed": self.speed,
                },
                timeout=settings.voice_provider_timeout_seconds,
            )
            response.raise_for_status()
            return VoiceSynthesisResult(
                audio_bytes=response.content,
                content_type=response.headers.get(
                    "content-type",
                    f"audio/{settings.tts_response_format}",
                ),
                format=settings.tts_response_format,
            )
        except httpx.HTTPStatusError as e:
            status_code = e.response.status_code if e.response is not None else None
            if status_code == 429:
                raise RateLimitException(
                    "TTS provider rate limit reached. Please try again later.",
                    details={"provider": self.get_provider_name()},
                )
            raise ExternalAPIException(
                "OpenAI speech synthesis failed.",
                details={"provider": self.get_provider_name(), "status_code": status_code},
            )
        except httpx.HTTPError as e:
            raise ExternalAPIException(
                "OpenAI speech synthesis failed.",
                details={"provider": self.get_provider_name(), "error_type": type(e).__name__},
            )

    def get_provider_name(self) -> str:
        """Provider 이름 반환"""
        return "openai"
