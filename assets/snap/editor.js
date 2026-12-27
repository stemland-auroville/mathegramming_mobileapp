/*
    Mathegramming editor layer.

    Runs on top of an unmodified copy of Snap! (see src/). It
      - shows only the scripting area ("work") or only the stage ("output"),
      - replaces Snap's touch handling with pan, pinch and long press,
      - draws the block panel as HTML, so dragging stays in this page,
      - talks to the Flutter app through the "Native" channel.
*/
'use strict';

var world; // Snap! expects this global
var SnapApp = (function () {
    const ROSE = new Color(255, 92, 122); // a library category with no colour of its own
    const SCALE = 1.2;                    // size of blocks in the working area at 100%
    const MIN_ZOOM = 0.4, MAX_ZOOM = 2, READABLE = 0.75;
    const TOP = 92; // px, below the names of the sprite and the project
    const DESK = 512, DESK_TOP = 76; // px, the column with the stage on computers
    const MIN_PANEL = 250, DEFAULT_PANEL = 392, MIN_WORK = 210; // px
    const HOLD_MS = 400, SLOP = 8;
    const CATEGORIES = [
        ['motion', 'Motion', '#4a6cd4', '#fff'],
        ['control', 'Control', '#e6a822', '#141218'],
        ['looks', 'Looks', '#8250d8', '#fff'],
        ['sound', 'Sound', '#d65cdc', '#141218'],
        ['pen', 'Pen', '#10b58a', '#141218'],
        ['sensing', 'Sensing', '#1fa6e8', '#141218'],
        ['operators', 'Operators', '#6cc81c', '#141218'],
        ['variables', 'Variables', '#f57a22', '#141218']
    ];

    const $ = id => document.getElementById(id);
    let ide, view = 'work', zoom = 1,
        panelOpen = false, panelFull = false, category = 'motion', panelDirty = true,
        hasFile = false, exampleScripts = [], undoTarget = null, toastTimer = 0,
        lastState = '', lastSprite = '', lastPoll = 0, draftVersion = 0, changedAt = 0, isDrafting = false,
        keyboardHeight = 0,
        panelShare = null, // of the width, or null until the user picks one
        safeRight = 0,
        deskOn = false, lastDesk = ''; // the layout for computers, see api.desk()

    function post(message) {
        if (window.Native) {
            window.Native.postMessage(JSON.stringify(message));
        }
    }

    // Analytics -----------------------------------------------------------
    // lib/monitoring/analytics_manager.dart decides what is sent, if anything.
    // Nothing a user typed is sent: names of their own blocks and categories
    // become "custom".

    const builtIn = {specs: new Set(), categories: new Set(), files: new Set()};
    // category name -> Color, from the <palette> of the libraries that come with the app
    const libraryColours = new Map();
    let hadFirstBlock = false;

    function track(name, params) {
        post({type: 'analytics', name: name, params: params || {}});
    }

    // the blocks and categories of the libraries that come with the app
    function learnBuiltIn(xml) {
        if (builtIn.files.has(xml)) {return; }
        builtIn.files.add(xml);
        const decode = text => text.replace(/&(apos|quot|lt|gt|amp);/g, (_, entity) =>
            ({apos: "'", quot: '"', lt: '<', gt: '>', amp: '&'})[entity]);
        for (const match of xml.matchAll(/<block-definition s="([^"]*)"[^>]*category="([^"]*)"/g)) {
            builtIn.specs.add(decode(match[1]));
            builtIn.categories.add(decode(match[2]));
        }
        coloursInText(xml).forEach((color, name) => libraryColours.set(name, color));
    }

    /*
        The colours of a library's categories, read from the text of its
        <palette>: Snap! removes the palette from a file it has loaded once.
    */
    function coloursInText(xml) {
        const colours = new Map(), palette = /<palette>(.*?)<\/palette>/s.exec(xml);
        for (const [tag] of (palette ? palette[1] : '').matchAll(/<category [^>]*>/g)) {
            const name = / name="([^"]*)"/.exec(tag), color = / color="([^"]*)"/.exec(tag),
                rgb = color ? color[1].split(',').map(Number) : [];
            if (name && rgb.length >= 3 && rgb.slice(0, 3).every(Number.isFinite)) {
                colours.set(
                    XML_Element.prototype.unescape(name[1]), new Color(rgb[0], rgb[1], rgb[2])
                );
            }
        }
        return colours;
    }

    /*
        A saved project keeps the colours its categories had then (rose, before
        the libraries' own colours were used). Categories of the libraries that
        come with the app get those libraries' colours, before any block is made.
    */
    function withLibraryColours(xml) {
        if (!libraryColours.size || !xml) {return xml; }
        return xml.replace(/<palette>.*?<\/palette>/gs, palette =>
            palette.replace(/<category [^>]*>/g, tag => {
                const name = / name="([^"]*)"/.exec(tag),
                    color = name && libraryColours.get(XML_Element.prototype.unescape(name[1]));
                return color && / color="/.test(tag) ?
                    tag.replace(/ color="[^"]*"/, ` color="${color.r},${color.g},${color.b},1"`) : tag;
            })
        );
    }

    // dark text on a light colour, white on a dark one
    function textOn(color) {
        const channel = value => {
                value /= 255;
                return value <= 0.03928 ? value / 12.92 : Math.pow((value + 0.055) / 1.055, 2.4);
            },
            light = 0.2126 * channel(color.r) + 0.7152 * channel(color.g) +
                0.0722 * channel(color.b);
        return 1.05 / (light + 0.05) >= 3 ? '#fff' : '#141218';
    }

    function safeCategory(name) {
        return CATEGORIES.some(each => each[0] === name) || builtIn.categories.has(name) ?
            name : 'custom';
    }

    function blockUsage(block) {
        if (block.isCustomBlock) {
            const definition = block.definition;
            return definition && builtIn.specs.has(definition.spec) ? {
                block_name: definition.abstractBlockSpec().replace(/\s+/g, ' ').trim().slice(0, 100),
                category: safeCategory(definition.category), source: 'library'
            } : {block_name: 'custom', category: 'custom', source: 'custom'};
        }
        return {
            block_name: block.selector || 'other', category: safeCategory(block.category),
            source: 'snap'
        };
    }

    function hasScripts() {
        return [ide.stage].concat(ide.sprites.asArray()).some(each =>
            each.scripts.children.some(child => child instanceof BlockMorph));
    }

    function trackBlockUsed(block) {
        if (!hadFirstBlock && !hasScripts()) {track('first_block_added'); }
        hadFirstBlock = true;
        track('block_used', blockUsage(block));
    }

    const handleError = Process.prototype.handleError;
    Process.prototype.handleError = function (error, element) {
        const block = element instanceof BlockMorph ? element : null;
        track('program_error', {category: block ? safeCategory(block.category) : 'other'});
        return handleError.apply(this, arguments);
    };

    const recordUserEdit = SpriteMorph.prototype.recordUserEdit;
    SpriteMorph.prototype.recordUserEdit = StageMorph.prototype.recordUserEdit = function () {
        if (arguments[1] === 'custom block' && arguments[3] === 'new') {track('custom_block_made'); }
        return recordUserEdit.apply(this, arguments);
    };

    // Snap! configuration ------------------------------------------------

    IDE_Morph.prototype.scriptsTexture = function () { // dotted working area
        const pic = newCanvas(new Point(100, 100)), ctx = pic.getContext('2d');
        ctx.fillStyle = '#3c3c41';
        for (let x = 10; x < 100; x += 20) {
            for (let y = 10; y < 100; y += 20) {
                ctx.beginPath();
                ctx.arc(x, y, 1, 0, Math.PI * 2);
                ctx.fill();
            }
        }
        return pic;
    };

    const setDefaultTheme = IDE_Morph.prototype.setDefaultTheme;
    IDE_Morph.prototype.setDefaultTheme = function () {
        setDefaultTheme.call(this);
        IDE_Morph.prototype.groupColor = new Color(47, 47, 51);
        IDE_Morph.prototype.backgroundColor = new Color(47, 47, 51);
        IDE_Morph.prototype.appModeColor = new Color(27, 27, 31);
        IDE_Morph.prototype.padding = 0;
    };

    // Show one pane only. Snap's other panes exist, but stay hidden.
    IDE_Morph.prototype.fixLayout = function () {
        [
            this.logo, this.controlBar, this.categories, this.palette,
            this.paletteHandle, this.spriteBar, this.stageHandle,
            this.corralBar, this.corral, this.zoomBar
        ].forEach(pane => {
            if (pane) {pane.isVisible = false; }
        });
        const editor = this.spriteEditor, stage = this.stage;
        if (!editor || !stage) {return; }
        endGesture();
        layoutPanel();
        if (view === 'output') {
            editor.hide();
            stage.setScale(Math.max(0.1, Math.min(
                (this.width() - 24) / stage.dimensions.x,
                (this.height() - 24) / stage.dimensions.y
            )));
            stage.setCenter(this.center());
        } else {
            const left = panelInset() / ZOOM, right = deskOn ? DESK / ZOOM : 0;
            editor.show();
            // room to pan the first block out from under the sprite and project names
            editor.padding = TOP / ZOOM;
            // room to pan the last block across the whole view
            editor.growth = new Point(
                Math.max(0, this.width() - left - right - 80),
                Math.max(0, this.height() - 80)
            );
            editor.setPosition(new Point(left, 0));
            editor.setExtent(new Point(this.width() - left - right, this.height()));
            if (deskOn) { // beside the scripts, at full size
                stage.setScale((DESK - 32) / ZOOM / stage.dimensions.x);
                stage.setPosition(new Point(this.width() - right + 16 / ZOOM, DESK_TOP / ZOOM));
            } else {
                // out of sight, yet "visible", so programs behave as usual
                stage.setPosition(new Point(this.width() + 1000, 0));
            }
            if (world) {windows().forEach(fitWindow); }
        }
        this.changed();
    };

    IDE_Morph.prototype.setExtent = function (extent) {
        IDE_Morph.uber.setExtent.call(this, extent);
        this.fixLayout();
    };

    IDE_Morph.prototype.toggleAppMode = function () {
        this.isAppMode = view === 'output';
        this.setColor(this.isAppMode ? this.appModeColor : this.backgroundColor);
        this.fixLayout();
    };

    IDE_Morph.prototype.render = Morph.prototype.render;

    const createSpriteEditor = IDE_Morph.prototype.createSpriteEditor;
    IDE_Morph.prototype.createSpriteEditor = function () {
        createSpriteEditor.call(this);
        const frame = this.spriteEditor;
        frame.adjustScrollBars = function () {
            ScrollFrameMorph.prototype.adjustScrollBars.call(this);
            this.hBar.isVisible = false;
            this.vBar.isVisible = false;
        };
        frame.contents.adjustBounds();
    };

    const createPalette = IDE_Morph.prototype.createPalette;
    IDE_Morph.prototype.createPalette = function () {
        panelDirty = true;
        return createPalette.apply(this, arguments);
    };

    // Snap's help pictures (93 MB) are not bundled; custom blocks keep their own help
    const blockMenu = BlockMorph.prototype.userMenu;
    BlockMorph.prototype.userMenu = function () {
        const menu = blockMenu.apply(this, arguments);
        if (menu && !this.isCustomBlock) {
            menu.items = menu.items.filter(item => item[1] !== 'showHelp');
        }
        return menu;
    };

    // Undo is offered in our own toast and window frame, not in Snap's tiny toolbar
    ScriptsMorph.prototype.updateToolbar = nop;

    // The dialogs that Snap! draws need the whole screen at a readable size
    const popUp = DialogBoxMorph.prototype.popUp;
    DialogBoxMorph.prototype.popUp = function () {
        if (view === 'work' && !this.isNative) {
            setPanel(false);
            if (zoom < 1) {setZoom(1); }
        }
        const answer = popUp.apply(this, arguments);
        if (isWindow(this)) {
            showWindow();
        }
        return answer;
    };

    // Windows ------------------------------------------------------------

    /*
        The block editor and the table view hold live Snap! content. They fill
        the screen below a title bar of our own, see showWindow().
    */
    const WINDOW_BAR = 56; // px, as in editor.css

    function isWindow(morph) {
        return morph instanceof BlockEditorMorph || morph instanceof TableDialogMorph;
    }

    function windows() {
        return world.children.filter(each => isWindow(each) && each.isVisible);
    }

    function topWindow() {
        return windows().pop() || null;
    }

    function fitWindow(morph) {
        const left = panelInset() / ZOOM, top = WINDOW_BAR / ZOOM;
        morph.setPosition(new Point(left, top));
        morph.setExtent(new Point(
            (window.innerWidth) / ZOOM - left, window.innerHeight / ZOOM - top
        ));
    }

    [BlockEditorMorph, TableDialogMorph].forEach(kind => {
        kind.prototype.setInitialDimensions = function () {fitWindow(this); };
        kind.prototype.fixLayout = function () {
            [this.label, this.buttons, this.handle].forEach(each => {
                if (each) {each.hide(); }
            });
            this.removeShadow();
            if (this.body) {
                this.body.setPosition(this.position());
                this.body.setExtent(this.extent());
            }
        };
        kind.prototype.render = function (ctx) {
            ctx.fillStyle = '#2f2f33';
            ctx.fillRect(0, 0, this.width(), this.height());
        };
    });

    let shownWindow = null;

    function showWindow() {
        const top = view === 'work' ? topWindow() : null, bar = $('windowBar');
        bar.style.left = panelInset() + 'px';
        bar.hidden = !top || (panelOpen && panelCovers());
        document.body.classList.toggle('window', !!top);
        if (top && top.handle && top.handle.isVisible) {top.handle.hide(); }
        if (top === shownWindow) {return; }
        shownWindow = top;
        if (!top) {return; }
        bar.firstElementChild.textContent = top instanceof BlockEditorMorph ?
            'Edit \u201c' + top.definition.abstractBlockSpec().replace(/\s+/g, ' ').trim() + '\u201d'
            : 'Table';
        $('windowUndo').hidden = !(top instanceof BlockEditorMorph);
        $('windowUndo').style.display = $('windowUndo').hidden ? 'none' : '';
        bar.lastElementChild.replaceChildren(...top.buttons.children.slice().reverse().map(each => {
            const isMain = each.action === 'ok',
                button = element('button', isMain ? 'main' : '', isMain ? 'Done' : each.labelString.trim());
            button.onclick = () => {
                world.stopEditing();
                each.trigger();
                ide.recordUnsavedChanges();
                showWindow();
                if (each.action === 'updateDefinition') {toast('Applied'); }
            };
            return button;
        }));
    }

    // The value of a variable has a menu on the Output screen, unlike in Snap's
    // own presentation mode
    const watcherMenu = WatcherMorph.prototype.userMenu;
    WatcherMorph.prototype.userMenu = function () {
        const was = ide.isAppMode;
        ide.isAppMode = false;
        try {
            return watcherMenu.call(this);
        } finally {
            ide.isAppMode = was;
        }
    };

    // Snap! keeps a hidden text field focused, to hear a real keyboard. The
    // on-screen keyboard must only come up while some text is being edited.
    const edit = WorldMorph.prototype.edit, stopEditing = WorldMorph.prototype.stopEditing;
    WorldMorph.prototype.edit = function (text) {
        if (this.lastEditedText === text) {return; } // already being edited
        if (!isNil(this.lastEditedText)) {this.stopEditing(); }
        this.keyboardHandler.blur(); // the new mode counts from the next focus
        this.keyboardHandler.inputMode = 'text';
        edit.call(this, text);
        if (!this.cursor) {this.keyboardHandler.inputMode = 'none'; }
    };
    WorldMorph.prototype.stopEditing = function () {
        const editing = !!this.cursor;
        stopEditing.call(this);
        if (editing && MorphicPreferences.isTouchDevice) {this.keyboardHandler.blur(); }
        this.keyboardHandler.inputMode = 'none';
    };

    // Zoom and pan -------------------------------------------------------

    function panelInset() {
        return panelOpen && !panelCovers() ? panelWidth() : 0;
    }

    // the width of the page apart from the stage column
    function room() {
        return window.innerWidth - (deskOn ? DESK : 0);
    }

    function panelWidth() {
        const width = room();
        if (panelFull) {return width; }
        return Math.round(Math.max(MIN_PANEL, Math.min(
            width, panelShare === null ? (deskOn ? DEFAULT_PANEL : Math.max(width / 2, DEFAULT_PANEL))
                : panelShare * width
        )));
    }

    // too little of the working screen is left to drop a block on
    function panelCovers() {
        return room() - panelWidth() < MIN_WORK;
    }

    function layoutPanel() {
        const panel = $('panel'), grip = $('grip'), width = panelWidth(),
            wide = panelFull || width >= 790;
        panel.style.width = width + 'px';
        panel.style.setProperty('--cols', Math.max(3, Math.floor((width - 8) / 76)));
        panel.classList.toggle('full', panelFull);
        panel.classList.toggle('wide', wide);
        grip.style.left = Math.min(width, room() - safeRight - 12) + 'px';
        grip.setAttribute('aria-valuenow', Math.round(100 * width / room()));
        document.body.classList.toggle('covered', panelOpen && panelCovers());
    }

    function enablePanelGrip() {
        const grip = $('grip');
        let drag = null, frame = 0;

        grip.addEventListener('pointerdown', event => {
            if (drag) {return; }
            world.stopEditing();
            drag = {id: event.pointerId, offset: event.clientX - grip.offsetLeft - 7};
            grip.setPointerCapture(event.pointerId);
        });
        grip.addEventListener('pointermove', event => {
            if (!drag || event.pointerId !== drag.id) {return; }
            const x = event.clientX - drag.offset, width = room();
            panelFull = x > width - 40 - safeRight;
            if (!panelFull) {panelShare = Math.max(MIN_PANEL, x) / width; }
            cancelAnimationFrame(frame);
            frame = requestAnimationFrame(() => ide.fixLayout());
        });
        const end = event => {
            if (!drag || event.pointerId !== drag.id) {return; }
            drag = null;
            cancelAnimationFrame(frame);
            const top = $('blocks').scrollTop;
            setPanel(true, panelFull);
            $('blocks').scrollTop = top;
            savePanelWidth();
        };
        grip.addEventListener('pointerup', end);
        grip.addEventListener('pointercancel', end);
    }

    function savePanelWidth() {
        post({type: 'panelWidth', value: panelFull ? 1 : panelShare});
    }

    function applyZoom(factor) {
        ZOOM = factor; // Morphic's own global magnification
        world.fillPage();
    }

    function setZoom(factor, clientX, clientY) {
        endGesture();
        const frame = ide.spriteEditor,
            // Snap! trims empty space off the contents, so measure from a block
            mark = frame.contents.children[0] || frame.contents,
            x = clientX ?? (panelInset() + window.innerWidth) / 2,
            y = clientY ?? window.innerHeight / 2,
            anchor = new Point(x, y).divideBy(ZOOM).subtract(mark.position());
        zoom = Math.max(MIN_ZOOM, Math.min(MAX_ZOOM, factor));
        if (view === 'work') {
            applyZoom(zoom);
            const delta = new Point(x, y).divideBy(ZOOM)
                .subtract(anchor).subtract(mark.position());
            pan(frame, delta.x, delta.y);
        }
        $('zoomLabel').textContent = Math.round(zoom * 100) + '%';
    }

    function pan(frame, dx, dy) {
        frame.scrollX(dx);
        frame.scrollY(dy);
        frame.adjustScrollBars();
    }

    function scripts() {
        return ide.spriteEditor.contents;
    }

    // smallest: fits less than everything, rather than be too small to read
    function zoomToFit(smallest) {
        const all = scripts().children.filter(m => m.isVisible);
        if (!all.length) {return setZoom(1); }
        const box = all.map(m => m.fullBounds()).reduce((a, b) => a.merge(b)),
            wide = window.innerWidth - panelInset();
        setZoom(Math.max(smallest || MIN_ZOOM, Math.min(
            1,
            (wide - 48) / box.width(),
            (window.innerHeight - 148) / box.height()
        )));
        const now = all.map(m => m.fullBounds()).reduce((a, b) => a.merge(b)),
            frame = ide.spriteEditor;
        pan(frame, frame.left() + 24 / ZOOM - now.left(), TOP / ZOOM - now.top());
    }

    // Touch --------------------------------------------------------------

    /*
        In a scripting area: tap works as in Snap!, moving a finger pans,
        two fingers zoom and a long press lifts a block. A long press that is
        released in place opens Snap's menu for that block instead.
        Everywhere else (stage, menus, dialogs) Snap handles touch itself.
    */
    let gesture = null;

    function scriptsFrameAt(hand) {
        const scriptsMorph = hand.morphAtPointer().parentThatIsA(ScriptsMorph);
        return view === 'work' && scriptsMorph ?
            scriptsMorph.parentThatIsA(ScrollFrameMorph) : null;
    }

    function touchPoint(touch) {
        return {x: touch.clientX, y: touch.clientY, pageX: touch.pageX, pageY: touch.pageY};
    }

    const stockStart = HandMorph.prototype.processTouchStart,
        stockMove = HandMorph.prototype.processTouchMove,
        stockEnd = HandMorph.prototype.processTouchEnd;

    HandMorph.prototype.processTouchStart = function (event) {
        MorphicPreferences.isTouchDevice = true;
        if (event.cancelable) {event.preventDefault(); }
        if (gesture && gesture.type === 'lift') {return; }
        if (event.touches.length === 2 && !gesture && !this.mouseButton) {
            // both fingers landed at once
            this.processMouseMove(touchPoint(event.touches[0]));
            gesture = {frame: scriptsFrameAt(this)};
        }
        if (event.touches.length === 2 && gesture && gesture.frame === ide.spriteEditor) {
            clearTimeout(gesture.timer);
            endGesture(); // a pan that got a second finger
            gesture = {
                type: 'pinch', frame: gesture.frame, zoom: zoom, next: zoom,
                distance: touchDistance(event), from: middle(event), to: middle(event)
            };
            GestureLayer.begin(gesture.frame, 0.5);
            return;
        }
        if (event.touches.length !== 1) {
            if (gesture && !gesture.type) {gesture = null; }
            return;
        }
        const touch = touchPoint(event.touches[0]);
        this.processMouseMove(touch); // update my position
        const frame = scriptsFrameAt(this);
        if (!frame) {
            gesture = null;
            stockStart.call(this, event);
            return;
        }
        this.destroyTemporaries();
        gesture = {
            type: 'press', frame: frame, start: touch, last: touch, vx: 0, vy: 0,
            time: performance.now(),
            timer: setTimeout(() => lift(this), HOLD_MS)
        };
    };

    HandMorph.prototype.processTouchMove = function (event) {
        if (!gesture) {
            if (this.touchStartPosition) {stockMove.call(this, event); }
            return;
        }
        if (gesture.type === 'pinch') {
            if (event.touches.length < 2) {return; }
            gesture.next = Math.max(MIN_ZOOM, Math.min(
                MAX_ZOOM, gesture.zoom * touchDistance(event) / gesture.distance
            ));
            gesture.to = middle(event);
            if (!GestureLayer.active) {GestureLayer.begin(gesture.frame, 0.5); }
            GestureLayer.zoomTo(gesture.next / gesture.zoom, gesture.from, gesture.to);
            $('zoomLabel').textContent = Math.round(gesture.next * 100) + '%';
            return;
        }
        const touch = touchPoint(event.touches[0]);
        if (gesture.type === 'lift') {
            if (!gesture.moved && distance(touch, gesture.start) < SLOP) {return; }
            gesture.moved = true;
            this.processMouseMove(touch);
            setOverBin(isOverBin(touch));
            showHeldAboveBin(this);
            return;
        }
        if (gesture.type === 'press') {
            if (distance(touch, gesture.start) < SLOP) {return; }
            clearTimeout(gesture.timer);
            gesture.type = 'pan';
        }
        if (gesture.type === 'pan') {
            const dx = touch.x - gesture.last.x, dy = touch.y - gesture.last.y,
                now = performance.now(), ms = Math.max(1, now - gesture.time);
            moveFrame(gesture.frame, dx, dy);
            // speed in px per ms, evened out over the last few events
            gesture.vx = gesture.vx * 0.4 + dx / ms * 0.6;
            gesture.vy = gesture.vy * 0.4 + dy / ms * 0.6;
            gesture.last = touch;
            gesture.time = now;
        }
    };

    HandMorph.prototype.processTouchEnd = function (event) {
        const done = gesture;
        if (!done) {
            stockEnd.call(this, event);
            return;
        }
        if (done.type === 'pinch') {
            endPinch(done);
            // ignore the finger that is still down
            gesture = event.touches.length ? {type: 'idle'} : null;
            return;
        }
        if (event.touches.length) {return; }
        clearTimeout(done.timer);
        gesture = null;
        if (done.type === 'press') { // a tap: let Snap! handle it
            this.processMouseDown({button: 0});
            this.morphToGrab = null;
            this.processMouseUp({button: 0});
        } else if (done.type === 'pan') {
            if (performance.now() - done.time < 60) {
                glide(done);
            } else {
                endGesture();
            }
        } else if (done.type === 'lift') {
            endLift(this, done);
        }
    };

    function touchCancelled() {
        const done = gesture, hand = world.hand;
        gesture = null;
        if (!done) {
            stockEnd.call(hand);
            return;
        }
        clearTimeout(done.timer);
        if (done.type === 'pinch') {endPinch(done); }
        endGesture();
        if (done.type === 'lift') {
            setOverBin(false);
            $('ghost').style.display = 'none';
            document.body.classList.remove('lifted');
            putBack(hand);
        }
    }

    function distance(a, b) {
        return Math.hypot(a.x - b.x, a.y - b.y);
    }

    function touchDistance(event) {
        return Math.max(1, distance(
            touchPoint(event.touches[0]), touchPoint(event.touches[1])
        ));
    }

    function middle(event) {
        const a = event.touches[0], b = event.touches[1];
        return {x: (a.clientX + b.clientX) / 2, y: (a.clientY + b.clientY) / 2};
    }

    // dx, dy in screen pixels; answers whether there was room to move
    function moveFrame(frame, dx, dy) {
        if (frame !== ide.spriteEditor) { // the block editor, inside a dialog
            pan(frame, dx / ZOOM, dy / ZOOM);
            return true;
        }
        if (!GestureLayer.active) {GestureLayer.begin(frame, 0.35); }
        return GestureLayer.moveBy(dx, dy);
    }

    // put the blocks where the moving picture is now
    function endGesture() {
        gliding = 0;
        GestureLayer.end();
    }

    function endPinch(pinch) {
        GestureLayer.end(() => {
            pan(
                pinch.frame,
                (pinch.to.x - pinch.from.x) / ZOOM,
                (pinch.to.y - pinch.from.y) / ZOOM
            );
            setZoom(pinch.next, pinch.to.x, pinch.to.y);
        });
    }

    // slows down by time, so it feels the same on 60 and 120 Hz screens
    let gliding = 0;
    function glide(from) {
        let vx = from.vx, vy = from.vy, last = performance.now();
        const id = last;
        gliding = id;
        requestAnimationFrame(function step(now) {
            if (gliding !== id) {return; } // something else took over
            const ms = Math.max(0, Math.min(50, now - last));
            last = now;
            const moved = moveFrame(from.frame, vx * ms, vy * ms),
                slower = Math.exp(-ms / 250);
            vx *= slower;
            vy *= slower;
            if (Math.hypot(vx, vy) < 0.02 || (ms && !moved)) {
                endGesture();
                return;
            }
            requestAnimationFrame(step);
        });
    }

    // Lifting, dropping and deleting blocks ------------------------------

    function lift(hand) {
        const morph = hand.morphAtPointer(),
            target = morph.parentThatIsA(BlockMorph, CommentMorph) && morph.rootForGrab();
        let grabbed = null;
        if (target && target.isDraggable) {
            grabbed = target.selectForEdit ? target.selectForEdit() : target;
        } else if (target && target.isTemplate) { // e.g. a parameter in a block definition
            grabbed = copyOfTemplate(target);
        }
        if (!grabbed) { // empty area: Snap's own menu
            gesture = {type: 'idle'};
            openMenu(hand);
            return;
        }
        gesture.type = 'lift';
        gesture.scripts = gesture.frame.contents;
        hand.grab(grabbed);
        if (target !== grabbed && target.isTemplate) {
            hand.grabOrigin = target.situation();
        }
        $('toast').classList.remove('on');
        document.body.classList.add('lifted');
        post({type: 'haptic'});
    }

    function endLift(hand, done) {
        const deleting = done.moved && $('bin').classList.contains('over');
        setOverBin(false);
        $('ghost').style.display = 'none';
        document.body.classList.remove('lifted');
        if (deleting) {
            deleteHeld(hand, done.scripts);
        } else {
            hand.processMouseUp({button: 0}); // drop
            if (!done.moved) {openMenu(hand); }
        }
    }

    function openMenu(hand) {
        hand.processMouseDown({button: 2});
        hand.processMouseUp({button: 2});
    }

    function emptyHand(hand) {
        const held = hand.children[0];
        hand.changed();
        hand.children = [];
        hand.cachedFullImage = null;
        hand.cachedFullBounds = null;
        hand.alpha = 1;
        hand.setExtent(new Point());
        if (held && !held.noDropShadow) {held.removeShadow(); }
        return held;
    }

    function deleteHeld(hand, from) {
        const palette = ide.palette, held = emptyHand(hand);
        if (!held) {return; }
        palette.add(held); // the same path as dropping on Snap's palette
        palette.reactToDropOf(held, hand);
        if (held instanceof BlockMorph) {
            undoTarget = from;
            toast('Block deleted', true);
        } else {
            toast('Comment deleted');
        }
    }

    function putBack(hand) {
        const origin = hand.grabOrigin, held = emptyHand(hand);
        if (held && origin) {held.slideBackTo(origin); }
    }

    // the drop area is larger than the icon and reaches into the corner
    function isOverBin(touch) {
        const bin = $('bin'); // offsets, as the icon itself grows
        return touch.x > bin.offsetLeft - 24 &&
            touch.y < bin.offsetTop + bin.offsetHeight + 24;
    }

    // the canvas is behind the bin, so draw the held block once more above it
    function showHeldAboveBin(hand) {
        const ghost = $('ghost'), bin = $('bin').getBoundingClientRect(),
            box = hand.children[0].fullBounds(), image = hand.cachedFullImage,
            left = box.left() * ZOOM, top = box.top() * ZOOM,
            near = !!image && box.right() * ZOOM > bin.left - 40 &&
                left < bin.right + 40 && top < bin.bottom + 40;
        if (near) {
            if (ghost.firstChild !== image) {ghost.replaceChildren(image); }
            image.style.display = 'block';
            image.style.width = box.width() * ZOOM + 'px';
            ghost.style.transform = 'translate(' + left + 'px,' + top + 'px)';
        }
        ghost.style.display = near ? 'block' : 'none';
    }

    function setOverBin(over) {
        $('bin').classList.toggle('over', over);
    }

    function copyOfTemplate(template) {
        if (template instanceof BlockMorph) {trackBlockUsed(template); }
        const block = template.fullCopy();
        block.isTemplate = false;
        block.isDraggable = true;
        if (block.reactToTemplateCopy) {block.reactToTemplateCopy(); }
        return block;
    }

    // Block panel --------------------------------------------------------

    const SLIDE = {duration: 220, easing: 'cubic-bezier(.2, 0, 0, 1)'};
    let sliding = [];

    // The panel moves in from the left, and the scripts make room for it. Both
    // already are in their new place, so this only moves pictures.
    function slidePanel(open, inset) {
        const panel = $('panel'), grip = $('grip'), width = panel.offsetWidth;
        sliding.forEach(each => each.cancel());
        if (view !== 'work' || matchMedia('(prefers-reduced-motion: reduce)').matches) {
            sliding = [];
            return false;
        }
        const path = [{transform: 'translateX(' + -(width + 8) + 'px)'}, {transform: 'none'}];
        if (!open) {path.reverse(); }
        sliding = [panel, grip].map(each => each.animate(path, SLIDE));
        if (inset) {
            sliding.push($('world').animate([
                {transform: 'translateX(' + (open ? -inset : inset) + 'px)'}, {transform: 'none'}
            ], SLIDE));
        }
        return sliding[0];
    }

    function setPanel(open, full) {
        const was = panelOpen, oldInset = panelInset();
        panelOpen = open;
        if (full !== undefined) {panelFull = full; }
        const wasAway = $('panel').classList.contains('away');
        if (open || !was) {$('panel').hidden = !open; }
        $('panel').classList.remove('away');
        layoutPanel();
        if (open) {renderPanel(); }
        if (view === 'work') {ide.fixLayout(); }
        if (open && !was) {
            slidePanel(true, panelInset());
        } else if (was && !open) {
            const slide = !wasAway && slidePanel(false, oldInset);
            if (slide) {
                slide.onfinish = () => {if (!panelOpen) {$('panel').hidden = true; } };
            } else {
                $('panel').hidden = true;
            }
        }
        showWindow();
        sendState();
    }

    function libraryNames() {
        return Array.from(SpriteMorph.prototype.customCategories.keys()).sort();
    }

    function icon(path) {
        return '<svg viewBox="0 0 24 24"><path d="' + path + '"/></svg>';
    }

    function element(tag, className, text) {
        const el = document.createElement(tag);
        if (className) {el.className = className; }
        if (text) {el.textContent = text; }
        return el;
    }

    function renderPanel() {
        const tabs = $('tabs'), tools = element('div'),
            all = CATEGORIES.concat(
                libraryNames().map(name => {
                    const color = SpriteMorph.prototype.customCategories.get(name) || ROSE;
                    return [name, name, color.toString(), textOn(color)];
                })
            );
        panelDirty = false;
        if (!all.some(each => each[0] === category)) {category = 'motion'; }

        tabs.textContent = '';
        tools.id = 'panelTools';
        tools.append(
            toolButton(
                panelFull ? 'Half width' : 'Full width',
                panelFull ? 'M4 14h6v6M20 10h-6V4M14 10l7-7M10 14l-7 7'
                    : 'M15 3h6v6M9 21H3v-6M21 3l-7 7M3 21l7-7',
                () => {
                    setPanel(true, !panelFull);
                    savePanelWidth();
                }
            ),
            toolButton('Close blocks', 'M6 6l12 12M18 6L6 18', () => setPanel(false))
        );
        tabs.append(tools);
        all.forEach(([key, label, color, textColor], index) => {
            const tab = element('button', 'tab');
            tab.append(element('i'), element('span', '', label));
            tab.style.setProperty('--c', color);
            tab.style.setProperty('--on', textColor);
            tab.setAttribute('aria-pressed', key === category);
            tab.onclick = () => {
                if (key !== category) {track('block_category_open', {category: safeCategory(key)}); }
                category = key;
                renderPanel();
                $('blocks').scrollTop = 0;
            };
            if (index >= CATEGORIES.length) {onLongPress(tab, () => post({type: 'libraryMenu', name: key})); }
            tabs.append(tab);
            const text = tab.lastChild; // long library names get two lines
            if (text.scrollWidth > text.clientWidth) {
                text.textContent = label.replace(/([a-z])(?=[A-Z])|_/g, '$&\u200b');
                tab.classList.add('long');
            }
        });
        renderBlocks();
    }

    function toolButton(label, path, action) {
        const button = element('button');
        button.setAttribute('aria-label', label);
        button.innerHTML = icon(path);
        button.onclick = action;
        return button;
    }

    function onLongPress(el, action) {
        let timer = 0;
        el.addEventListener('pointerdown', () => {
            timer = setTimeout(action, 600);
        });
        ['pointerup', 'pointercancel', 'pointerleave'].forEach(type =>
            el.addEventListener(type, () => clearTimeout(timer))
        );
    }

    function templates(key) {
        const sprite = ide.currentSprite,
            from = cat => sprite.getPrimitiveTemplates(cat)
                .concat(sprite.customBlockTemplatesForCategory(cat));
        let list = from(key);
        if (key === 'variables') {
            list = list.concat(
                sprite.customBlockTemplatesForCategory('lists'),
                sprite.customBlockTemplatesForCategory('other')
            );
        }
        return list.filter(each => each instanceof BlockMorph);
    }

    function renderBlocks() {
        const box = $('blocks');
        box.textContent = '';
        if (category === 'variables') {
            box.append(actionButton('Make a variable', () => post({type: 'makeVariable'})));
            const names = ide.currentSprite.deletableVariableNames();
            if (names.length) {
                box.append(actionButton(
                    'Delete a variable',
                    () => post({type: 'deleteVariable', names: names})
                ));
            }
            box.append(actionButton('Make a block', () => {
                setPanel(false);
                ide.currentCategory = 'variables';
                ide.currentSprite.makeBlock();
            }));
        }
        const list = templates(category);
        list.forEach(template => {
            const button = element('button', 'blk');
            button.setAttribute('aria-label', template.abstractBlockSpec().replace(/\s+/g, ' '));
            button.append(picture(template));
            enableBlockDrag(button, template);
            box.append(button);
        });
        if (!list.length) {
            box.append(element('div', 'empty', 'No blocks here yet.'));
        }
    }

    function actionButton(label, action) {
        const button = element('button', 'act', label);
        button.onclick = action;
        return button;
    }

    function picture(template, scale) {
        const image = template.fullImage();
        image.style.width = image.width * (scale || 1 / SCALE) + 'px';
        return image;
    }

    /*
        Tap adds the block. Moving sideways, or holding, drags it. Moving up
        or down scrolls, which the browser does (touch-action: pan-y) and then
        reports as pointercancel.
    */
    function enableBlockDrag(button, template) {
        let press = null;

        button.addEventListener('pointerdown', event => {
            if (press || event.button) {return; }
            press = {id: event.pointerId, x: event.clientX, y: event.clientY, dragging: false};
            press.timer = setTimeout(() => {
                if (press) {
                    post({type: 'haptic'});
                    begin(press.x, press.y);
                }
            }, HOLD_MS);
            button.setPointerCapture(event.pointerId);
        });
        button.addEventListener('pointermove', event => {
            if (!press || event.pointerId !== press.id) {return; }
            if (!press.dragging) {
                const dx = event.clientX - press.x, dy = event.clientY - press.y;
                if (Math.hypot(dx, dy) < SLOP) {return; }
                if (event.pointerType === 'touch' && Math.abs(dy) > Math.abs(dx)) {
                    clearTimeout(press.timer);
                    return;
                }
                begin(press.x, press.y);
            }
            move(event);
        });
        button.addEventListener('pointerup', event => {
            if (!press || event.pointerId !== press.id) {return; }
            const was = press,
                still = Math.hypot(event.clientX - was.x, event.clientY - was.y) < SLOP;
            stop();
            if (was.dragging) {
                drop(event);
            } else if (still) {
                addBlock(template);
            }
        });
        button.addEventListener('pointercancel', () => {
            const was = press;
            stop();
            if (was && was.dragging) {cancel(); }
        });
        // once a block is held, the finger must not scroll the list
        button.addEventListener('touchmove', event => {
            if (press && press.dragging && event.cancelable) {event.preventDefault(); }
        }, {passive: false});

        function stop() {
            if (press) {clearTimeout(press.timer); }
            press = null;
        }

        function begin(x, y) {
            const hand = world.hand, ghost = $('ghost'), block = copyOfTemplate(template),
                box = button.firstChild.getBoundingClientRect(),
                // where on the block the finger is, in Morphic coordinates
                grip = new Point(x - box.left, y - box.top).multiplyBy(SCALE);
            clearTimeout(press.timer);
            $('toast').classList.remove('on');
            press.dragging = true;
            hand.destroyTemporaries();
            hand.setPosition(new Point(x, y).divideBy(ZOOM));
            block.setPosition(hand.position().subtract(grip));
            hand.grab(block);
            hand.grabOrigin = { // undoing the drop removes the block again
                origin: ide.palette.contents,
                position: new Point()
            };
            ghost.textContent = '';
            ghost.append(picture(template, ZOOM));
            press.grip = grip.multiplyBy(ZOOM);
            if (panelCovers()) {$('panel').classList.add('away'); }
            move({clientX: x, clientY: y, pageX: x, pageY: y});
        }

        function overPanel(event) {
            return event.clientX < panelInset();
        }

        function move(event) {
            const ghost = $('ghost');
            world.hand.processMouseMove(event);
            // the canvas is behind the panel, so draw the block above it
            ghost.style.display = overPanel(event) ? 'block' : 'none';
            ghost.style.transform = 'translate(' + (event.clientX - press.grip.x) +
                'px,' + (event.clientY - press.grip.y) + 'px)';
        }

        function drop(event) {
            $('ghost').style.display = 'none';
            if (overPanel(event)) {
                cancel();
                return;
            }
            world.hand.processMouseMove(event);
            world.hand.drop();
            if (panelCovers()) {setPanel(false); }
        }

        function cancel() {
            const held = emptyHand(world.hand);
            $('ghost').style.display = 'none';
            $('panel').classList.remove('away');
            if (held) {held.destroy(); }
        }
    }

    // Tap: put the block on the first free spot in view
    function addBlock(template) {
        if (panelCovers()) {setPanel(false); }
        $('toast').classList.remove('on');
        const open = topWindow(),
            area = open instanceof BlockEditorMorph ? open.body.contents : scripts();
        placeBlock(
            copyOfTemplate(template), area, null, {origin: ide.palette.contents, position: new Point()}
        );
    }

    // puts a block or comment on a free spot, best of all at "wish"
    function placeBlock(block, area, wish, origin) {
        const target = area.selectForEdit(), frame = area.parentThatIsA(ScrollFrameMorph),
            taken = target.children.map(each => each.fullBounds().expandBy(6)),
            size = block.fullBounds().extent(),
            left = frame.left() + 24,
            top = frame.top() + (frame === ide.spriteEditor ? TOP : 12) / ZOOM,
            right = Math.max(left + 1, frame.right() - size.x - 12),
            bottom = frame.bottom() - size.y - 12;
        let spot = wish && !taken.some(each => each.intersects(wish.extent(size))) ? wish : null;
        for (let x = left; x < right && !spot; x += 40) {
            for (let y = top; y < bottom && !spot; y += 10) {
                const here = new Point(x, y), box = here.extent(size);
                if (!taken.some(each => each.intersects(box))) {spot = here; }
            }
        }
        if (!spot) { // the view is full: go below everything
            spot = new Point(left, Math.max(top, ...taken.map(each => each.bottom())) + 12);
        }
        target.add(block);
        block.setPosition(spot);
        if (block.fixBlockColor) {block.fixBlockColor(); }
        target.clearDropInfo();
        target.lastDroppedBlock = block;
        target.recordDrop(origin);
        block.justDropped();
        target.adjustBounds();
        if (block.bottom() > frame.bottom()) {
            pan(frame, 0, frame.bottom() - 70 / ZOOM - block.bottom());
        }
    }

    // Messages -----------------------------------------------------------

    function toast(text, canUndo) {
        clearTimeout(toastTimer);
        $('toast').firstElementChild.textContent = text;
        $('toast').classList.toggle('undo', !!canUndo);
        $('toast').classList.add('on');
        toastTimer = setTimeout(() => $('toast').classList.remove('on'), canUndo ? 6000 : 2500);
    }

    // The stage column on computers ---------------------------------------

    function showDeskSprites() {
        const all = [ide.stage].concat(ide.sprites.asArray()),
            key = all.map(each => [
                each.name, each.costume ? each.costume.version : '', each.isVisible,
                each === ide.currentSprite
            ].join('|')).join('/');
        if (key === lastDesk) {return; }
        lastDesk = key;
        const list = Sprites.api.sprites().sprites;
        list.sort((a, b) => a.stage - b.stage); // the stage last, as on the Sprites screen
        $('deskSprites').replaceChildren(...list.map(each => {
            const button = element('button', each.current ? 'on' : '');
            button.setAttribute('aria-label', 'Open ' + each.name);
            const picture = document.createElement('img');
            picture.alt = '';
            picture.src = each.picture;
            button.append(picture, element('span', '', each.name));
            button.onclick = () => {
                try {
                    Sprites.api.openSprite({id: each.id});
                } catch (err) {
                    toast(err.message);
                }
            };
            return button;
        }), (() => {
            const add = element('button', 'add');
            add.setAttribute('aria-label', 'Add or change sprites');
            add.append(element('b', '', '+'), element('span', '', 'Sprites'));
            add.onclick = () => post({type: 'sprites'});
            return add;
        })());
    }

    // Views --------------------------------------------------------------

    function show(next) {
        if (view !== next) {
            world.stopEditing();
            world.hand.destroyTemporaries();
            if (world.activeMenu) {world.activeMenu.destroy(); }
            view = next;
            document.body.className = 'view-' + next;
            document.body.classList.toggle('covered', panelOpen && panelCovers());
            $('toast').classList.remove('on');
            ide.toggleAppMode();
            applyZoom(next === 'output' ? 1 : zoom);
            world.children.forEach(each => {
                if (each instanceof DialogBoxMorph && !each.isNative) {
                    each[next === 'output' ? 'hide' : 'show']();
                }
            });
            world.keyboardFocus = ide.stage;
            if (next === 'work' && panelOpen && panelDirty) {renderPanel(); }
            showWindow();
        }
        sendState();
    }

    // the sprite whose scripts are on the screen
    function sendSprite() {
        const key = Sprites.currentKey();
        if (key === lastSprite) {return; }
        lastSprite = key;
        const sprite = Sprites.current();
        $('sprite').children[0].src = sprite.picture;
        $('sprite').children[1].textContent = sprite.name;
        post(Object.assign({type: 'sprite'}, sprite));
    }

    function sendState() {
        if (!ide || !ide.stage) {return; }
        sendSprite();
        const running = ide.stage.threads.processes.length > 0,
            saved = hasFile && !ide.hasUnsavedEdits(),
            name = ide.getProjectName() || 'Untitled',
            state = {
                type: 'state', view: view, panel: panelOpen, running: running,
                saved: saved, edited: ide.hasUnsavedEdits(), name: name,
                editing: view === 'work' && topWindow() instanceof BlockEditorMorph
            },
            key = JSON.stringify(state);
        if (key === lastState) {return; }
        lastState = key;
        $('name').textContent = name;
        $('saved').textContent = saved ? 'Saved' : 'Not saved';
        $('status').classList.toggle('on', running);
        $('status').lastElementChild.textContent = running ? 'Running' : 'Stopped';
        $('deskStatus').classList.toggle('on', running);
        $('deskStatus').lastElementChild.textContent = running ? 'Running' : 'Stopped';
        $('outputStop').disabled = !running;
        $('workStop').hidden = !running;
        post(state);
    }

    // keep the text being edited above the on-screen keyboard
    function clearKeyboard() {
        const cursor = world.cursor;
        let shift = 0;
        if (keyboardHeight > 0 && cursor) {
            shift = Math.max(0, Math.min(
                keyboardHeight,
                cursor.bottom() * ZOOM + 16 - (window.innerHeight - keyboardHeight)
            ));
        }
        $('world').style.transform = shift ? 'translateY(' + -shift + 'px)' : '';
    }

    function poll(now) {
        if (now - lastPoll < 200) {return; }
        lastPoll = now;
        sendState();
        clearKeyboard();
        document.body.classList.toggle('dialog', world.children.some(each =>
            each instanceof DialogBoxMorph && each.isVisible && !isWindow(each)
        ));
        showWindow();
        if (deskOn && view === 'work') {showDeskSprites(); }
        if (panelOpen && panelDirty && view === 'work' && !world.hand.children.length) {
            renderPanel();
        }
        // keep a copy of unsaved work, in case the phone closes the app
        if (ide.version !== draftVersion && ide.hasUnsavedEdits()) {
            if (changedAt !== ide.version) {
                changedAt = ide.version;
            } else if (Date.now() - changedAt > 1500 && !world.hand.children.length &&
                    !gesture && !world.cursor && !ide.stage.threads.processes.length) {
                saveDraft();
            }
        }
    }

    async function saveDraft() {
        if (isDrafting) {return; }
        const version = ide.version;
        isDrafting = true;
        try {
            const saved = await ProjectSaver.save(ide, 6);
            if (saved) { // else it changed meanwhile: poll() tries again
                draftVersion = version;
                post({
                    type: 'draft', name: ide.getProjectName(),
                    xml: saved.xml, shared: saved.shared
                });
            }
        } catch (err) {
            draftVersion = version;
            console.error('draft failed', err);
        } finally {
            isDrafting = false;
        }
    }

    /*
        The app goes to the background, where the phone can close it at any time.
        poll() waits for a quiet moment to keep a copy, but there may not be one
        any more: so all at once, also while a program runs.
    */
    async function saveDraftNow() {
        if (ide.version === draftVersion || !ide.hasUnsavedEdits()) {return; }
        const version = ide.version, saved = await ProjectSaver.save(ide, Infinity);
        // a block in the hand is not in the copy: poll() makes another one later
        if (!world.hand.children.length) {draftVersion = version; }
        post({
            type: 'draft', name: ide.getProjectName(), xml: saved.xml, shared: saved.shared
        });
    }

    // Projects and libraries ---------------------------------------------

    // leave out anything before the root tag, which Snap's parser rejects
    function fromRoot(xml) {
        return xml.slice(xml.indexOf('<' + rootTag(xml)));
    }

    function rootTag(xml) {
        const match = /^﻿?\s*(?:<\?[^>]*\?>\s*)?(?:<!--[\s\S]*?-->\s*)*<([\w-]+)/.exec(xml);
        return match ? match[1] : null;
    }

    // a block library, or the blocks of a project that is used as one
    function libraryModel(xml) {
        const tag = rootTag(xml);
        if (!['blocks', 'project', 'snapdata'].includes(tag)) {
            throw new Error('This is not a Snap! block library.');
        }
        let model = ide.serializer.parse(fromRoot(xml)), sprites = [];
        if (tag !== 'blocks') {
            const project = tag === 'snapdata' ? model.childNamed('project') : model,
                scenes = project.childNamed('scenes'),
                scene = scenes ?
                    scenes.childrenNamed('scene')[(+scenes.attributes.select || 1) - 1]
                    : project,
                spritesModel = scene.childNamed('stage').childNamed('sprites');
            model = scene.childNamed('blocks');
            if (model) {
                ['palette', 'variables'].forEach(each => {
                    const part = scene.childNamed(each);
                    if (part) {model.children.push(part); }
                });
            }
            sprites = spritesModel ? spritesModel.childrenNamed('sprite') : [];
        }
        if (!model || !blockDefinitions(model).length) {
            throw new Error('This file has no blocks of its own.');
        }
        return {model: model, sprites: sprites};
    }

    function blockDefinitions(model) {
        const local = model.childNamed('local');
        return model.childrenNamed('block-definition')
            .concat(local ? local.childrenNamed('block-definition') : []);
    }

    function libraryCategory(name) {
        return CATEGORIES.some(each => each[0] === name.toLowerCase()) ||
            ['lists', 'other'].includes(name.toLowerCase()) ? name + ' library' : name;
    }

    /*
        Where a library's block goes: into the library's own category, if it has
        any. Such a library may also place blocks in Snap's categories, like
        Operators, and they stay there. All others go into "label".
    */
    function categoryFor(category, own, label) {
        return own.has(category) ||
            (own.size && CATEGORIES.some(each => each[0] === category)) ?
                category : label;
    }

    // the library's own categories that have blocks in them
    function ownCategories(names, blockCategories) {
        return new Set(names.filter(each => blockCategories.includes(each)));
    }

    // the new categories a library needs; assign also puts its blocks into them
    function categoriesOf(model, label, assign) {
        const palette = model.childNamed('palette'),
            own = ownCategories(
                palette ?
                    palette.childrenNamed('category').map(each => each.attributes.name) : [],
                blockDefinitions(model).map(each => each.attributes.category)
            ),
            used = new Set();
        blockDefinitions(model).forEach(each => {
            const name = categoryFor(each.attributes.category, own, label);
            if (assign) {each.attributes.category = name; }
            if (each.attributes.helper !== 'true') {used.add(name); }
        });
        blockDefinitions(model).forEach(each => { // helpers may be all there is
            used.add(categoryFor(each.attributes.category, own, label));
        });
        return newCategories(used);
    }

    function newCategories(used) {
        return Array.from(used).filter(name => !CATEGORIES.some(each => each[0] === name));
    }

    /*
        A library that was saved as a project can need its sprites: blocks "tell"
        them by name and switch to their costumes. Add them without their scripts,
        and give the current sprite the same costumes, unless it has its own look.
    */
    function addHelperSprites(sprites, withCostumes) {
        const isNew = sprites.filter(each =>
                !ide.sprites.asArray().some(sprite => sprite.name === each.attributes.name)
            ),
            current = ide.currentSprite;
        if (!isNew.length) {return; }
        isNew.forEach(model => {
            const costumes = model.childNamed('costumes'),
                list = costumes && costumes.childNamed('list'),
                scriptsModel = model.childNamed('scripts');
            if (scriptsModel) {scriptsModel.children = []; }
            if (!list) {return; }
            list.childrenNamed('item').forEach(item => {
                const costume = item.childNamed('costume');
                if (costume && withCostumes && !current.costumes.asArray().some(each =>
                        each.name === costume.attributes.name)) {
                    current.costumes.add(ide.serializer.loadValue(costume, current));
                }
            });
        });
        const holder = new XML_Element('sprites');
        holder.children = isNew;
        ide.serializer.loadSpritesModel(holder, ide);
    }

    // read straight from the text: parsing a large library takes a while, and
    // a project that was saved here already has it
    function categoriesInText(library) {
        const unescape = text => XML_Element.prototype.unescape(text),
            palette = /<palette>(.*?)<\/palette>/s.exec(library.xml),
            names = Array.from(
                (palette ? palette[1] : '').matchAll(/<category [^>]*?name="([^"]*)"/g),
                match => unescape(match[1])
            ),
            blockCategories = Array.from(
                library.xml.matchAll(/<block-definition [^>]*>/g),
                ([tag]) => unescape((/ category="([^"]*)"/.exec(tag) || ['', ''])[1])
            ),
            own = ownCategories(names, blockCategories),
            label = libraryCategory(library.name),
            used = new Set();
        blockCategories.forEach(each => used.add(categoryFor(each, own, label)));
        return newCategories(used);
    }

    function hasLibrary(library) {
        const names = categoriesInText(library);
        return names.length > 0 && names.every(each =>
            SpriteMorph.prototype.customCategories.has(each)
        );
    }

    // add the libraries that the project does not have yet
    function addLibraries(libraries, isNew) {
        const failed = [];
        (libraries || []).forEach(library => {
            if (library.builtIn) {learnBuiltIn(library.xml); }
            try {
                if (!hasLibrary(library)) {
                    api.importLibrary(Object.assign({withCostumes: isNew}, library));
                }
            } catch (err) {
                console.error(library.name, err);
                failed.push(library.name);
            }
        });
        return failed;
    }

    function loadProject(tag, xml) {
        if (tag !== 'snapdata') {return ide.serializer.load(xml, ide); }
        const model = ide.serializer.parse(xml);
        ide.serializer.loadMediaModel(model.childNamed('media'));
        return ide.serializer.loadProjectModel(
            model.childNamed('project'), ide, model.attributes.remixID
        );
    }

    // The scripts in the working area, without those that start with a hat
    function looseScripts() {
        return ide.currentSprite.scripts.children.filter(each =>
            each instanceof BlockMorph && !(each instanceof HatBlockMorph)
        );
    }

    /*
        Runs the project. The examples from the book have no "when flag clicked"
        block, so the flag would do nothing: then their own scripts run, one after
        the other. A project that is saved from one still works that way as long as
        it has only one script.
    */
    function runProject() {
        ide.runScripts();
        if (ide.stage.threads.processes.length) {return; }
        const loose = looseScripts(),
            fromBook = loose.filter(each => exampleScripts.includes(each));
        runInTurn(fromBook.length ? fromBook : loose.length === 1 ? loose : []);
    }

    function runInTurn([script, ...rest]) {
        if (!script) {return; }
        const process = ide.stage.threads.startProcess(
            script, ide.currentSprite, false, false,
            rest.length ? () => {
                if (process.readyToTerminate) {return; } // by Stop or an error
                // Snap! is still tidying its list of processes
                setTimeout(() => runInTurn(rest));
            } : null
        );
    }

    function opened(name) {
        hadFirstBlock = false;
        exampleScripts = [];
        ide.setProjectName(name || '');
        ide.recordSavedChanges();
        draftVersion = ide.version;
        undoTarget = null;
        panelDirty = true;
        show('work');
        zoomToFit(READABLE);
        $('boot').style.display = 'none';
    }

    const api = {
        blocks() {
            if (view !== 'work') {
                show('work');
                setPanel(true);
            } else {
                setPanel(!panelOpen);
            }
        },

        output() {
            show(view === 'output' ? 'work' : 'output');
        },

        showOutput() {
            show('output');
        },

        work() {
            show('work');
        },

        run() {
            show('output');
            runProject();
        },

        stop() {
            ide.stopAllScripts();
        },

        newProject({libraries}) {
            ide.stopAllScripts();
            LibraryCache.beforeOpening();
            LibraryLoader.begin();
            SpriteMorph.prototype.initBlocks();
            ide.newProject();
            hasFile = false;
            const failed = addLibraries(libraries, true);
            setPanel(false);
            opened('');
            LibraryCache.opened(ide.version);
            return {failed: failed};
        },

        /*
            A new project with an example from the book, see
            lib/book_examples.dart: a <script>, or an <example> with scripts and
            the <blocks> they need. "outdated" if it uses blocks that are not in
            the libraries.
        */
        openExample({xml, name, libraries}) {
            const model = ide.serializer.parse(xml),
                {failed} = api.newProject({libraries: libraries}),
                sprite = ide.currentSprite,
                blocks = model.childNamed('blocks'),
                scale = SyntaxElementMorph.prototype.scale;
            if (blocks) {
                ide.serializer.loadBlocksModel(blocks, ide.stage).global.forEach(def => {
                    def.receiver = ide.stage;
                    ide.stage.globalBlocks.push(def);
                });
                ide.flushPaletteCache();
                ide.refreshPalette();
            }
            (model.tag === 'script' ? [model] : model.childrenNamed('script')).forEach(each => {
                const script = ide.serializer.loadScriptModel(each, sprite),
                    {x = 20, y = 20} = each.attributes;
                script.setPosition(
                    sprite.scripts.topLeft().add(new Point(+x * scale, +y * scale))
                );
                sprite.scripts.add(script);
                script.fixBlockColor(null, true);
            });
            sprite.scripts.adjustBounds();
            sprite.hide(); // the arrow would cover part of the drawing
            opened(name);
            exampleScripts = looseScripts();
            sendState();
            return {
                failed: failed,
                outdated: exampleScripts.some(script => script.allChildren().some(each =>
                    each instanceof BlockMorph && each.selector === 'errorObsolete'
                ))
            };
        },

        openProject({xml, name, saved, edited, libraries}) {
            const tag = rootTag(xml);
            if (tag === 'blocks') {
                throw new Error('This is a block library. Use More, Import library.');
            }
            if (tag !== 'project' && tag !== 'snapdata') {
                throw new Error('This is not a Snap! project file.');
            }
            ide.stopAllScripts();
            (libraries || []).forEach(library => {
                if (library.builtIn) {learnBuiltIn(library.xml); }
            });
            const rest = withLibraryColours(LibraryCache.beforeOpening(fromRoot(xml)));
            SpriteMorph.prototype.initBlocks();
            const keepOld = LibraryLoader.begin();
            LibraryCache.opening();
            let project;
            try {
                project = loadProject(tag, rest);
            } catch (err) {
                LibraryCache.stayWith(ide.stage);
                keepOld();
                throw err;
            }
            ide.openProject(project);
            hasFile = !!saved;
            const failed = addLibraries(libraries, false);
            setPanel(false);
            opened(name || ide.getProjectName());
            if (edited) {
                ide.recordUnsavedChanges();
                draftVersion = 0; // not on this device yet, so keep a draft
            }
            sendState();
            LibraryCache.opened(ide.version);
            return {failed: failed};
        },

        // show the scripts of a sprite, from the Sprites screen
        openSprite(args) {
            Sprites.api.openSprite(args);
            show('work');
            zoomToFit(READABLE);
        },

        /*
            Library blocks show up in categories with the library's own colours
            (rose if it has none), stored in the project.
            Blocks that already are in a category of their own stay in it, the
            others go into one that is named after the library.
        */
        importLibrary({xml, name, withCostumes = true}) {
            // blocks that are built already only need the rest of the file
            const ready = LibraryCache.forImport(xml, ide.stage),
                {model, sprites} = ready && ready.file || libraryModel(xml),
                label = libraryCategory(name),
                names = ready && ready.names || categoriesOf(model, label, true),
                entry = ready ? null : LibraryCache.importing(xml),
                categories = SpriteMorph.prototype.customCategories,
                before = new Map(categories),
                own = coloursInText(xml),
                colourOf = each => own.get(each) || libraryColours.get(each) || ROSE;
            let blocks;
            if (ready) {
                model.children = model.children.filter(each => each.tag !== 'block-definition');
                Object.assign(ready, {file: {model: model, sprites: sprites}, names: names});
            }
            names.forEach(each => categories.set(each, colourOf(each)));
            try {
                blocks = ide.serializer.loadBlocksModel(model, ide.stage);
            } catch (err) {
                SpriteMorph.prototype.customCategories = before;
                throw err;
            }
            names.forEach(each => categories.set(each, colourOf(each)));
            Array.from(categories.keys()).forEach(key => {
                if (!names.includes(key) && !before.has(key)) {categories.delete(key); }
            });
            if (ready) {blocks.global = ready.definitions; } else {entry.definitions = blocks.global; }
            const known = new Set(ide.stage.globalBlocks.map(def => def.blockSpec()));
            if (blocks.global.some(def => known.has(def.blockSpec()))) {
                LibraryLoader.finishNow(); // blocks get replaced: see library_loader.js
            }
            ide.refreshPalette = nop; // once at the end is enough
            try {
                if (ready) {LibraryCache.move(ready, ide.stage); }
                (ready ? [] : blocks.global).forEach(def => {
                    def.receiver = ide.stage;
                    ide.stage.globalBlocks.push(def);
                    ide.stage.replaceDoubleDefinitionsFor(def);
                });
            } finally {
                delete ide.refreshPalette;
            }
            blocks.local.forEach(def => {
                def.receiver = ide.currentSprite;
                ide.currentSprite.customBlocks.push(def);
                ide.currentSprite.replaceDoubleDefinitionsFor(def);
            });
            if (blocks.data) {ide.globalVariables.merge(blocks.data); }
            if (blocks.localData) {ide.currentSprite.variables.merge(blocks.localData); }
            addHelperSprites(sprites, withCostumes);
            ide.flushBlocksCache();
            ide.createCategories();
            ide.refreshPalette();
            ide.autoLoadExtensions();
            ide.recordUnsavedChanges();
            category = names[0];
            return {
                name: names.length === 1 ? names[0] : name,
                categories: names,
                count: blocks.global.concat(blocks.local).filter(def => !def.isHelper).length
            };
        },

        showBlocks() {
            show('work');
            setPanel(true);
        },

        // complete: one file with everything in it, to take out of the app
        async getProject({name, complete}) {
            // a saved project needs its pictures, which the browser decodes a moment later
            for (let i = 0; i < 60 && ide.stage.allAssets().some(each => each.loaded !== true); i += 1) {
                await new Promise(resolve => setTimeout(resolve, 50));
            }
            if (name) {ide.setProjectName(name); }
            let saved = null;
            for (let i = 0; i < 3 && !saved; i += 1) {
                saved = await ProjectSaver.save(ide, 30, complete);
            }
            saved = saved || {xml: ProjectSaver.wholeProject(ide), shared: null};
            return {
                name: ide.getProjectName(),
                version: ide.version,
                xml: saved.xml,
                shared: saved.shared,
                thumbnail: ide.stage.thumbnail(new Point(320, 240)).toDataURL('image/png')
            };
        },

        keepDraft: saveDraftNow,

        getShared({hash}) {
            return {text: ProjectSaver.sharedText(hash)};
        },

        // version: what was written, so edits made meanwhile stay "Not saved"
        markSaved({version}) {
            hasFile = true;
            if (ide.version === version) {
                ide.recordSavedChanges();
                // saving changed nothing in the blocks: what was checked still holds
                LibraryCache.stillSame(version, ide.version);
                draftVersion = ide.version;
            }
            sendState();
        },

        // the Save button: a small wheel while the app saves, then a tick
        saving({state}) {
            const button = $('save');
            button.classList.toggle('busy', state === 'busy');
            button.classList.toggle('done', state === 'done');
            button.setAttribute('aria-busy', state === 'busy' ? 'true' : 'false');
            button.lastElementChild.textContent =
                {busy: 'Saving…', done: 'Saved'}[state] || 'Save';
        },

        forgetFile() {
            hasFile = false;
            ide.recordUnsavedChanges();
            sendState();
        },

        // global: for all sprites, else only for the current one
        addVariable({name, global}) {
            const sprite = ide.currentSprite;
            if (ide.globalVariables.names(true).includes(name) ||
                    sprite.variables.names(true).includes(name)) {
                throw new Error('There is already a variable called "' + name + '".');
            }
            sprite.addVariable(name, global);
            sprite.toggleVariableWatcher(name, global);
            ide.flushBlocksCache('variables');
            ide.refreshPalette();
            sprite.recordUserEdit(
                'palette', 'variable', global ? 'global' : 'local', 'new', name
            );
        },

        deleteVariable({name}) {
            ide.currentSprite.deleteVariable(name);
            ide.flushBlocksCache('variables');
            ide.refreshPalette();
            ide.recordUnsavedChanges();
        },

        toast({text}) {
            toast(text);
        },

        // what the user chose in a native menu or dialog, see native_ui.js
        answer({id, value}) {
            NativeUI.answer(id, value);
        },

        previewAnswer({id, value}) {
            return NativeUI.preview(id, value);
        },

        playNote({note, instrument}) {
            NativeUI.playNote(note, instrument);
        },

        // the right edge of the page can be under a camera cutout
        safeArea({right}) {
            document.documentElement.style.setProperty('--right', right + 'px');
            safeRight = right;
            ide.fixLayout();
        },

        // which library file has which blocks, from earlier
        knownLibraries({pairs}) {
            LibraryCache.setKnown(pairs);
        },

        // the layout for a computer's large window: the stage beside the scripts
        desk({on}) {
            if (on === deskOn) {return; }
            deskOn = on;
            lastDesk = '';
            document.body.classList.toggle('desk', on);
            if (on && !panelOpen && view === 'work') {setPanel(true); }
            layoutPanel();
            ide.fixLayout();
        },

        // the open project got a new name in My Projects
        renameProject({name}) {
            ide.setProjectName(name);
            sendState();
        },

        setPanelWidth({value}) {
            panelFull = value !== null && value >= 1;
            panelShare = panelFull ? null : value;
            ide.fixLayout();
        },

        keyboard({height}) {
            keyboardHeight = height;
            clearKeyboard();
        }
    };

    // Flutter calls this; the answer goes back with the same id
    async function call(id, method, args) {
        wake();
        try {
            const action = api[method] || Sprites.api[method];
            post({type: 'reply', id: id, value: (await action(args || {})) ?? null});
        } catch (err) {
            console.error(err);
            post({type: 'reply', id: id, error: String(err && err.message || err)});
        }
    }

    // Start --------------------------------------------------------------

    // Rest ---------------------------------------------------------------

    /*
        Snap! looks for changes 60 times a second, also when nothing happens.
        To save the battery it only does so 4 times a second while it rests, and
        wakes up at once for any touch, key or message from the app.
    */
    const STAY_AWAKE = 1500, REST = 250; // ms
    let awakeUntil = 0, resting = null;

    function wake() {
        awakeUntil = performance.now() + STAY_AWAKE;
        if (resting) {
            clearTimeout(resting.timer);
            requestAnimationFrame(resting.loop);
            resting = null;
        }
    }

    function next(loop) {
        if (isActive()) {awakeUntil = performance.now() + STAY_AWAKE; }
        if (performance.now() < awakeUntil) {
            requestAnimationFrame(loop);
            return;
        }
        resting = {loop: loop, timer: setTimeout(() => {
            resting = null;
            requestAnimationFrame(loop);
        }, REST)};
    }

    function isActive() {
        const stage = ide.stage;
        return stage.threads.processes.length > 0 || stage.threads.halos.length > 0 ||
            world.animations.length > 0 || world.broken.length > 0 ||
            world.hand.children.length > 0 || !!gesture || !!world.cursor ||
            // "when <condition>" scripts have to be checked all the time
            hasConditions(stage) ||
            // the camera, and displays of things that change by themselves
            !!(stage.continuousProjection && stage.projectionSource) ||
            (view === 'output' && stage.watchers().some(watcher =>
                watcher.isVisible && !(watcher.target instanceof VariableFrame)
            ));
    }

    function hasConditions(stage) {
        return stage.enableCustomHatBlocks && !stage.threads.pauseCustomHatBlocks &&
            stage.children.concat(stage).some(each =>
                isSnapObject(each) && each.allGenericHatBlocks().length > 0
            );
    }

    // the page can be loaded before it is on the screen, and has no size then
    function whenVisible(action) {
        if (window.innerWidth > 0 && window.innerHeight > 0) {
            action();
            return;
        }
        window.addEventListener('resize', function check() { // after Morphic's own
            if (window.innerWidth > 0 && window.innerHeight > 0) {
                window.removeEventListener('resize', check);
                action();
            }
        });
    }

    function start() {
        window.noExitWarning = true;
        SyntaxElementMorph.prototype.setScale(SCALE);
        CommentMorph.prototype.refreshScale();
        world = new WorldMorph($('world'));
        world.worldCanvas.addEventListener('touchcancel', touchCancelled);
        const keyboard = $('morphic_keyboard');
        ['autocapitalize', 'autocorrect', 'autocomplete'].forEach(each =>
            keyboard.setAttribute(each, 'off')
        );
        keyboard.spellcheck = false;
        keyboard.inputMode = 'none';
        keyboard.addEventListener('blur', () => setTimeout(() => { // "Done" was tapped
            if (world.cursor && document.activeElement !== keyboard) {world.stopEditing(); }
        }, 50));

        ide = new IDE_Morph({
            design: 'classic', theme: 'dark', blocksZoom: SCALE,
            noCloud: true, noUserSettings: true, noExitWarning: true, preserveTitle: true
        });
        ide.openIn(world);

        Object.assign(NativeUI.host, {
            post: post,
            toast: toast,
            changed: () => ide.recordUnsavedChanges(),
            deleted(area, isBlock) {
                undoTarget = isBlock ? area : null;
                toast(isBlock ? 'Block deleted' : 'Comment deleted', isBlock);
            },
            // Snap! hangs a copy on the mouse pointer: put it near the original
            placed(anchor, area) {
                const hand = world.hand, origin = hand.grabOrigin, held = emptyHand(hand),
                    top = anchor instanceof BlockMorph ? anchor.topBlock() : anchor,
                    isScripts = anchor instanceof ScriptsMorph;
                placeBlock(
                    held, area || scripts(),
                    isScripts ? hand.position()
                        : new Point(top.left() + 16, top.fullBounds().bottom() + 16),
                    origin
                );
                if (isScripts && held instanceof CommentMorph) {
                    held.contents.edit();
                    held.contents.selectAll();
                }
            }
        });

        LibraryLoader.onDone = () => LibraryCache.capture(ide);
        LibraryCache.onKnown = pairs => post({type: 'libraryKnown', pairs: pairs});
        LibraryLoader.isBusy = () => !!gesture || world.hand.children.length > 0;
        LibraryLoader.isRunning = () => ide.stage.threads.processes.length > 0;

        $('sprite').onclick = () => post({type: 'sprites'});
        $('save').onclick = () => post({type: 'save'});
        $('export').onclick = () => post({type: 'export'});
        $('zoomIn').onclick = () => setZoom((Math.floor(zoom * 4 + 0.01) + 1) / 4);
        $('zoomOut').onclick = () => setZoom(Math.max(0.5, (Math.ceil(zoom * 4 - 0.01) - 1) / 4));
        $('zoomFit').onclick = () => zoomToFit();
        $('deskRun').onclick = () => {
            track('program_run', {from: 'stage_button'});
            runProject();
        };
        $('deskStop').onclick = () => {
            track('program_stop', {from: 'stage_button'});
            ide.stopAllScripts();
        };
        $('deskFull').onclick = () => show('output');
        $('outputStop').onclick = () => {
            track('program_stop', {from: 'output_screen'});
            ide.stopAllScripts();
        };
        $('workStop').onclick = () => {
            track('program_stop', {from: 'blocks_screen'});
            ide.stopAllScripts();
        };
        // a computer's keyboard: save to My Projects, not Snap's own way
        window.addEventListener('keydown', event => {
            if ((event.ctrlKey || event.metaKey) && event.key.toLowerCase() === 's') {
                event.preventDefault();
                event.stopPropagation();
                post({type: 'save'});
            }
        }, true);
        ['pointerdown', 'pointermove', 'pointerup', 'touchstart', 'touchmove', 'touchend',
            'keydown', 'input',
            'wheel', 'resize', 'focus'].forEach(type =>
            window.addEventListener(type, wake, {capture: true, passive: true})
        );

        // any new touch first stops a glide, so it hits what it seems to hit
        window.addEventListener('pointerdown', endGesture, true);
        window.addEventListener('touchstart', event => {
            if (event.touches.length === 1) {endGesture(); }
        }, {capture: true, passive: true});

        enablePanelGrip();
        $('closeOutput').onclick = () => show('work');
        $('windowUndo').onclick = () => {
            const top = topWindow();
            if (top && top.body.contents.undrop) {top.body.contents.undrop(); }
        };
        $('undo').onclick = () => {
            $('toast').classList.remove('on');
            if (undoTarget) {
                undoTarget.undrop();
                ide.recordUnsavedChanges();
            }
            undoTarget = null;
        };

        // at most 60 fps, as in Snap!, or programs run too fast on 120 Hz screens
        let last = 0;
        requestAnimationFrame(function loop(now) {
            if (now - last < 1000 / 60 - 1) {
                requestAnimationFrame(loop);
                return;
            }
            last = Math.max(last + 1000 / 60, now - 1000 / 60);
            world.doOneCycle();
            poll(now);
            next(loop);
        });
        world.doOneCycle(); // openIn() opens its empty project on the next step
        whenVisible(() => post({type: 'ready'}));
    }

    return {start: start, call: call, api: api, get ide() {return ide; }};
}());
