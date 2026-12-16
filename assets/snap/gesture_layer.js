/*
    Makes panning and zooming smooth.

    Snap! redraws the whole scripting area for every small movement. While a
    finger is down, this shows a picture of the blocks instead and lets the
    graphics chip move it, at the full speed of the screen. Snap! itself
    scrolls or zooms once, at the end.
*/
'use strict';

var GestureLayer = (function () {
    let now = null; // the layer on screen, if any

    const clip = document.createElement('div');
    clip.id = 'gestureLayer';

    function clamp(value, min, max) {
        return Math.max(min, Math.min(max, value));
    }

    // margin: how much to draw beyond each edge, as a part of the visible size
    function begin(frame, margin) {
        const view = frame.bounds, contents = frame.contents,
            mx = view.width() * margin, my = view.height() * margin,
            area = new Rectangle(
                view.left() - mx, view.top() - my, view.right() + mx, view.bottom() + my
            ).intersect(contents.bounds),
            picture = newCanvas(area.extent().multiplyBy(ZOOM)),
            ctx = picture.getContext('2d');
        ctx.scale(ZOOM, ZOOM);
        ctx.translate(-area.left(), -area.top());
        contents.fullDrawOn(ctx, area);

        now = {
            frame: frame, margin: margin, picture: picture, x: 0, y: 0,
            // the picture's place in the view, in screen pixels
            left: (area.left() - view.left()) * ZOOM,
            top: (area.top() - view.top()) * ZOOM,
            right: (area.right() - view.right()) * ZOOM,
            bottom: (area.bottom() - view.bottom()) * ZOOM,
            // how far the contents can move
            minX: Math.min(0, (view.right() - contents.right()) * ZOOM),
            maxX: Math.max(0, (view.left() - contents.left()) * ZOOM),
            minY: Math.min(0, (view.bottom() - contents.bottom()) * ZOOM),
            maxY: Math.max(0, (view.top() - contents.top()) * ZOOM)
        };
        picture.style.width = area.width() * ZOOM + 'px';
        picture.style.height = area.height() * ZOOM + 'px';
        Object.assign(clip.style, {
            left: view.left() * ZOOM + 'px',
            top: view.top() * ZOOM + 'px',
            width: view.width() * ZOOM + 'px',
            height: view.height() * ZOOM + 'px',
            display: 'block'
        });
        place(now.left, now.top, 1);
        clip.replaceChildren(picture);
        if (!clip.isConnected) {
            document.getElementById('world').after(clip);
        }
    }

    function place(x, y, scale) {
        now.picture.style.transform =
            'translate3d(' + x + 'px,' + y + 'px,0) scale(' + scale + ')';
    }

    return {
        get active() {return !!now; },

        begin: begin,

        // answers whether it moved, so a glide can stop at the edge
        moveBy(dx, dy) {
            const x = clamp(now.x + dx, now.minX, now.maxX),
                y = clamp(now.y + dy, now.minY, now.maxY),
                moved = x !== now.x || y !== now.y;
            now.x = x;
            now.y = y;
            if (now.left + x > 0.5 || now.right + x < -0.5 ||
                    now.top + y > 0.5 || now.bottom + y < -0.5) {
                const frame = now.frame, margin = now.margin; // ran out of picture
                this.end();
                begin(frame, margin);
            } else {
                place(now.left + x, now.top + y, 1);
            }
            return moved;
        },

        // from, to: where the fingers' middle was and is, in screen pixels
        zoomTo(scale, from, to) {
            const left = now.frame.left() * ZOOM, top = now.frame.top() * ZOOM;
            place(
                scale * (now.left - from.x + left) + to.x - left,
                scale * (now.top - from.y + top) + to.y - top,
                scale
            );
        },

        // let Snap! take over where the picture is; apply can do more, such as zoom
        end(apply) {
            const done = now;
            if (!done) {return; }
            now = null;
            if (done.x || done.y) {
                done.frame.scrollX(done.x / ZOOM);
                done.frame.scrollY(done.y / ZOOM);
                done.frame.adjustScrollBars();
            }
            if (apply) {apply(); }
            done.frame.world().updateBroken(); // draw first, so nothing flashes
            clip.style.display = 'none';
            clip.replaceChildren();
        }
    };
}());
