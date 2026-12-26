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

    if (navigator.storage && navigator.storage.persist) {
        navigator.storage.persist().catch(() => {});
    }

    return {
        get: path => run('readonly', store => store.get(path)).then(value => value ?? null),
        put: (path, bytes) => run('readwrite', store => store.put(bytes, path)),
        remove: path => run('readwrite', store => store.delete(path)),
        keys: () => run('readonly', store => store.getAllKeys())
    };
})();
