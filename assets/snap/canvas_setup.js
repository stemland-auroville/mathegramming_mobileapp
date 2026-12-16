/*
    Must load before Snap!.

    Keep every 2D canvas in main memory instead of on the GPU. Snap! uses
    hundreds of small canvases, and an Android web view that runs short of
    graphics memory can silently empty one of them. When that was the canvas
    with the whole app on it, the working area turned blank. It also makes
    Snap!'s frequent pixel reads, and loading a library, faster.
*/
'use strict';

(function () {
    const getContext = HTMLCanvasElement.prototype.getContext;
    HTMLCanvasElement.prototype.getContext = function (type, options) {
        return getContext.call(
            this,
            type,
            type === '2d' ? {...options, willReadFrequently: true} : options
        );
    };
}());
