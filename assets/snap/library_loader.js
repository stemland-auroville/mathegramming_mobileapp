/*
    Loads the scripts inside global custom blocks in the background.

    Snap! builds the script of every custom block while it opens a project,
    which takes seconds for a large library. Here a block only gets a
    placeholder at first. Its script is built as soon as anything asks for it
    (running, editing or saving the block), and the rest follow in small steps
    while the app stays usable.
*/
'use strict';

var LibraryLoader = (function () {
    let queue = [], total = 0, fast = null, timer = 0;

    const loader = {
        isBusy: () => false,  // true while the user drags or pans
        isRunning: () => false, // true while a program runs
        onDone: () => {}, // everything is built

        get pending() {return queue.length; },
        get progress() {return total ? 1 - queue.length / total : 1; },

        // forget the old project's blocks; call the result to undo that
        begin() {
            const before = [queue, total];
            queue = [];
            total = 0;
            return () => {[queue, total] = before; schedule(0); };
        },

        finishNow() {
            if (!queue.length) {return; }
            while (queue.length) {next(); }
            loader.onDone();
        },

        // finish quickly, but without freezing the page
        finish() {
            if (!queue.length) {return Promise.resolve(); }
            if (!fast) {
                fast = {};
                fast.promise = new Promise(resolve => {fast.done = resolve; });
                schedule(0);
            }
            return fast.promise;
        }
    };

    function next() {
        const build = queue.shift();
        try {
            build();
        } catch (err) { // a broken block must not stop the others
            console.error('cannot load block', err);
        }
    }

    function schedule(ms) {
        clearTimeout(timer);
        timer = setTimeout(step, ms);
    }

    function step() {
        if (queue.length && !fast && loader.isBusy()) {
            schedule(100);
            return;
        }
        const end = performance.now() + (fast ? 60 : 8);
        while (queue.length) {
            next();
            if (performance.now() > end) {break; }
        }
        if (queue.length) {
            schedule(!fast && loader.isRunning() ? 200 : 4);
        } else {
            if (total) {
                total = 0;
                loader.onDone();
            }
            if (fast) {
                fast.done();
                fast = null;
            }
        }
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
                LibraryCache.built(definition);
            } else {
                defer(this, object, definition, body, scripts);
            }
        });
        schedule(0);
    };

    function defer(serializer, object, definition, body, scripts) {
        // what loading needs to know about the project it belongs to
        const context = new SnapSerializer();
        context.scene = serializer.scene;
        context.objects = serializer.objects;
        context.mediaDict = serializer.mediaDict;

        let isBuilt = false;

        function settle(name, value) {
            Object.defineProperty(definition, name, {
                value: value, writable: true, enumerable: true, configurable: true
            });
        }

        function build() {
            if (isBuilt) {return; }
            isBuilt = true;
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
            LibraryCache.built(definition);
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
        queue.push(build);
        total += 1;
    }

    // Waiting scripts find other blocks by their name, so load them all before
    // a block can be renamed or deleted
    [
        [BlockEditorMorph, 'popUp'],
        [CustomCommandBlockMorph, 'deleteBlockDefinition'],
        [CustomReporterBlockMorph, 'deleteBlockDefinition']
    ].forEach(([type, name]) => {
        const original = type.prototype[name];
        type.prototype[name] = function () {
            loader.finishNow();
            return original.apply(this, arguments);
        };
    });

    return loader;
}());
