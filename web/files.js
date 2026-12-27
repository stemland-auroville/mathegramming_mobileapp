// A store of files in this browser, used by lib/platform/files_web.dart.
// Projects stay in this browser only, so ask it not to clear them when space
// is low.
'use strict';

window.auroFiles = (() => {
    let opening = null;

    function open() {
        opening = opening || new Promise((resolve, reject) => {
            const request = indexedDB.open('auro-snap', 1);
            request.onupgradeneeded = () => request.result.createObjectStore('files');
            request.onsuccess = () => resolve(request.result);
            request.onerror = () => reject(request.error);
        });
        return opening;
    }

    async function run(mode, action) {
        const db = await open();
        return new Promise((resolve, reject) => {
            const transaction = db.transaction('files', mode),
                request = action(transaction.objectStore('files'));
            transaction.oncomplete = () => resolve(request.result);
            transaction.onerror = transaction.onabort = () => reject(transaction.error);
        });
    }

    // Each open tab keeps its unsaved work in a file of its own, so a link from
    // the book in a new tab leaves the work in another tab alone. The tab holds a
    // lock on it until it closes. A new tab first takes over what a closed one
    // left behind.
    async function claimDraft() {
        const paths = ['draft.json'];
        for (let i = 2; i <= 9; i += 1) {paths.push('drafts/' + i + '.json'); }
        if (!navigator.locks) {return paths[0]; }
        const keys = await run('readonly', store => store.getAllKeys()),
            used = paths.filter(path => keys.includes(path)),
            free = paths.filter(path => !keys.includes(path));
        for (const path of used) {
            if (await lock(path)) {return path; }
        }
        if (used.length) { // when a page reloads, its old self may still hold one
            await new Promise(resolve => setTimeout(resolve, 300));
        }
        for (const path of [...used, ...free]) {
            if (await lock(path)) {return path; }
        }
        return paths[0];
    }

    function lock(path) {
        return new Promise(resolve => {
            navigator.locks.request('auro ' + path, {ifAvailable: true}, held => {
                resolve(!!held);
                return held && new Promise(() => {}); // until the tab closes
            }).catch(() => resolve(false));
        });
    }

    if (navigator.storage && navigator.storage.persist) {
        navigator.storage.persist().catch(() => {});
    }

    return {
        get: path => run('readonly', store => store.get(path)).then(value => value ?? null),
        put: (path, bytes) => run('readwrite', store => store.put(bytes, path)),
        remove: path => run('readwrite', store => store.delete(path)),
        claimDraft: claimDraft,
        keys: () => run('readonly', store => store.getAllKeys())
    };
})();
