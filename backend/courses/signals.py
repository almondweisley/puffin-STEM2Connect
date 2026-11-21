from django.db import transaction
from django.db.models.signals import post_delete
from django.dispatch import receiver

from .models import Document


@receiver(post_delete, sender=Document)
def delete_document_file(sender, instance, **kwargs):
    if instance.file:
        storage, name = instance.file.storage, instance.file.name
        # robust=True: if deleting one file fails (for example Windows refuses
        # because another program has it open), Django logs the error and still
        # runs the other file deletions instead of stopping at the first failure.
        transaction.on_commit(lambda: storage.delete(name), robust=True)