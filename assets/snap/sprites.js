/*
    What the Sprites screen can do: list, open, add, change and delete sprites
    and their costumes. The screen itself is lib/sprites_view.dart.
*/
'use strict';

var Sprites = (function () {
    const ids = new WeakMap(), WIDTH = 480, HEIGHT = 360;
    let nextId = 1, deleted = null;

    function ide() {
        return SnapApp.ide;
    }

    function all() {
        return ide().sprites.asArray().filter(each => !each.isHiddenInCorral)
            .concat(ide().stage);
    }

    function idOf(sprite) {
        if (!ids.has(sprite)) {
            ids.set(sprite, nextId);
            nextId += 1;
        }
        return ids.get(sprite);
    }

    function find(id) {
        const sprite = all().find(each => idOf(each) === id);
        if (!sprite) {throw new Error('This sprite is gone.'); }
        return sprite;
    }

    function thumbnail(thing, width, height) {
        return thing.thumbnail(new Point(width, height)).toDataURL();
    }

    // from the costume itself, as the sprite on the stage can be tiny
    function portrait(sprite, width, height) {
        return isStage(sprite) || !sprite.costume ? thumbnail(sprite, width, height)
            : thumbnail(sprite.costume, width * 2, height * 2);
    }

    function changed() {
        ide().hasChangedMedia = true;
        ide().recordUnsavedChanges();
    }

    function isStage(sprite) {
        return sprite instanceof StageMorph;
    }

    function select(sprite) {
        if (world.children.some(each => each instanceof BlockEditorMorph)) {
            throw new Error('First finish the block you are editing, with Done or Cancel.');
        }
        if (ide().currentSprite !== sprite) {ide().selectSprite(sprite); }
    }

    function describe(sprite) {
        return {
            id: idOf(sprite), name: sprite.name, stage: isStage(sprite),
            current: sprite === ide().currentSprite,
            hidden: !isStage(sprite) && !sprite.isVisible,
            scripts: sprite.scripts.children.filter(each => each instanceof BlockMorph).length,
            picture: portrait(sprite, 120, 90)
        };
    }

    function loadImage(data) {
        return new Promise((resolve, reject) => {
            const image = new Image();
            image.onload = () => resolve(image);
            image.onerror = () => reject(new Error('This picture cannot be opened.'));
            image.src = data;
        });
    }

    // a picture that is as large as fits on the stage, but never enlarged
    async function costumeFrom(data, name) {
        const image = await loadImage(data),
            scale = Math.min(1, WIDTH / image.width, HEIGHT / image.height),
            canvas = newCanvas(new Point(
                Math.max(1, Math.round(image.width * scale)),
                Math.max(1, Math.round(image.height * scale))
            ), true);
        canvas.getContext('2d').drawImage(image, 0, 0, canvas.width, canvas.height);
        return new Costume(canvas, name);
    }

    // a drawing covers the whole stage, so its middle is the costume's middle
    async function costumeFromDrawing(data, name) {
        const costume = await costumeFrom(data, name);
        costume.rotationCenter = new Point(WIDTH / 2, HEIGHT / 2);
        const pixels = costume.contents.getContext('2d')
            .getImageData(0, 0, costume.width(), costume.height()).data;
        if (!pixels.some((value, i) => i % 4 === 3 && value > 0)) {return null; }
        costume.shrinkWrap();
        return costume;
    }

    function newSprite() {
        select(ide().currentSprite); // not while a block is being edited
        ide().addNewSprite();
        ide().currentSprite.gotoXY(0, 0);
        return ide().currentSprite;
    }

    function put(sprite, costume) {
        costume.name = sprite.newCostumeName(costume.name || 'costume');
        sprite.addCostume(costume);
        sprite.wearCostume(costume);
        changed();
    }

    return {
        current() {
            const sprite = ide().currentSprite;
            return {name: sprite.name, picture: portrait(sprite, 48, 36)};
        },

        // changes whenever current() would
        currentKey() {
            const sprite = ide().currentSprite, costume = sprite.costume;
            return [
                idOf(sprite), sprite.name, costume ? costume.version : 0,
                costume ? costume.name : '', String(sprite.color)
            ].join('|');
        },

        api: {
            sprites() {
                return {sprites: all().map(describe)};
            },

            openSprite({id}) {
                select(find(id));
            },

            addSprite() {
                newSprite();
                changed();
            },

            renameSprite({id, name}) {
                const sprite = find(id);
                sprite.setName(ide().newSpriteName(name, sprite));
                changed();
            },

            duplicateSprite({id}) {
                const was = ide().currentSprite, sprite = find(id);
                select(was);
                ide().duplicateSprite(sprite);
                ide().currentSprite.gotoXY(sprite.xPosition() + 30, sprite.yPosition() - 30);
                ide().selectSprite(was);
                changed();
            },

            hideSprite({id, hidden}) {
                find(id).setVisibility(!hidden);
                changed();
            },

            deleteSprite({id}) {
                const was = ide().currentSprite, sprite = find(id);
                select(was);
                deleted = {
                    sprite: sprite, scene: ide().scene, wasCurrent: sprite === was,
                    index: ide().sprites.asArray().indexOf(sprite) + 1,
                    x: sprite.xPosition(), y: sprite.yPosition()
                };
                ide().removeSprite(sprite);
                if (sprite !== was) {ide().selectSprite(was); }
                changed();
            },

            undoDeleteSprite() {
                const {sprite, scene, index, x, y, wasCurrent} = deleted || {};
                if (!sprite || scene !== ide().scene || !sprite.isCorpse) {return; }
                const was = ide().currentSprite;
                sprite.isCorpse = false;
                sprite.version = Date.now();
                sprite.name = ide().newSpriteName(sprite.name);
                ide().stage.add(sprite);
                sprite.fixLayout();
                sprite.rerender();
                sprite.gotoXY(x, y);
                ide().sprites.add(sprite, index);
                ide().createCorral(true);
                scene.updateTrash();
                ide().selectSprite(wasCurrent ? sprite : was);
                deleted = null;
                changed();
            },

            costumes({id}) {
                const sprite = find(id), list = sprite.costumes.asArray();
                return {
                    name: sprite.name, stage: isStage(sprite),
                    worn: list.indexOf(sprite.costume),
                    costumes: list.map(each => ({
                        name: each.name, picture: thumbnail(each, 240, 180)
                    }))
                };
            },

            // index -1 is Snap!'s arrow, or the empty stage
            wearCostume({id, index}) {
                const sprite = find(id);
                sprite.wearCostume(index < 0 ? null : sprite.costumes.at(index + 1));
                changed();
            },

            renameCostume({id, index, name}) {
                const sprite = find(id), costume = sprite.costumes.at(index + 1);
                sprite.shadowAttribute('costumes');
                costume.name = sprite.newCostumeName(name, costume);
                costume.version = Date.now();
                changed();
            },

            duplicateCostume({id, index}) {
                const sprite = find(id), copy = sprite.costumes.at(index + 1).copy();
                copy.name = sprite.newCostumeName(copy.name);
                sprite.addCostume(copy);
                changed();
            },

            deleteCostume({id, index}) {
                const sprite = find(id), costume = sprite.costumes.at(index + 1);
                sprite.shadowAttribute('costumes');
                sprite.costumes.remove(index + 1);
                if (sprite.costume === costume) {
                    sprite.wearCostume(sprite.costumes.at(Math.max(1, index)) || null);
                }
                changed();
            },

            // id null makes a new sprite with this picture
            async addPicture({id, data, name}) {
                const costume = await costumeFrom(data, name),
                    sprite = id === null ? newSprite() : find(id);
                if (id === null) {
                    sprite.setName(ide().newSpriteName('Photo', sprite));
                    sprite.setScale(50); // a whole photo would cover the stage
                }
                put(sprite, costume);
            },

            // what to start drawing on: the costume, in the middle of the stage
            costumeToDraw({id, index}) {
                const costume = find(id).costumes.at(index + 1),
                    canvas = newCanvas(new Point(WIDTH, HEIGHT), true);
                canvas.getContext('2d').drawImage(
                    costume.contents,
                    WIDTH / 2 - costume.rotationCenter.x, HEIGHT / 2 - costume.rotationCenter.y
                );
                return {data: canvas.toDataURL()};
            },

            // id null makes a new sprite, index null a new costume
            async saveDrawing({id, index, data}) {
                const drawing = await costumeFromDrawing(data, 'drawing');
                if (!drawing) {throw new Error('The drawing is empty.'); }
                const sprite = id === null ? newSprite() : find(id);
                if (index === null) {
                    put(sprite, drawing);
                    return;
                }
                const old = sprite.costumes.at(index + 1);
                drawing.name = old.name;
                sprite.shadowAttribute('costumes');
                sprite.costumes.put(drawing, index + 1);
                if (sprite.costume === old) {sprite.wearCostume(drawing); }
                changed();
            }
        }
    };
}());
