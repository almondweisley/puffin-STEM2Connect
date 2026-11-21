from django.db import models


class Question(models.Model):
    topic = models.ForeignKey(
        "courses.Topic", on_delete=models.CASCADE, related_name="questions"
    )
    text = models.TextField()
    marking_guide = models.TextField()  # never sent to the app before the student answers
    max_marks = models.PositiveSmallIntegerField()
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["id"]
        constraints = [
            models.CheckConstraint(
                condition=models.Q(max_marks__gte=1, max_marks__lte=3),
                name="question_max_marks_between_1_and_3",
            ),
        ]

    def __str__(self):
        return self.text[:60]


class Attempt(models.Model):
    question = models.OneToOneField(
        Question, on_delete=models.CASCADE, related_name="attempt"
    )
    answer_text = models.TextField()
    marks_awarded = models.PositiveSmallIntegerField()
    feedback = models.TextField()
    created_at = models.DateTimeField(auto_now_add=True)

    def __str__(self):
        return f"{self.marks_awarded} marks for question {self.question_id}"