from celery import shared_task

from .models import Item


@shared_task
def process(item_id):
    Item.objects.filter(pk=item_id).update(processed=True)


@shared_task
def tick():
    Item.objects.get_or_create(name="tick")
