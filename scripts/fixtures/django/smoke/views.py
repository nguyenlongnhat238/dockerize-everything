from django.db import transaction
from django.http import JsonResponse
from django.views.decorators.csrf import csrf_exempt

from .models import Item
from .tasks import process


def items(request):
    return JsonResponse({"items": list(Item.objects.values("name", "processed"))})


@csrf_exempt
def item(request, name):
    if request.method == "POST":
        created = Item.objects.create(name=name)
        transaction.on_commit(lambda: process.delay(created.pk))
        return JsonResponse({"name": name}, status=201)
    return JsonResponse(Item.objects.values("name", "processed").get(name=name))
