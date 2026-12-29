<?php

namespace App\Jobs;

use Illuminate\Contracts\Queue\ShouldQueue;
use Illuminate\Foundation\Queue\Queueable;
use Illuminate\Support\Facades\DB;

class StoreItem implements ShouldQueue
{
    use Queueable;

    public function __construct(public string $name) {}

    public function handle(): void
    {
        DB::table('items')->insert(['name' => $this->name]);
    }
}
