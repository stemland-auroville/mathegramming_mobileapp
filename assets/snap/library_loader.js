/*
    Builds the scripts inside global custom blocks when they are needed.

    Snap! builds the script of every custom block while it opens a project,
    which takes seconds for a large library. Here a block only gets a
    placeholder at first, and its script is built as soon as anything asks for
    it, such as running or editing the block. Nobody has to wait for the others:
    they follow slowly in the background, so that searching through all of them
    is quick later on.

    Saving does not need the scripts either: a block that nobody changed is
    written with the text it was loaded from.
*/
'use strict';

var LibraryLoader = (function () {
    const STEP = 8, PAUSE = 50; // ms
    let queue = [], timer = 0;

    /*
        definition -> {text, head, built, build}
        text: a function that answers the text it was loaded from, or null
        head: what it was apart from its scripts, to notice changes
        built: its text according to Snap!, right after its scripts were built
        build: the function that builds them, until then
    */
    const originals = new WeakMap();

    const loader = {
        isBusy: () => false,  // true while the user drags or pans
        isRunning: () => false, // true while a program runs
        onDone: () => {}, // everything is built

        get pending() {return queue.length; },

        // forget the old project's blocks; call the result to undo that
        begin() {
            const before = queue;
            queue = [];
            return () => {
                queue = before;
                schedule();
            };
        },

        // these blocks moved to the project that is opening
        resume(definitions) {
            queue.push(...definitions.map(each => waitingBuild(each)).filter(each => each));
            schedule();
        },

        isWaiting: definition => !!waitingBuild(definition),

        // the text that the definition was loaded from, or null
        originalText(definition) {
            const original = originals.get(definition);
            return original ? original.text() : null;
        },

        // the text of the definition as it is now, or null: see project_saver.js
        currentText(definition) {
            const original = originals.get(definition);
            if (!original) {return ProjectSaver.definitionText(definition); }
            if (original.build) {
                const text = headOf(definition) === original.head ? original.text() : null;
                if (text !== null) {return text; }
                original.build();
            }
            const text = ProjectSaver.definitionText(definition);
            return text === original.built ? original.text() : text;
        },

        finishNow() {
            if (!queue.length) {return; }
            while (queue.length) {next(); }
            loader.onDone();
        }
    };

    function waitingBuild(definition) {
        const original = originals.get(definition);
        return original && original.build;
    }

    function next() {
        const build = queue.shift();
        try {
            build();
        } catch (err) { // a broken block must not stop the others
            console.error('cannot load block', err);
        }
    }

    function schedule() {
        clearTimeout(timer);
        if (queue.length) {timer = setTimeout(step, PAUSE); }
    }

    function step() {
        if (!loader.isBusy() && !loader.isRunning()) {
            const end = performance.now() + STEP;
            while (queue.length && performance.now() < end) {next(); }
            if (!queue.length) {loader.onDone(); }
        }
        schedule();
    }

    // everything of a definition that is saved, except its scripts
    function headOf(definition) {
        return JSON.stringify([
            'spec', 'type', 'category', 'selector', 'primitive', 'reports', 'isHelper',
            'spaceAbove', 'enforceTypes', 'semantics', 'variableNames', 'codeHeader',
            'codeMapping', 'translations'
        ].map(name => definition[name]).concat(
            definition.comment ? definition.comment.text() : null,
            Array.from(definition.declarations)
        ));
    }

    // like XML_Element.toString(), but keeps attributes that are empty
    function write(element) {
        const attributes = Object.entries(element.attributes).map(([name, value]) =>
            ' ' + name + '="' + element.escape(value) + '"').join('');
        return '<' + element.tag + attributes + '>' + element.escape(element.contents) +
            element.children.map(write).join('') + '</' + element.tag + '>';
    }

    function once(compute) {
        let text;
        return () => {
            if (text === undefined) {
                text = compute();
                compute = null;
            }
            return text;
        };
    }

    // scripts that share objects by id must be loaded in order, right away
    function sharesObjects(element) {
        return !!element && (element.tag === 'ref' || 'id' in element.attributes ||
            'mediaID' in element.attributes || element.children.some(sharesObjects));
    }

    const loadCustomBlocks = SnapSerializer.prototype.loadCustomBlocks;
    SnapSerializer.prototype.loadCustomBlocks = function (object, element, isGlobal) {
        if (isGlobal) {LibraryCache.injectInto(object); }
        loadCustomBlocks.apply(this, arguments);
    };

    const populateCustomBlocks = SnapSerializer.prototype.populateCustomBlocks;
    SnapSerializer.prototype.populateCustomBlocks = function (object, element, isGlobal) {
        if (!isGlobal) {
            populateCustomBlocks.call(this, object, element, isGlobal);
            return;
        }
        const children = element.children.filter(child => child.tag === 'block-definition'),
            first = object.globalBlocks.length - children.length; // after those of the cache
        children.forEach((child, index) => {
            const definition = object.globalBlocks[first + index],
                body = child.childNamed('script'),
                scripts = child.childNamed('scripts');
            if (!body && !scripts || sharesObjects(body) || sharesObjects(scripts)) {
                this.populateCustomBlock(object, definition, body, scripts);
                const text = ProjectSaver.definitionText(definition);
                originals.set(definition, {
                    text: () => text, head: headOf(definition), built: text, build: null
                });
            } else {
                defer(this, object, definition, child, body, scripts);
            }
        });
        schedule();
    };

    function defer(serializer, object, definition, element, body, scripts) {
        // what loading needs to know about the project it belongs to
        const context = ProjectSaver.blockSerializer(serializer.scene);
        context.objects = serializer.objects;
        context.mediaDict = serializer.mediaDict;

        const original = {
            text: once(() => ProjectSaver.plainText(write(element))),
            head: headOf(definition)
        };
        let isBuilt = false;

        function settle(name, value) {
            Object.defineProperty(definition, name, {
                value: value, writable: true, enumerable: true, configurable: true
            });
        }

        function build() {
            if (isBuilt) {return; }
            isBuilt = true;
            original.build = null;
            const isSame = headOf(definition) === original.head;
            settle('body', null); // also ends any recursion
            settle('scripts', []);
            // nothing of this is on screen: skip telling every parent to redraw,
            // which takes almost half of the time
            const changed = Morph.prototype.changed;
            Morph.prototype.changed = nop;
            try {
                context.populateCustomBlock(object, definition, body, scripts);
            } finally {
                Morph.prototype.changed = changed;
            }
            if (definition.body && definition.receiver) { // it may have moved since
                definition.body.receiver = definition.receiver;
            }
            if (isSame) {
                original.built = ProjectSaver.definitionText(definition);
            } else {
                originals.delete(definition);
            }
        }

        ['body', 'scripts'].forEach(name =>
            Object.defineProperty(definition, name, {
                get() {
                    build();
                    return definition[name];
                },
                set(value) {
                    build();
                    definition[name] = value;
                },
                enumerable: true,
                configurable: true
            })
        );
        original.build = build;
        originals.set(definition, original);
        queue.push(build);
    }

    // Waiting scripts find other blocks by their name, so build those that use a
    // block before it can be renamed or deleted
    [
        [BlockEditorMorph, 'updateDefinition', editor => editor.definition],
        [CustomCommandBlockMorph, 'deleteBlockDefinition', block => block.definition],
        [CustomReporterBlockMorph, 'deleteBlockDefinition', block => block.definition]
    ].forEach(([type, name, definitionOf]) => {
        const original = type.prototype[name];
        type.prototype[name] = function () {
            buildUsersOf(definitionOf(this));
            return original.apply(this, arguments);
        };
    });

    function buildUsersOf(definition) {
        const name = ' s="' + XML_Element.prototype.escape(definition.blockSpec()) + '"';
        SnapApp.ide.stage.globalBlocks.forEach(each => {
            const build = waitingBuild(each), text = build && loader.originalText(each);
            if (build && (text === null || text.includes(name))) {build(); }
        });
    }

    return loader;
}());
