<?php

use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schedule;

Schedule::call(fn () => DB::table('items')->insertOrIgnore(['name' => 'tick']))
    ->everyTenSeconds();
