from django.contrib import admin
from django.urls import path

from smoke import views

urlpatterns = [
    path("admin/", admin.site.urls),
    path("items", views.items),
    path("items/<str:name>", views.item),
]
