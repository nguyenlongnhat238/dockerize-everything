<?php

use App\Jobs\StoreItem;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Route;

Route::get('/', fn () => view('welcome'));

Route::get('/smoke/items', fn () => DB::table('items')->pluck('name'));

Route::get('/smoke/add/{name}', function (string $name) {
    DB::table('items')->insert(['name' => $name]);

    return ['added' => $name];
});

Route::get('/smoke/job/{name}', function (string $name) {
    StoreItem::dispatch($name);

    return ['status' => 'queued'];
});
