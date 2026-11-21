from django.test import SimpleTestCase

from practice.services.question_generator import _valid_item

GUIDE = "1 mark for the right idea."


def item(question):
    return {"question": question, "marking_guide": GUIDE, "max_marks": 1}


class SourceReferenceTests(SimpleTestCase):
    def test_questions_that_point_at_the_source_are_dropped(self):
        pointing_at_the_source = [
            "What are two advantages of functions according to the notes?",
            "According to the text, what is a function?",
            "According to your notes, what is a pointer?",
            "Explain the main idea of the excerpt on loops.",
            "What do these excerpts say about arrays?",
            "Summarise the argument made in excerpt 2.",
            "What does [excerpt 3] explain about recursion?",
        ]
        for text in pointing_at_the_source:
            with self.subTest(text=text):
                self.assertIsNone(_valid_item(item(text)))

    def test_normal_questions_are_kept(self):
        normal = [
            "What is the difference between a stack and a queue?",
            "Name the notes in a C major chord.",  # musical notes, not the student's notes
            "Explain, according to Newton's second law, why a heavier object accelerates less.",
            "Describe how the textbook definition of a function differs from a procedure.",
        ]
        for text in normal:
            with self.subTest(text=text):
                self.assertEqual(_valid_item(item(text))["text"], text)