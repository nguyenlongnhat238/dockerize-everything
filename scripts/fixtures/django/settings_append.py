
# Added by the smoke test.
INSTALLED_APPS += ["smoke"]
CELERY_BEAT_SCHEDULE = {"tick": {"task": "smoke.tasks.tick", "schedule": 5.0}}
