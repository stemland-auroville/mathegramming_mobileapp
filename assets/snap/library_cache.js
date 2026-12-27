/*
    Keeps the blocks of a library, so they are built only once.

    Building the scripts of a large library takes seconds. Projects that use the
    same library have exactly the same text for it, so when another project is
    opened, the blocks that are already built move over to it.

    Only one project is open at a time, and the blocks move, they are not shared.
    They only move if nothing in them was changed: an edited library belongs to
    its project alone, and the next project gets a new one.
*/
'use strict';

var LibraryCache = (function () {
    const MAX_SETS = 3, MIN_SIZE = 20000; // characters, as in project_saver.js

    /*
        A set is {definitions, texts, text, hash, version of the project in which
        it was last checked, dirty}. The blocks of a set are in one project, or
        in none. waiting: projects and libraries to make sets of.
    */
    let sets = [], waiting = [], injected = [], moved = [];
    const known = new Map(); // hash of a library file -> hash of its blocks

    const cache = {
        onKnown: () => {}, // set by editor.js

        setKnown(pairs) {
            Object.entries(pairs || {}).forEach(([file, blocks]) => known.set(file, blocks));
        },

        /*
            A project is about to be opened from xml, or from nothing. Answers
            the xml without the blocks that a set has, if there is one.
        */
        beforeOpening(xml) {
            cache.capture(SnapApp.ide);
            injected = [];
            moved = [];
            sets = sets.filter(isUnchanged);
            if (!xml || xml.split('<scene ').length > 2) {return xml; }
            sets.slice().sort((a, b) => b.text.length - a.text.length).forEach(set => {
                const start = xml.indexOf(set.text);
                if (start >= 0) {
                    injected.push(set);
                    xml = xml.slice(0, start) + xml.slice(start + set.text.length);
                }
            });
            return xml;
        },

        // the stage of the new project gets the blocks before anything else loads
        injectInto(stage) {
            injected.forEach(set => move(set, stage));
            injected = [];
        },

        // the new project could not be opened: the blocks stay with the old one
        stayWith(stage) {
            injected = [];
            sets.filter(set => stage.globalBlocks.includes(set.definitions[0]))
                .forEach(set => belongTo(set, stage));
        },

        // the set that an import of this library file would make, if there is one
        forImport(xml, stage) {
            const file = textHash(xml),
                set = sets.find(each => each.hash === known.get(file));
            if (!set || !isUnchanged(set)) {return null; }
            const names = new Set(stage.globalBlocks.map(each => each.blockSpec()));
            return set.definitions.some(each => names.has(each.blockSpec())) ? null : set;
        },

        move: move,

        // a project file is being opened
        opening() {
            waiting.push({});
        },

        // a library file is being imported. Fill in "definitions" of the answer
        importing(xml) {
            const entry = {library: xml, definitions: []};
            waiting.push(entry);
            return entry;
        },

        // all is in place, the scripts are still to come. version: of the project
        opened(version) {
            waiting.concat(moved).forEach(each => {each.version = version; });
            moved = [];
        },

        // remember the sets
        capture(ide) {
            const all = waiting;
            waiting = [];
            if (ide.scenes.length() === 1) {all.reverse().forEach(each => capture(each, ide)); }
        },

        // project_saver.js has the text of every block of this version anyway
        checked(definitions, list, version) {
            sets.forEach(set => {
                const start = definitions.indexOf(set.definitions[0]);
                if (start < 0) {return; } // not in this project
                if (set.definitions.every((each, i) =>
                    definitions[start + i] === each && list[start + i] === set.texts[i]
                )) {
                    set.version = version;
                } else {
                    set.dirty = true;
                }
            });
        },

        /*
            Snap! gives the project a new version when it is marked saved, though
            nothing changed. Without this, the next project to open would compare
            every block of the library again, which takes seconds on a phone.
        */
        stillSame(before, after) {
            sets.forEach(set => {
                if (set.version === before) {set.version = after; }
            });
        },

        // something changed library blocks, or may have
        changed() {
            const stage = SnapApp.ide.stage;
            sets.forEach(set => {
                if (stage.globalBlocks.includes(set.definitions[0])) {set.dirty = true; }
            });
            waiting = [];
        },

        get size() {return sets.length; }
    };

    function isUnchanged(set) {
        if (set.dirty) {return false; }
        const ide = SnapApp.ide, blocks = ide.stage.globalBlocks;
        if (!blocks.includes(set.definitions[0]) || ide.version === set.version) {return true; }
        // edited since the last check: compare every block
        cache.checked(blocks, blocks.map(each => LibraryLoader.currentText(each)), ide.version);
        return !set.dirty;
    }

    function capture(found, ide) {
        const isImport = !!found.library,
            definitions = isImport ? found.definitions : libraryRun(ide.stage.globalBlocks);
        if (!definitions.length || sets.some(each => each.definitions[0] === definitions[0])) {
            return;
        }
        const list = definitions.map(each => LibraryLoader.originalText(each));
        if (list.some(each => !each)) {return; }
        const text = list.join('');
        if (text.length < MIN_SIZE) {return; }
        const set = {
            definitions: definitions.slice(), texts: list, text: text, hash: textHash(text),
            version: found.version, dirty: false
        };
        sets = [set].concat(sets.filter(each => each.hash !== set.hash)).slice(0, MAX_SETS);
        if (isImport) {
            const file = textHash(found.library);
            if (known.get(file) !== set.hash) {
                known.set(file, set.hash);
                cache.onKnown({[file]: set.hash});
            }
        }
    }

    function belongTo(set, stage) {
        set.definitions.forEach(each => {
            each.receiver = stage;
            if (!LibraryLoader.isWaiting(each) && each.body) {each.body.receiver = stage; }
        });
    }

    function move(set, stage) {
        belongTo(set, stage);
        moved.push(set);
        stage.globalBlocks.push(...set.definitions);
        LibraryLoader.resume(set.definitions);
    }

    function libraryRun(blocks) {
        const [start, end] = ProjectSaver.libraryRange(blocks);
        return blocks.slice(start, end);
    }

    function textHash(text) {
        const hash = ProjectSaver.newHash();
        hash.add(text);
        return hash.toString();
    }

    // what can change the blocks of a library, other than by editing a script,
    // which checked() finds out
    [
        [Process, 'doSetBlockAttribute'], [Process, 'doDefineBlock'], [Process, 'doDeleteBlock'],
        [BlockEditorMorph, 'updateDefinition'], [BlockEditorMorph, 'consolidateDoubles'],
        [CustomCommandBlockMorph, 'deleteBlockDefinition'],
        [CustomReporterBlockMorph, 'deleteBlockDefinition'],
        [StageMorph, 'replaceDoubleDefinitionsFor'], [SpriteMorph, 'replaceDoubleDefinitionsFor']
    ].forEach(([type, name]) => {
        const original = type.prototype[name];
        type.prototype[name] = function (definition) {
            const touches = name === 'updateDefinition' ?
                sets.some(set => set.definitions.includes(this.definition))
                : name === 'replaceDoubleDefinitionsFor' ?
                    this.doubleDefinitionsFor(definition).length > 0 : true;
            if (touches) {cache.changed(); }
            return original.apply(this, arguments);
        };
    });

    return cache;
}());
