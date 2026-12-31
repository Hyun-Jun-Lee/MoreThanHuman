import json

import httpx
import pytest

from domains.voice import openrouter_provider as openrouter_provider_module
from domains.voice import openai_provider as openai_provider_module
from domains.voice.openai_provider import OpenAIVoiceProvider
from domains.voice.openrouter_provider import OpenRouterVoiceProvider
from shared.exceptions import AppException, ExternalAPIException, RateLimitException


class FakeAsyncClient:
    def __init__(self, response: httpx.Response):
        self.response = response
        self.calls = []

    async def __aenter__(self):
        return self

    async def __aexit__(self, exc_type, exc, traceback):
        return False

    async def post(self, url, **kwargs):
        self.calls.append({"url": url, **kwargs})
        return self.response


def make_response(status_code: int = 200, *, json_data=None, content: bytes = b"", headers=None):
    body_kwargs = {"json": json_data} if json_data is not None else {"content": content}
    return httpx.Response(
        status_code,
        headers=headers,
        request=httpx.Request("POST", "https://openrouter.ai/test"),
        **body_kwargs,
    )


@pytest.mark.asyncio
async def test_openrouter_transcribe_audio_uses_multipart_request(monkeypatch):
    fake_client = FakeAsyncClient(make_response(json_data={"text": "Hello there."}))
    monkeypatch.setattr(openrouter_provider_module.settings, "openrouter_api_key", "test-key")
    monkeypatch.setattr(
        openrouter_provider_module.settings,
        "stt_model",
        "openai/gpt-4o-mini-transcribe",
    )

    result = await OpenRouterVoiceProvider(fake_client).transcribe_audio(
        filename="speech.webm",
        content_type="audio/webm",
        audio_bytes=b"audio-bytes",
        language="en", prompt="Where to?",
    )

    assert result.text == "Hello there."
    assert fake_client.calls[0]["url"] == "https://openrouter.ai/api/v1/audio/transcriptions"
    assert fake_client.calls[0]["headers"]["Authorization"] == "Bearer test-key"
    assert fake_client.calls[0]["data"] == {"model": "openai/gpt-4o-mini-transcribe", "language": "en", "prompt": "Where to?"}
    assert fake_client.calls[0]["files"]["file"] == ("speech.webm", b"audio-bytes", "audio/webm")


@pytest.mark.asyncio
async def test_openai_transcribe_audio_sends_language_hint(monkeypatch):
    fake_client = FakeAsyncClient(make_response(json_data={"text": "I can speak English."}))
    monkeypatch.setattr(openai_provider_module.settings, "openai_api_key", "test-key")

    result = await OpenAIVoiceProvider(fake_client).transcribe_audio(
        filename="speech.webm", content_type="audio/webm", audio_bytes=b"audio-bytes",
        language="en",
    )

    assert result.text == "I can speak English."
    assert fake_client.calls[0]["data"]["language"] == "en"
    assert "prompt" not in fake_client.calls[0]["data"]


@pytest.mark.asyncio
async def test_openrouter_synthesize_speech_uses_audio_speech_endpoint(monkeypatch):
    fake_client = FakeAsyncClient(
        make_response(
            content=b"mp3-bytes",
            headers={"content-type": "audio/mpeg"},
        )
    )
    monkeypatch.setattr(openrouter_provider_module.settings, "openrouter_api_key", "test-key")
    monkeypatch.setattr(openrouter_provider_module.settings, "tts_model", "microsoft/mai-voice-2.1-flash")
    monkeypatch.setattr(openrouter_provider_module.settings, "tts_voice", "en-US-Harper:MAI-Voice-2.1-Flash")
    monkeypatch.setattr(openrouter_provider_module.settings, "tts_speed", 0.9)
    monkeypatch.setattr(openrouter_provider_module.settings, "tts_response_format", "mp3")

    result = await OpenRouterVoiceProvider(fake_client).synthesize_speech(text="Welcome back.")

    assert result.audio_bytes == b"mp3-bytes"
    assert result.content_type == "audio/mpeg"
    assert result.format == "mp3"
    assert fake_client.calls[0]["url"] == "https://openrouter.ai/api/v1/audio/speech"
    assert fake_client.calls[0]["json"] == {
        "model": "microsoft/mai-voice-2.1-flash",
        "voice": "en-US-Harper:MAI-Voice-2.1-Flash",
        "input": "Welcome back.",
        "response_format": "mp3",
        "speed": 0.9,
        "provider": {"options": {"azure": {"style": "neutral"}}},
    }


@pytest.mark.asyncio
async def test_openrouter_synthesize_speech_accepts_request_voice_and_speed(monkeypatch):
    fake_client = FakeAsyncClient(make_response(content=b"mp3", headers={"content-type": "audio/mpeg"}))
    monkeypatch.setattr(openrouter_provider_module.settings, "openrouter_api_key", "test-key")

    provider = OpenRouterVoiceProvider(
        fake_client, voice="en-AU-Isla:MAI-Voice-2.1-Flash", speed=1.25,
    )
    await provider.synthesize_speech(text="Hello")

    assert fake_client.calls[0]["json"]["voice"] == "en-AU-Isla:MAI-Voice-2.1-Flash"
    assert fake_client.calls[0]["json"]["speed"] == 1.25
    assert fake_client.calls[0]["json"]["provider"] == {"options": {"azure": {"style": "neutral"}}}


@pytest.mark.asyncio
async def test_openrouter_non_mai_voice_does_not_send_azure_style(monkeypatch):
    fake_client = FakeAsyncClient(make_response(content=b"mp3", headers={"content-type": "audio/mpeg"}))
    monkeypatch.setattr(openrouter_provider_module.settings, "openrouter_api_key", "test-key")
    monkeypatch.setattr(openrouter_provider_module.settings, "tts_model", "another/tts-model")

    await OpenRouterVoiceProvider(fake_client).synthesize_speech(text="Hello")

    assert "provider" not in fake_client.calls[0]["json"]


@pytest.mark.asyncio
async def test_openrouter_transcribe_audio_maps_rate_limit(monkeypatch):
    fake_client = FakeAsyncClient(make_response(429, json_data={"error": "rate limited"}))
    monkeypatch.setattr(openrouter_provider_module.settings, "openrouter_api_key", "test-key")

    with pytest.raises(RateLimitException, match="rate limit"):
        await OpenRouterVoiceProvider(fake_client).transcribe_audio(
            filename="speech.webm",
            content_type="audio/webm",
            audio_bytes=b"audio-bytes",
        )


@pytest.mark.asyncio
async def test_openrouter_transcribe_audio_logs_safe_details_on_http_error(monkeypatch, capsys):
    fake_client = FakeAsyncClient(
        make_response(
            400,
            json_data={"error": {"message": "Unsupported audio codec"}},
            headers={"x-generation-id": "generation-123"},
        )
    )
    monkeypatch.setattr(openrouter_provider_module.settings, "openrouter_api_key", "test-key")
    monkeypatch.setattr(
        openrouter_provider_module.settings,
        "stt_model",
        "openai/gpt-4o-mini-transcribe",
    )

    with pytest.raises(ExternalAPIException, match="OpenRouter transcription failed"):
        await OpenRouterVoiceProvider(fake_client).transcribe_audio(
            filename="speech.webm",
            content_type="audio/webm",
            audio_bytes=b"audio-bytes",
        )

    rows = [json.loads(line) for line in capsys.readouterr().out.splitlines() if line.startswith("{")]
    event = next(
        row for row in rows
        if row.get("model") == "openai/gpt-4o-mini-transcribe" and row.get("status_code") == 400
    )
    assert event["status_code"] == 400
    assert event["model"] == "openai/gpt-4o-mini-transcribe"
    assert event["input_bytes"] == 11
    assert "speech.webm" not in json.dumps(event)
    assert "generation-123" not in json.dumps(event)
    assert "Unsupported audio codec" not in json.dumps(event)
    assert "test-key" not in json.dumps(event)


@pytest.mark.asyncio
async def test_openrouter_provider_requires_api_key(monkeypatch):
    fake_client = FakeAsyncClient(make_response())
    monkeypatch.setattr(openrouter_provider_module.settings, "openrouter_api_key", "")

    with pytest.raises(AppException, match="OPENROUTER_API_KEY"):
        await OpenRouterVoiceProvider(fake_client).synthesize_speech(text="Hello.")
