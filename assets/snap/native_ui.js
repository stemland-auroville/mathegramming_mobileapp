/*
    Shows Snap!'s menus and dialogs as native ones.

    Snap! opens every menu with MenuMorph.popup() and every dialog with
    DialogBoxMorph.popUp(). Both are replaced here: a description of the menu or
    dialog goes to the app, and the answer triggers the same action that a tap
    in Snap!'s own menu or dialog would.

    Windows that hold live Snap! content, like the block editor, keep being drawn
    by Snap!. See editor.js for their frame.
*/
'use strict';

var NativeUI = (function () {
    // filled in by editor.js
    const host = {
        post: () => {}, toast: () => {}, deleted: () => {}, placed: () => {}, changed: () => {}
    };
    const waiting = new Map(), previews = new Map();
    let nextId = 1;

    function available() {
        return !!window.Native;
    }

    // Answers a promise for what the user chose, or null
    // preview: draws what the window would change, see preview()
    function ask(spec, preview) {
        const id = nextId;
        nextId += 1;
        if (preview) {previews.set(id, preview); }
        world.stopEditing();
        return new Promise(resolve => {
            waiting.set(id, resolve);
            host.post(Object.assign({}, spec, {type: 'ask', id: id}));
        });
    }

    function answer(id, value) {
        const resolve = waiting.get(id);
        waiting.delete(id);
        previews.delete(id);
        if (resolve) {resolve(value); }
    }

    // Pictures -----------------------------------------------------------

    function pictureOf(thing) { // a Morph or a canvas
        const canvas = thing instanceof Morph ? thing.fullImage() : thing;
        if (!canvas.width || !canvas.height) {return null; }
        // Snap! gives its canvases a size in its own units, also on sharp screens
        return {data: canvas.toDataURL(), width: canvas.width, height: canvas.height};
    }

    function screenBox(morph) {
        const box = morph.bounds;
        return {
            x: box.left() * ZOOM, y: box.top() * ZOOM,
            width: box.width() * ZOOM, height: box.height() * ZOOM
        };
    }

    // a sharp picture of a block where it is on the screen, to keep it bright
    function screenPicture(morph) {
        const world = morph.world(),
            area = morph.fullBounds().intersect(
                (morph.parentThatIsA(ScrollFrameMorph) || world).bounds
            );
        if (area.width() < 1 || area.height() < 1) {return null; }
        const canvas = newCanvas(area.extent().multiplyBy(ZOOM)),
            ctx = canvas.getContext('2d');
        ctx.scale(ZOOM, ZOOM);
        ctx.translate(-area.left(), -area.top());
        morph.fullDrawOn(ctx, area);
        return {
            data: canvas.toDataURL(), x: area.left() * ZOOM, y: area.top() * ZOOM,
            width: area.width() * ZOOM, height: area.height() * ZOOM
        };
    }

    // Menus --------------------------------------------------------------

    // Snap!'s words: [ours, icon, where: quick is a large button, more is hidden]
    const COMMANDS = {
        'duplicate': ['Duplicate', 'copy', 'quick'],
        'add comment': ['Comment', 'comment', 'quick'],
        'relabel...': ['Change', 'change', 'quick'],
        'delete': ['Delete', 'delete', 'quick'],
        'edit...': ['Edit this block', 'edit'],
        'help...': ['Help', 'help'],
        'script pic...': ['Save as a picture', 'picture'],
        'result pic...': ['Save a picture with the result', 'picture'],
        'comment pic...': ['Save as a picture', 'picture'],
        'scripts pic...': ['Save all as a picture', 'picture'],
        'export script': ['Export this script', 'export'],
        'export...': ['Export', 'export'],
        'extract': ['Take out only this block', 'extract'],
        'rename...': ['Rename', 'edit'],
        'rename all...': ['Rename everywhere', 'edit'],
        'clean up': ['Tidy up the blocks', 'tidy'],
        'make a block...': ['Make a block', 'block'],
        'undrop': ['Undo', 'undo'],
        'redrop': ['Redo', 'redo'],
        'lock': ['Lock', 'lock'],
        'unlock': ['Unlock', 'unlock'],
        'senders...': ['Who sends this', 'users', 'more'],
        'receivers...': ['Who receives this', 'users', 'more'],
        'Lisp code...': ['Show as Lisp code', 'code', 'more'],
        'ringify': ['Wrap in a ring', 'ring', 'more'],
        'unringify': ['Take out of the ring', 'ring', 'more'],
        'compile': ['Make it faster (experimental)', 'code', 'more'],
        'uncompile': ['Back to the normal version', 'code', 'more'],
        'normal': ['Normal size'], 'large': ['Large'], 'slider': ['Slider'],
        'slider min...': ['Lowest slider value', 'edit'],
        'slider max...': ['Highest slider value', 'edit'],
        'import...': ['Import from a file', 'import'],
        'raw data...': ['Import as plain text', 'import'],
        'copy': ['Copy the value', 'copy']
    };

    // items that only show a picture of the block explain themselves in the hint
    const BY_HINT = {
        'only duplicate this block': ['Duplicate only this block', 'copy']
    };

    function menuItem(item, isChoice) {
        if (item instanceof DialMorph) {
            return {dial: item.value, bearings: item.bearings};
        }
        if (item instanceof StringMorph) {return {heading: item.text}; }
        if (item instanceof Morph) {return null; } // only in developer menus
        if (item[0] === 0) {return {line: true}; }
        const spec = {},
            parts = item[0] instanceof Array ? item[0] : [item[0]],
            hint = String(item[2] || '').replace(/\s+/g, ' ');
        parts.forEach(part => {
            if (part instanceof SymbolMorph && ['checkedBox', 'rectangle'].includes(part.name)) {
                spec.checked = part.name === 'checkedBox';
            } else if (part instanceof SymbolMorph && parts.length > 1) {
                return; // an icon beside a text: the app has its own
            } else if (part instanceof Morph || part instanceof HTMLCanvasElement) {
                spec.picture = pictureOf(part);
            } else {
                spec.text = String(part);
            }
        });
        if (item[1] instanceof MenuMorph) {
            spec.items = menuItems(item[1], isChoice);
        }
        if (isChoice) {
            if (spec.text !== undefined && !spec.text.trim()) {spec.empty = true; }
            return spec;
        }
        if (spec.text && /^[\u25CF\u25CB] /.test(spec.text)) {
            spec.checked = spec.text[0] === '\u25CF';
            spec.text = spec.text.slice(2);
        }
        const known = spec.text === undefined ? BY_HINT[hint] : COMMANDS[spec.text];
        if (known) {
            spec.text = known[0];
            spec.icon = known[1];
            spec.place = known[2];
            delete spec.picture;
        } else if (spec.text) {
            spec.text = spec.text.replace(/\.\.\.$/, '').replace(/\s+/g, ' ');
            spec.text = spec.text[0].toUpperCase() + spec.text.slice(1);
        }
        return spec;
    }

    function menuItems(menu, isChoice) {
        return menu.items.map((item, index) => {
            const spec = menuItem(item, isChoice);
            if (spec) {spec.index = index; }
            return spec;
        }).filter(spec => spec);
    }

    function currentChoice(slot) {
        if (!(slot instanceof InputSlotMorph)) {return null; }
        return JSON.stringify(slot.constant || slot.contents().text);
    }

    // which item is set now, so it can get a tick
    function markCurrent(specs, menu, current) {
        specs.forEach(spec => {
            const item = menu.items[spec.index];
            if (spec.items) {
                markCurrent(spec.items, item[1], current);
            } else if (item instanceof Array && item[0] !== 0 &&
                    spec.text !== undefined && !spec.empty) {
                spec.current = JSON.stringify(
                    item[1] instanceof Array ? item[1] : String(item[1])
                ) === current;
            }
        });
    }

    // "point towards _" becomes "Point towards"
    function heading(block) {
        const text = block.abstractBlockSpec().replace(/[\s_]+$/, '')
            .replace(/_/g, '\u2026').replace(/\s+/g, ' ').trim();
        return text ? text[0].toUpperCase() + text.slice(1) : null;
    }

    async function showMenu(menu, pos) {
        const isChoice = typeof menu.target === 'function',
            owner = isChoice ? menu.environment : menu.target,
            anchor = owner instanceof Morph && owner.world() ? owner : null,
            block = anchor && anchor.parentThatIsA(BlockMorph, CommentMorph),
            onStage = anchor && anchor.parentThatIsA(StageMorph),
            items = menuItems(menu, isChoice),
            spec = {
                kind: 'menu', title: menu.title ? localize(menu.title) : null, items: items,
                at: {x: pos.x * ZOOM, y: pos.y * ZOOM}
            };
        if (isChoice) {markCurrent(items, menu, currentChoice(owner)); }
        if (isChoice && !spec.title && block instanceof BlockMorph) {
            spec.title = heading(block);
        }
        if (block) {
            spec.box = screenBox(anchor);
            spec.lit = screenPicture(block.isPrototype ? block.parent : block);
        } else if (onStage) {
            spec.box = screenBox(anchor);
        }
        if (owner instanceof ScriptsMorph) { // here it is one command among others
            items.forEach(item => {if (item.icon === 'comment') {
                item.text = 'Add a comment';
                delete item.place;
            } });
        }
        const answer = await ask(spec);
        if (!answer) {return; }
        let item = menu, path = answer.path;
        path.forEach((index, depth) => {
            item = item.items[index];
            if (depth < path.length - 1) {item = item[1]; }
        });
        if (item instanceof DialMorph) {
            item.setValue(answer.value, false, true);
            item.action.call(item.target, answer.value);
            return;
        }
        choose(menu, path.length > 1 ? parentOf(menu, path) : menu, item, anchor);
    }

    function parentOf(menu, path) {
        return path.slice(0, -1).reduce((from, index) => from.items[index][1], menu);
    }

    function choose(root, menu, item, anchor) {
        const scripts = anchor && (anchor instanceof ScriptsMorph ?
                anchor : anchor.parentThatIsA(ScriptsMorph)),
            wasBlock = anchor instanceof BlockMorph,
            isDelete = /^delete/.test(item[0]) || item[1] === 'userDestroy';
        TriggerMorph.prototype.trigger.call({
            target: menu.target, action: item[1], environment: menu.environment,
            schedule: null, labelString: item[0]
        });
        if (world.hand.children.length) { // a copy or a comment, "held" without a finger
            host.placed(anchor, scripts);
        } else if (isDelete && scripts && !anchor.parent.children.includes(anchor)) {
            host.deleted(scripts, wasBlock);
        }
        host.changed();
    }

    const popup = MenuMorph.prototype.popup;
    MenuMorph.prototype.popup = function (world, pos) {
        if (!available() || this instanceof StagePickerMorph) { // part of a program
            return popup.call(this, world, pos);
        }
        this.world = world;
        if (world.activeMenu) {
            world.activeMenu.destroy();
            world.activeMenu = null;
        }
        if (this instanceof PianoMenuMorph) {
            showPiano(this);
        } else if (this.items.length) {
            showMenu(this, pos);
        } else if (this.title) { // Snap!'s short messages are menus without items
            host.toast(localize(this.title).replace(/\s+/g, ' '));
        }
    };

    // Snap! builds a menu to find out how large it is, and selects items by key
    ['popUpCenteredAtHand', 'popUpCenteredInWorld'].forEach(name => {
        const stock = MenuMorph.prototype[name];
        MenuMorph.prototype[name] = function (aWorld) {
            if (!available()) {return stock.call(this, aWorld); }
            const where = aWorld || this.world || world;
            this.popup(where, name === 'popUpCenteredAtHand' ?
                where.hand.position() : where.center());
        };
    });
    const getFocus = MenuMorph.prototype.getFocus;
    MenuMorph.prototype.getFocus = function () {
        if (!available() || this.parent) {getFocus.call(this); }
    };

    // Piano --------------------------------------------------------------

    const selectKey = PianoMenuMorph.prototype.selectKey;
    PianoMenuMorph.prototype.selectKey = function () {
        if (!available()) {selectKey.apply(this, arguments); }
    };

    let playing = null;

    function playNote(pitch, instrument) {
        if (playing) {playing.stop(); }
        const note = new Note(pitch);
        playing = note;
        note.play(instrument);
        setTimeout(() => note.stop(true), 400);
    }

    async function showPiano(piano) {
        const slot = piano.environment,
            answer = await ask({
                kind: 'piano', note: Math.max(0, Math.min(143, +slot.evaluate() || 60)),
                instrument: piano.soundType || 1,
                box: screenBox(slot), lit: screenPicture(slot.parentThatIsA(BlockMorph))
            });
        if (!answer) {return; }
        piano.target.call(slot, answer.note);
        host.changed();
    }

    // Colours ------------------------------------------------------------

    const getUserColor = ColorSlotMorph.prototype.getUserColor;
    ColorSlotMorph.prototype.getUserColor = function () {
        if (!available()) {return getUserColor.call(this); }
        ask({
            kind: 'color', color: [this.color.r, this.color.g, this.color.b].map(Math.round)
        }).then(answer => {
            if (!answer) {return; }
            this.setColor(new Color(...answer.color));
            this.rerender();
            host.changed();
        });
    };

    // Dialogs ------------------------------------------------------------

    // what a dialog looks like, or null if only Snap! can show it
    function dialogSpec(dialog) {
        const body = dialog.body, head = dialog.head,
            spec = {
                title: dialog.labelString ? localize(dialog.labelString) : '',
                buttons: dialog.buttons.children.map(each => each.labelString.trim())
            };
        if (dialog instanceof BlockDialogMorph) {return blockSpec(dialog, spec); }
        if (dialog instanceof InputSlotDialogMorph) {return slotSpec(dialog, spec); }
        if (dialog.constructor !== DialogBoxMorph) {return null; }
        if (head instanceof CostumeEditorMorph) {return null; }
        if (head) {
            const slider = head.children.find(each => each instanceof SliderMorph);
            if (slider) {
                return null;
            }
            spec.picture = pictureOf(head);
        }
        if (!body) {
            spec.kind = 'message';
            spec.text = '';
        } else if (body instanceof TextMorph) {
            spec.kind = 'message';
            spec.text = body.text;
        } else if (body instanceof InputFieldMorph) {
            const choices = body.choices instanceof Function ? null : body.choices;
            if (body.choices && !choices) {return null; }
            spec.kind = 'text';
            spec.text = body.contents().text.text;
            spec.numeric = !!body.isNumeric;
            spec.readOnly = !!body.isReadOnly;
            spec.choices = choices ? Object.keys(choices).filter(key => !/^~+$/.test(key)) : null;
        } else if (codeText(dialog)) {
            spec.kind = 'text';
            spec.lines = true;
            spec.text = codeText(dialog).text;
            const note = body.children.find(each => each instanceof TextMorph);
            spec.note = note ? note.text : null;
        } else {
            return null;
        }
        return spec;
    }

    // the text of DialogBoxMorph.promptCode(), several lines in a scroll frame
    function codeText(dialog) {
        const frame = dialog.body instanceof AlignmentMorph &&
                dialog.body.children.length <= 2 && dialog.body.children[0];
        return frame instanceof ScrollFrameMorph ?
            frame.contents.children.find(each => each instanceof TextMorph) : null;
    }

    function blockSpec(dialog, spec) {
        const isNew = dialog.body instanceof InputFieldMorph,
            custom = SpriteMorph.prototype.customCategories;
        spec.kind = 'block';
        spec.text = isNew ? dialog.body.contents().text.text : null;
        spec.category = dialog.category;
        spec.categories = SpriteMorph.prototype.categories.concat(
            Array.from(custom.keys()).sort()
        ).map(name => {
            const color = SpriteMorph.prototype.blockColorFor(name);
            return {
                name: name, color: [color.r, color.g, color.b].map(Math.round),
                label: custom.has(name) ? name : name[0].toUpperCase() + name.slice(1)
            };
        });
        spec.blockType = dialog.types ? dialog.blockType : null;
        spec.global = dialog.scopes ? dialog.isGlobal : null;
        return spec;
    }

    // Input settings -----------------------------------------------------

    /*
        A word or an input in the block editor. The window offers the common
        types and settings. Anything else that Snap! can set, such as separators
        between several inputs, stays as it is: only what the user changed is
        written back.
    */
    const SLOT_TYPES = [
            '%s', '%n', '%txt', '%b', '%l', '%clr', '%cs', '%cmdRing', '%repRing',
            '%predRing', '%anyUE', '%boolUE'
        ],
        TYPED = ['%s', '%n', '%txt', '%anyUE'], // can have choices and a default
        LOOPS = ['%ca', '%loop'],
        SYMBOLS = [
            'flag', 'turnRight', 'turnLeft', 'arrowRight', 'arrowLeft', 'arrowUp', 'arrowDown',
            'loop', 'brush', 'paintbucket', 'eraser', 'camera', 'picture', 'shirt', 'speaker',
            'notes', 'microphone', 'speechBubble', 'turtle', 'footprints', 'location', 'globe',
            'cloud', 'flash', 'gear', 'robot', 'cube', 'keyboard', 'magnifierOutline', 'tick',
            'cross', 'trash', 'infinity'
        ];
    let clicked = null, symbols = null;

    // remember which part of the block was tapped, to show the whole block
    [BlockLabelFragmentMorph, BlockLabelPlaceHolderMorph, BlockInputFragmentMorph].forEach(kind => {
        const click = kind.prototype.mouseClickLeft;
        kind.prototype.mouseClickLeft = function () {
            clicked = this;
            return click.apply(this, arguments);
        };
    });

    function symbolPictures() {
        symbols = symbols || SYMBOLS.map(name => ({
            text: '$' + name, picture: pictureOf(new SymbolMorph(name, 22, new Color(230, 224, 233)))
        }));
        return symbols;
    }

    // the type without "several", or null if this window does not know it
    function plainType(fragment) {
        const type = fragment.type && fragment.type.startsWith('%group') ? null
            : fragment.singleInputType();
        return LOOPS.includes(type) ? '%cs' : SLOT_TYPES.includes(type) ? type : null;
    }

    function arity(fragment) {
        return fragment.isUpvar() ? 'variable' : fragment.isMultipleInput() ? 'several' : 'one';
    }

    function slotSpec(dialog, spec) {
        const fragment = dialog.fragment, part = clicked,
            type = plainType(fragment), value = fragment.defaultValue,
            color = type === '%clr' && value ? Color.fromString(String(value)) : null,
            block = part.parent;
        dialog.part = part;
        return Object.assign(spec, {
            kind: 'slot', isNew: part instanceof BlockLabelPlaceHolderMorph,
            canDelete: !dialog.noDelete, isInput: !!fragment.type, text: fragment.labelString,
            slotType: fragment.isUpvar() ? '%s' : type, arity: arity(fragment),
            value: typeof value === 'boolean' || isNil(value) ? '' : String(value),
            yes: typeof value === 'boolean' ? value : null,
            color: color ? [color.r, color.g, color.b].map(Math.round) : null,
            options: fragment.hasSpecialMenu() || fragment.hasExtensionMenu() ?
                null : fragment.options || '',
            readOnly: !!fragment.isReadOnly, loop: LOOPS.includes(fragment.singleInputType()),
            taken: block.parts().filter(each => each !== part && each.fragment.type)
                .map(each => each.fragment.labelString).filter(name => name),
            symbols: symbolPictures(), picture: pictureWith(part, fragment)
        });
    }

    // writes the answer of the window into a fragment
    function applySlot(fragment, answer) {
        const wasType = fragment.type, wasArity = wasType ? arity(fragment) : null,
            wasPlain = wasType ? plainType(fragment) : null,
            wasLoop = LOOPS.includes(fragment.singleInputType()),
            text = DialogBoxMorph.prototype.normalizeSpaces(answer.text);
        fragment.labelString = text;
        if (!answer.isInput) {
            fragment.type = null;
            return;
        }
        const type = answer.slotType,
            isSame = wasType && answer.arity === wasArity && (
                wasArity === 'variable' || (type === wasPlain && answer.loop === wasLoop)
            );
        if (!isSame) {
            if (answer.arity === 'variable') {
                fragment.type = '%upvar';
            } else {
                const base = type === null ? fragment.singleInputType()
                    : type === '%cs' && answer.loop && answer.arity === 'one' ? '%ca' : type;
                fragment.type = (answer.arity === 'several' ? '%mult' : '') + base;
            }
            if (answer.arity === 'several' && wasArity !== 'several') {
                fragment.defaultValue = ''; // there it would mean a list of them
            }
        }
        // Snap! can write the same value in several ways: keep the one that is there
        const asText = value => isNil(value) ? '' : String(value),
            setDefault = value => {
                const old = fragment.defaultValue;
                if (typeof value === 'boolean' || typeof old === 'boolean' ||
                        asText(value) !== asText(old)) {
                    fragment.defaultValue = value;
                }
            };
        if (answer.arity === 'variable') {
            setDefault(answer.value);
        } else if (answer.arity === 'one' && type !== null) {
            if (type === '%b' || type === '%boolUE') {
                setDefault(answer.yes === null ? '' : answer.yes);
            } else if (type === '%clr') {
                const old = asText(fragment.defaultValue),
                    color = answer.color && new Color(...answer.color);
                if (color && !(old && Color.fromString(old).eq(color))) {
                    setDefault(color.toString());
                }
            } else if (TYPED.includes(type)) {
                setDefault(type === '%n' && answer.value !== '' &&
                    !isNaN(+answer.value) ? +answer.value : answer.value);
            } else {
                setDefault('');
            }
        }
        if (TYPED.includes(type) && answer.options !== null && answer.arity !== 'variable') {
            const options = answer.options.trim();
            if (options || fragment.options) {fragment.options = options; }
            if (!!fragment.isReadOnly !== answer.readOnly) {fragment.isReadOnly = answer.readOnly; }
        }
    }

    // the block as it would look with this fragment in place of the tapped part
    function pictureWith(part, fragment) {
        const prototype = part.parent, hat = prototype.parentThatIsA(PrototypeHatBlockMorph),
            fragments = prototype.parts().map(each => each === part ? fragment : each.fragment)
                .filter(each => !each.isDeleted && each.labelString),
            definition = new CustomBlockDefinition(
                fragments.map(each => each.defSpecFragment()).join(' ') || ' '
            );
        definition.type = hat.type;
        definition.category = hat.blockCategory || 'other';
        definition.isGlobal = true;
        fragments.filter(each => each.type).forEach(each => definition.declarations.set(
            each.labelString,
            [
                each.type, each.defaultValue, each.options, each.isReadOnly, each.isIrreplaceable,
                each.separator, each.collapse, each.expand, each.initialSlots, each.minSlots,
                each.maxSlots
            ]
        ));
        const block = definition.blockInstance();
        block.refreshDefaults(definition);
        return pictureOf(block);
    }

    // what the window shows while the user tries things
    function preview(id, answer) {
        const draw = previews.get(id);
        return draw ? {picture: draw(answer)} : null;
    }

    async function showDialog(dialog, spec) {
        const draw = spec.kind === 'slot' ? answer => {
                const fragment = dialog.fragment.copy();
                applySlot(fragment, answer);
                return pictureWith(dialog.part, fragment);
            } : null,
            answer = await ask(spec, draw), body = dialog.body;
        if (!dialog.parent) {return; } // closed meanwhile
        if (!answer) {
            dialog.cancel();
            return;
        }
        if (spec.kind === 'slot') {
            if (answer.isDeleted) {
                dialog.fragment.isDeleted = true;
            } else {
                applySlot(dialog.fragment, answer);
            }
            dialog.getInput = () => dialog.fragment.labelString; // it is all done already
            dialog.accept();
            host.changed();
            return;
        }
        if (spec.kind === 'block') {
            dialog.category = answer.category;
            if (spec.blockType) {dialog.blockType = answer.blockType; }
            if (spec.global !== null) {dialog.isGlobal = answer.global; }
        }
        if (answer.choice !== undefined && answer.choice !== null) {
            body.setContents(body.choices[answer.choice]);
        } else if (typeof answer.text === 'string') {
            if (spec.lines) {
                codeText(dialog).text = answer.text;
            } else {
                body.setContents(answer.text);
            }
        }
        TriggerMorph.prototype.trigger.call(dialog.buttons.children[answer.button]);
        host.changed();
    }

    const popUp = DialogBoxMorph.prototype.popUp;
    DialogBoxMorph.prototype.popUp = function (aWorld, noFocus) {
        const spec = available() && aWorld ? dialogSpec(this) : null;
        if (!spec) {return popUp.call(this, aWorld, noFocus); }
        // Snap!'s dialog stays in the world, out of sight, to do its work later
        const code = codeText(this);
        if (code) {code.edit = nop; }
        this.edit = nop;
        popUp.call(this, aWorld, true);
        this.hide();
        this.isNative = true;
        showDialog(this, spec);
    };

    // Files: a web view cannot download -----------------------------------

    function toBase64(contents) {
        if (contents instanceof Blob) {
            return new Promise((resolve, reject) => {
                const reader = new FileReader();
                reader.onload = () => resolve(reader.result.split(',')[1]);
                reader.onerror = () => reject(reader.error);
                reader.readAsDataURL(contents);
            });
        }
        const data = /^data:[^,]*?(;base64)?,/.exec(contents);
        if (data && data[1]) {return contents.slice(data[0].length); }
        return toBase64(new Blob([
            data ? decodeURIComponent(contents.slice(data[0].length)) : contents
        ]));
    }

    const saveFileAs = IDE_Morph.prototype.saveFileAs;
    IDE_Morph.prototype.saveFileAs = async function (contents, fileType, fileName) {
        if (!available()) {return saveFileAs.apply(this, arguments); }
        const mime = fileType.split(';')[0],
            extension = {plain: 'txt', 'svg+xml': 'svg'}[mime.split('/')[1]] || mime.split('/')[1];
        host.post({
            type: 'saveFile', name: fileName + '.' + extension, mime: mime,
            data: await toBase64(contents)
        });
    };

    return {host: host, ask: ask, answer: answer, preview: preview, playNote: playNote, pictureOf: pictureOf};
}());
