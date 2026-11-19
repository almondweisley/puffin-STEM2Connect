from functools import lru_cache
from pathlib import Path

import httpx
from django.conf import settings
from google import genai
from google.genai import errors, types

TIMEOUT_SECONDS = 60
PROMPTS_DIR = Path(__file__).resolve().parent / "prompts"
BUSY_MESSAGE = "The AI is busy right now. Please try again in a minute."


class AIUnavailableError(Exception):
    """Gemini couldn't answer. The message is safe to show to the student."""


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
    for model in _models_to_try():
        try:
            response = _get_client().models.generate_content(
                model=model, contents=contents, config=config
            )
        except errors.ServerError as exc:
            last_error = exc
            continue
        except errors.ClientError as exc:
            if exc.code == 429:
                last_error = exc
                continue
            raise
        except httpx.TimeoutException as exc:
            last_error = exc
            continue

        text = (response.text or "").strip()
        if text:
            return text
        last_error = RuntimeError(f"{model} returned an empty reply")

    raise AIUnavailableError(BUSY_MESSAGE) from last_error

def ocr_image(image_bytes, mime_type):
    """Return the text in an image ('' if there is none)."""
    image = types.Part.from_bytes(data=image_bytes, mime_type=mime_type)
    text = generate([image], system_instruction=load_prompt("ocr"))
    return "" if text == "NO_TEXT" else text