from django.db import models


class Item(models.Model):
    name = models.CharField(max_length=80, unique=True)
    processed = models.BooleanField(default=False)
