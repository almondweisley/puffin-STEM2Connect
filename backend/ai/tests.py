from unittest import mock

import httpx
from django.test import SimpleTestCase
from google.genai import errors

from ai import gemini_client
from ai.gemini_client import (
    BLOCKED_MESSAGE,
    BUSY_MESSAGE,
    RETRY_DELAY_SECONDS,
    AIBlockedError,
    AIUnavailableError,
)


def reply(text, finish_reason="STOP"):
    return mock.Mock(
        text=text,
        candidates=[mock.Mock(finish_reason=finish_reason)] if text else [],
        prompt_feedback=None,
    )


def cut_off(finish_reason="SAFETY"):
    """A reply with no text because Gemini stopped for this reason."""
    return mock.Mock(
        text="", candidates=[mock.Mock(finish_reason=finish_reason)], prompt_feedback=None
    )


def prompt_blocked(block_reason="SAFETY"):
    """Gemini refused the question itself, so there are no candidates."""
    return mock.Mock(
        text=None, candidates=[], prompt_feedback=mock.Mock(block_reason=block_reason)
    )


def overloaded():
    return errors.ServerError(503, {"error": {"message": "busy", "status": "UNAVAILABLE"}})


def rate_limited():
    return errors.ClientError(429, {"error": {"message": "slow down", "status": "RESOURCE_EXHAUSTED"}})


def bad_request():
    return errors.ClientError(400, {"error": {"message": "bad", "status": "INVALID_ARGUMENT"}})


class GenerateTests(SimpleTestCase):
    """generate() with a fake Gemini client: no network, no waiting."""

    def setUp(self):
        for patcher in (
            mock.patch.object(gemini_client, "_models_to_try", return_value=["primary", "fallback"]),
            mock.patch("ai.gemini_client.time.sleep"),
        ):
            patcher.start()
            self.addCleanup(patcher.stop)
        self.sleep = gemini_client.time.sleep

    def run_generate(self, *outcomes):
        """Run generate() where each Gemini call returns or raises the next outcome."""
        client = mock.Mock()
        client.models.generate_content.side_effect = list(outcomes)
        with mock.patch.object(gemini_client, "_get_client", return_value=client):
            try:
                result = gemini_client.generate("a question")
            finally:
                self.calls = client.models.generate_content.call_args_list
        return result

    def test_first_model_answers(self):
        self.assertEqual(self.run_generate(reply("hello")), "hello")
        self.assertEqual(len(self.calls), 1)
        self.sleep.assert_not_called()

    def test_reply_is_stripped(self):
        self.assertEqual(self.run_generate(reply("  hello \n")), "hello")

    def test_fallback_model_answers_when_first_is_overloaded(self):
        result = self.run_generate(overloaded(), reply("from fallback"))
        self.assertEqual(result, "from fallback")
        self.assertEqual(self.calls[1].kwargs["model"], "fallback")
        self.sleep.assert_not_called()  # same round, no waiting

    def test_second_round_answers_after_both_were_overloaded(self):
        result = self.run_generate(overloaded(), overloaded(), reply("second round"))
        self.assertEqual(result, "second round")
        self.assertEqual(len(self.calls), 3)
        self.assertEqual(self.calls[2].kwargs["model"], "primary")
        self.sleep.assert_called_once_with(RETRY_DELAY_SECONDS)

    def test_gives_up_after_two_rounds(self):
        with self.assertRaises(AIUnavailableError) as caught:
            self.run_generate(overloaded(), overloaded(), overloaded(), overloaded())
        self.assertEqual(str(caught.exception), BUSY_MESSAGE)
        self.assertNotIsInstance(caught.exception, AIBlockedError)
        self.assertEqual(len(self.calls), 4)
        self.sleep.assert_called_once_with(RETRY_DELAY_SECONDS)

    def test_rate_limit_is_retried(self):
        result = self.run_generate(rate_limited(), rate_limited(), reply("ok"))
        self.assertEqual(result, "ok")
        self.sleep.assert_called_once_with(RETRY_DELAY_SECONDS)

    def test_timeouts_are_not_retried(self):
        timeout = httpx.ReadTimeout("slow")
        with self.assertRaises(AIUnavailableError):
            self.run_generate(timeout, timeout)
        self.assertEqual(len(self.calls), 2)
        self.sleep.assert_not_called()

    def test_empty_replies_are_not_retried(self):
        with self.assertRaises(AIUnavailableError):
            self.run_generate(reply(""), reply("   "))
        self.assertEqual(len(self.calls), 2)
        self.sleep.assert_not_called()

    def test_other_client_errors_are_raised_not_swallowed(self):
        with self.assertRaises(errors.ClientError):
            self.run_generate(bad_request())
        self.assertEqual(len(self.calls), 1)  # no fallback, no retry
        self.sleep.assert_not_called()


class BlockedAnswerTests(GenerateTests.__mro__[1]):
    """A refusal is not 'busy': it must be reported as blocked, and never retried."""

    def setUp(self):
        for patcher in (
            mock.patch.object(gemini_client, "_models_to_try", return_value=["primary", "fallback"]),
            mock.patch("ai.gemini_client.time.sleep"),
        ):
            patcher.start()
            self.addCleanup(patcher.stop)
        self.sleep = gemini_client.time.sleep

    run_generate = GenerateTests.run_generate

    def test_safety_stop_raises_blocked_error_at_once(self):
        with self.assertRaises(AIBlockedError) as caught:
            self.run_generate(cut_off("SAFETY"))
        self.assertEqual(str(caught.exception), BLOCKED_MESSAGE)
        self.assertEqual(len(self.calls), 1)  # no fallback model
        self.sleep.assert_not_called()  # no retry

    def test_blocked_question_is_detected_too(self):
        with self.assertRaises(AIBlockedError):
            self.run_generate(prompt_blocked("PROHIBITED_CONTENT"))
        self.assertEqual(len(self.calls), 1)

    def test_blocked_error_is_still_an_unavailable_error(self):
        # Old code that catches AIUnavailableError (OCR, topics) keeps working.
        self.assertTrue(issubclass(AIBlockedError, AIUnavailableError))

    def test_empty_reply_with_a_normal_finish_reason_is_not_a_block(self):
        with self.assertRaises(AIUnavailableError) as caught:
            self.run_generate(cut_off("STOP"), cut_off("STOP"))
        self.assertNotIsInstance(caught.exception, AIBlockedError)
        self.assertEqual(str(caught.exception), BUSY_MESSAGE)