/*
    Turns the open project into text without freezing the screen, and keeps the
    blocks of libraries apart.

    A library can be hundreds of KB, and is the same in every project that uses
    it. So its blocks are written as one shared part, which the app stores once.
    The project only holds a marker in their place. An exported file has no
    marker: it is a normal, complete Snap! project.
*/
'use strict';

var ProjectSaver = (function () {
    const MIN_SHARED = 20000; // characters; less is not worth a file of its own
    let last = {hash: null, text: ''};

    function marker(hash) {
        return '<!--shared:' + hash + '-->';
    }

    function wait() {
        return new Promise(resolve => setTimeout(resolve, 0));
    }

    // two 53 bit hashes (cyrb53), fed piece by piece
    function newHash() {
        const parts = [0, 1].map(seed => [0xdeadbeef ^ seed, 0x41c6ce57 ^ seed]);
        return {
            add(text) {
                parts.forEach(part => {
                    let [a, b] = part;
                    for (let i = 0; i < text.length; i += 1) {
                        const code = text.charCodeAt(i);
                        a = Math.imul(a ^ code, 2654435761);
                        b = Math.imul(b ^ code, 1597334677);
                    }
                    part[0] = a;
                    part[1] = b;
                });
            },
            toString() {
                return parts.map(([a, b]) => {
                    a = Math.imul(a ^ (a >>> 16), 2246822507) ^
                        Math.imul(b ^ (b >>> 13), 3266489909);
                    b = Math.imul(b ^ (b >>> 16), 2246822507) ^
                        Math.imul(a ^ (a >>> 13), 3266489909);
                    return (4294967296 * (2097151 & b) + (a >>> 0)).toString(36);
                }).join('-');
            }
        };
    }

    // all at once, the way Snap! does it
    function wholeProject(ide) {
        ide.scene.captureGlobalSettings();
        try {
            return ide.serializer.serialize(new Project(ide.scenes, ide.scene));
        } finally {
            ide.scene.applyGlobalSettings();
        }
    }

    /*
        A serializer for single blocks. "new SnapSerializer()" also makes a whole
        stage each time, which takes most of the time when done for every block.
    */
    function blockSerializer(scene) {
        return Object.assign(Object.create(SnapSerializer.prototype), {
            scene: scene, objects: {}, mediaDict: {}, noPrims: false
        });
    }

    /*
        One block definition as text, or null if it shares an object with other
        parts of the project: those need Snap's own numbering, from one go.
        The list of a block's own variables has a number that nothing refers to.
    */
    function definitionText(definition) {
        return plainText(blockSerializer(SnapApp.ide.scene).serialize(definition));
    }

    function plainText(xml) {
        const text = xml.replace(/(<variables><list[^>]*?) id="\d+"/, '$1');
        return /<ref | id="| mediaID="/.test(text) ? null : text;
    }

    /*
        Where the blocks of libraries are: from the first to the last one in a
        category that Snap! does not have. They can have a few blocks in Snap's
        own categories in between. Answers [start, end].
    */
    function libraryRange(definitions) {
        const isOwn = definitions.map(each =>
            SpriteMorph.prototype.customCategories.has(each.category));
        return isOwn.includes(true) ? [isOwn.indexOf(true), isOwn.lastIndexOf(true) + 1] : [0, 0];
    }

    /*
        Answers {xml, shared}: shared is the hash of the shared part, or null if
        xml is complete. budget is how many ms to work before letting the screen
        update. isComplete: one file, without a shared part. Answers null if the
        project changed meanwhile.
    */
    async function save(ide, budget, isComplete) {
        const version = ide.version, scene = ide.scene,
            definitions = scene.stage.globalBlocks.slice(),
            [start, end] = libraryRange(definitions), texts = [], hash = newHash();
        let sharedSize = 0, until = performance.now() + budget;

        for (const definition of definitions) {
            const text = LibraryLoader.currentText(definition);
            if (text === null) {return {xml: wholeProject(ide), shared: null}; }
            if (texts.length >= start && texts.length < end) {
                sharedSize += text.length;
                hash.add(text);
            }
            texts.push(text);
            if (performance.now() > until) {
                await wait();
                if (ide.version !== version || ide.scene !== scene) {return null; }
                until = performance.now() + budget;
            }
        }

        LibraryCache.capture(ide); // the libraries of a project opened since the last save
        LibraryCache.checked(definitions, texts, version);
        const share = !isComplete && sharedSize >= MIN_SHARED, id = share ? hash.toString() : null;
        definitions.forEach((definition, index) => {
            const text = !share || index < start || index >= end ? texts[index]
                : index === start ? marker(id) : '';
            Object.defineProperty(definition, 'toXML', { // for the next line only
                value: () => text, configurable: true, enumerable: false
            });
        });
        try {
            const xml = wholeProject(ide);
            if (share) {
                last = {hash: id, text: texts.slice(start, end).join('')};
            }
            return {xml: xml, shared: id};
        } finally {
            definitions.forEach(definition => {delete definition.toXML; });
        }
    }

    return {
        save: save,
        wholeProject: wholeProject,
        blockSerializer: blockSerializer,
        definitionText: definitionText,
        plainText: plainText,
        libraryRange: libraryRange,
        newHash: newHash,

        // the app asks for a shared part only if it does not have it yet
        sharedText: hash => last.hash === hash ? last.text : null
    };
}());
