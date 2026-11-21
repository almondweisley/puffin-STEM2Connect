import logging
import time
from functools import lru_cache
from pathlib import Path

import httpx
from django.conf import settings
from google import genai
from google.genai import errors, types

logger = logging.getLogger(__name__)

TIMEOUT_SECONDS = 60
PROMPTS_DIR = Path(__file__).resolve().parent / "prompts"
BUSY_MESSAGE = "The AI is busy right now. Please try again in a minute."
BLOCKED_MESSAGE = "The AI can't answer this question. Try rewording it or asking about a different topic."
MAX_ROUNDS = 2  # try the models, wait, then try them once more
RETRY_DELAY_SECONDS = 2
# Finish reasons that mean Gemini refused to answer (retrying will not help).
BLOCKED_FINISH_REASONS = {"SAFETY", "PROHIBITED_CONTENT", "BLOCKLIST", "SPII", "IMAGE_SAFETY"}


class AIUnavailableError(Exception):
    """Gemini couldn't answer. The message is safe to show to the student."""


class AIBlockedError(AIUnavailableError):
    """Gemini refused to answer this input. Retrying will not help."""


def load_prompt(name):
    return (PROMPTS_DIR / f"{name}.txt").read_text(encoding="utf-8")


@lru_cache(maxsize=1)
def _get_client():
    if not settings.GEMINI_API_KEY:
        raise RuntimeError("GEMINI_API_KEY is not set in .env")
    return genai.Client(
        api_key=settings.GEMINI_API_KEY,
        http_options=types.HttpOptions(timeout=TIMEOUT_SECONDS * 1000),
    )


def _models_to_try():
    models = [settings.GEMINI_MODEL, settings.GEMINI_FALLBACK_MODEL]
    return [m for i, m in enumerate(models) if m and m not in models[:i]]


def _log_failure(model, exc):
    """Record why a model failed. Never log the prompt or the student's text."""
    logger.warning("Gemini model %s failed: %s: %s", model, type(exc).__name__, str(exc)[:200])


def _reason_name(reason):
    """The name of a Gemini reason (an enum in the real SDK, a string in tests)."""
    if reason is None:
        return ""
    return getattr(reason, "name", None) or str(reason)


def _block_reason(response):
    """Why Gemini refused to answer, or '' if it simply returned nothing."""
    feedback = getattr(response, "prompt_feedback", None)
    reason = _reason_name(getattr(feedback, "block_reason", None))
    if reason:
        return reason
    for candidate in getattr(response, "candidates", None) or []:
        reason = _reason_name(getattr(candidate, "finish_reason", None))
        if reason in BLOCKED_FINISH_REASONS:
            return reason
    return ""


def generate(contents, system_instruction=None, json_output=False, temperature=None):
    """Send `contents` to Gemini and return the reply as text."""
    config_options = {}
    if system_instruction:
        config_options["system_instruction"] = system_instruction
    if json_output:
        config_options["response_mime_type"] = "application/json"
    if temperature is not None:
        config_options["temperature"] = temperature
    config = types.GenerateContentConfig(**config_options)

    last_error = None
    for attempt in range(MAX_ROUNDS):
        overloaded = False  # did a model fail only because Google was busy?
        for model in _models_to_try():
            try:
                response = _get_client().models.generate_content(
                    model=model, contents=contents, config=config
                )
            except errors.ServerError as exc:
                _log_failure(model, exc)
                last_error = exc
                overloaded = True
                continue
            except errors.ClientError as exc:
                if exc.code == 429:
                    _log_failure(model, exc)
                    last_error = exc
                    overloaded = True
                    continue
                raise
            except httpx.TimeoutException as exc:
                _log_failure(model, exc)
                last_error = exc
                continue

            text = (response.text or "").strip()
            if text:
                return text

            blocked = _block_reason(response)
            if blocked:
                logger.warning("Gemini model %s refused to answer: %s", model, blocked)
                raise AIBlockedError(BLOCKED_MESSAGE)

            reason = ""
            if getattr(response, "candidates", None):
                reason = f" (finish reason: {_reason_name(response.candidates[0].finish_reason)})"
            last_error = RuntimeError(f"{model} returned an empty reply{reason}")
            _log_failure(model, last_error)

        if not overloaded or attempt == MAX_ROUNDS - 1:
            break
        time.sleep(RETRY_DELAY_SECONDS)

    raise AIUnavailableError(BUSY_MESSAGE) from last_error


def ocr_image(image_bytes, mime_type):
    """Return the text in an image ('' if there is none)."""
    image = types.Part.from_bytes(data=image_bytes, mime_type=mime_type)
    text = generate([image], system_instruction=load_prompt("ocr"))
    return "" if text == "NO_TEXT" else text