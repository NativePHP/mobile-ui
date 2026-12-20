<?php

use Native\Mobile\Edge\CoreRenderers;
use Native\Mobile\UI\Console\FontCommand;
use Native\Mobile\UI\Console\GenerateIconsCommand;

/**
 * The Boost guideline and skill in resources/boost are read by coding agents
 * as fact. These tests fail when they name an element tag that doesn't exist,
 * or a flag this plugin's commands don't take.
 */

/**
 * Tags the guidance names that this plugin's manifest doesn't list, because
 * core defines them: `fab` (drawn through this plugin's pressable renderer),
 * `bottom-bar` (drawn by core on iOS) and `top-bar-title`. Each must still be
 * a core element; see the last test.
 */
const MOBILE_UI_BOOST_CORE_TAGS = ['fab', 'bottom-bar', 'top-bar-title'];

function mobileUiBoostFiles(): array
{
    $root = dirname(__DIR__).'/resources/boost';
    $files = [];

    foreach (new RecursiveIteratorIterator(new RecursiveDirectoryIterator($root, FilesystemIterator::SKIP_DOTS)) as $file) {
        if (in_array($file->getExtension(), ['md', 'php'], true)) {
            $files[substr($file->getPathname(), strlen($root) + 1)] = file_get_contents($file->getPathname());
        }
    }

    return $files;
}

/** Tags named as `<native:tag` anywhere, plus the backticked names in the first column of the element catalog. */
function mobileUiBoostTags(string $content): array
{
    preg_match_all('/<native:([a-z][a-z0-9-]*)/', $content, $matches);
    $tags = $matches[1];

    if (preg_match('/^\| Tag \|.*\n\|[-| ]+\|\n((?:\|.*\n)+)/m', $content, $table)) {
        foreach (explode("\n", trim($table[1])) as $row) {
            $firstCell = explode('|', $row)[1] ?? '';
            preg_match_all('/`([a-z][a-z0-9-]*)`/', $firstCell, $cells);
            $tags = [...$tags, ...$cells[1]];
        }
    }

    return array_values(array_unique($tags));
}

it('only names element tags that are registered', function () {
    $manifest = json_decode(file_get_contents(dirname(__DIR__).'/nativephp.json'), true);
    $types = array_column($manifest['components'], 'type');
    $unknown = [];
    $checked = 0;

    foreach (mobileUiBoostFiles() as $path => $content) {
        foreach (mobileUiBoostTags($content) as $tag) {
            $checked++;

            if (! in_array(str_replace('-', '_', $tag), $types, true) && ! in_array($tag, MOBILE_UI_BOOST_CORE_TAGS, true)) {
                $unknown[] = "{$path}: <native:{$tag}>";
            }
        }
    }

    expect($unknown)->toBe([])
        // The catalog table names nearly every element; far fewer means the parser stopped finding them.
        ->and($checked)->toBeGreaterThan(50);
});

it('only names flags this plugin\'s commands take', function () {
    $commands = [
        'native:font' => new FontCommand,
        'native-ui:generate-icons' => new GenerateIconsCommand,
    ];
    $problems = [];
    $checked = 0;

    foreach (mobileUiBoostFiles() as $path => $content) {
        // Flags in a command line, like `php artisan native:font Inter --default`.
        preg_match_all('/php artisan (native:font|native-ui:generate-icons)([^`\n]*)/', $content, $matches, PREG_SET_ORDER);

        foreach ($matches as [, $name, $rest]) {
            preg_match_all('/(?<![\w-])--([a-z][a-z0-9-]*)/', $rest, $flags);

            foreach ($flags[1] as $flag) {
                $checked++;

                if (! $commands[$name]->getDefinition()->hasOption($flag)) {
                    $problems[] = "{$path}: php artisan {$name} --{$flag}";
                }
            }
        }

        // Flags named on their own in prose, like "`--default` (make it the app-wide default)": each must belong to
        // one of the commands.
        preg_match_all('/`--([a-z][a-z0-9-]*)`/', $content, $prose);

        foreach ($prose[1] as $flag) {
            $checked++;
            $known = array_filter($commands, fn ($command) => $command->getDefinition()->hasOption($flag));

            if ($known === []) {
                $problems[] = "{$path}: --{$flag}";
            }
        }
    }

    expect($problems)->toBe([])
        ->and($checked)->toBeGreaterThan(0);
});

it('lists only core elements as core tags', function () {
    // Core maps its tags to element classes in its service provider, and draws a few types itself (CoreRenderers).
    $provider = file_get_contents(dirname(__DIR__).'/vendor/nativephp/mobile/src/NativeServiceProvider.php');
    preg_match_all("/'([a-z_]+)' => Elements\\\\/", $provider, $registered);
    $coreTypes = [...$registered[1], ...CoreRenderers::types()];

    expect($registered[1])->not->toBeEmpty();

    foreach (MOBILE_UI_BOOST_CORE_TAGS as $tag) {
        expect($coreTypes)->toContain(str_replace('-', '_', $tag));
    }
});
