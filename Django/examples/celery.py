"""Copy next to settings.py and import it from that package's __init__.py:

from .celery import app as celery_app
"""

import os

from celery import Celery

os.environ.setdefault("DJANGO_SETTINGS_MODULE", f"{__package__}.settings_docker")

app = Celery(__package__)
app.config_from_object("django.conf:settings", namespace="CELERY")
app.autodiscover_tasks()
