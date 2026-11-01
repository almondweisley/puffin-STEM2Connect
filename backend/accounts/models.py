from django.contrib.auth.models import AbstractUser
from django.db import models

class User(AbstractUser):
    email=models.EmailField(unique=True)
    university=models.CharField(max_length=150, blank=True)
    accepted_ai_notice=models.BooleanField(default=False)



    USERNAME_FIELD="email"
    REQUIRED_FIELDS=["username"]

    def __str__(self):
      return self.email