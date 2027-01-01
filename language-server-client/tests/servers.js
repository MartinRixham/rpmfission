// Checks that lsc's language servers work, through lsc's own code:
//
//   gjs -m servers.js <lsc's directory> <empty directory> <language>...
//
// For each language, either finds where something is used in a file that is not
// open, or the problem in a broken file. Used by 30-app.sh and the Flatpak's
// test.sh.
import GLib from 'gi://GLib';
import System from 'system';

const [app, directory, ...languages] = ARGV;
const { problemApi } = await import(`file://${app}/launcher/problems.js`);

const INTERVAL = 500;
const TRIES = 120;

// `thing` is defined on the first line of the first file, and used in the second
const USES = {
    JavaScript: { 'a.js': 'export const thing = 1;\n', 'b.js': "import { thing } from './a.js';\nthing;\n" },
    Python: { 'a.py': 'def thing(): return 1\n', 'b.py': 'from a import thing\nthing()\n' },
    Shell: { 'a.sh': 'thing() { echo 1; }\n', 'b.sh': 'source ./a.sh\nthing\n' },
    C: { 'a.c': 'int thing(void) { return 1; }\n', 'b.c': 'int thing(void);\nint main(void) { return thing(); }\n' },
    Rust: { 'a.rs': 'pub fn thing() {}\n', 'main.rs': 'mod a;\nfn main() { a::thing(); }\n' },
};

const BROKEN = {
    JSON: { 'a.json': '{ "a": }\n' },
    CSS: { 'a.css': 'a { color }\n' },
    // Only ShellCheck finds this one
    ShellCheck: { 'a.sh': '#!/bin/sh\necho $1\n' },
};

const delay = (time) => new Promise((resolve) => setTimeout(resolve, time));

async function works(language) {
    const files = USES[language] ?? BROKEN[language];
    const [name, other] = Object.keys(files);
    const folder = `${directory}/${language}`;
    GLib.mkdir_with_parents(folder, 0o755);
    for (const [file, text] of Object.entries(files)) {
        GLib.file_set_contents(`${folder}/${file}`, text);
    }

    const api = problemApi();
    const path = `${folder}/${name}`;
    try {
        await api.openDocument(folder, path, 1, files[name]);

        if (BROKEN[language]) {
            let found = false;
            (async () => {
                while (!found) {
                    found = (await api.nextProblems()).some((news) => news.path === path && news.problems.length);
                }
            })();
            for (let tries = 0; tries < TRIES && !found; tries++) await delay(INTERVAL);
            return found;
        }

        if (!await api.findsUsages(path)) return false;
        // Some answer with what they have read so far
        for (let tries = 0; tries < TRIES; tries++) {
            const usages = await api.findUsages(folder, path, 0, files[name].indexOf('thing'));
            if (usages.files.some((file) => file.name === other)) return true;
            await delay(INTERVAL);
        }
        return false;
    }
    finally {
        api.stopServers();
    }
}

const results = await Promise.all(languages.map(async (language) => {
    const passed = await works(language).catch((e) => {
        logError(e, language);
        return false;
    });
    print(`${passed ? 'ok' : 'FAIL'}: ${language}`);
    return passed;
}));

System.exit(results.every(Boolean) ? 0 : 1);
