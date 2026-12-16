// Page arithmetic for the paged reader. No DOM here: the numbers come in, the numbers go out, so it can be tested
// without a browser. The chapter is laid out as a strip of screens:
//   [sentinel][page 0][page 1] ... [page n-1][sentinel]
// Swiping onto a sentinel screen means "go to the previous/next chapter".
(function (global) {
  'use strict';

  var Layout = {};

  // Column geometry for one page per screen: columns `bodyWidth` wide, `gap` apart, so a page step is exactly the
  // screen width. `margin` is the space each side, `padding` the space top and bottom.
  Layout.metrics = function (width, height, margin, padding) {
    var side = Math.min(margin, Math.max(0, (width - 100) / 2)); // never squeeze a column below 100px
    return {
      bodyWidth: width - 2 * side,
      bodyHeight: height - 2 * padding,
      gap: 2 * side,
      step: width
    };
  };

  // How many screens wide the strip is, from the position of the last visible character: `lastLeft` is its x on
  // screen, `scrollX` how far the strip is scrolled.
  Layout.pageCount = function (lastLeft, scrollX, width) {
    return Math.max(1, Math.floor((lastLeft + scrollX) / width) + 1);
  };

  Layout.pageAtX = function (x, width) {
    return Math.max(0, Math.floor(x / width));
  };

  // Which part of the screen a tap landed on.
  Layout.zoneForTap = function (x, width) {
    if (x < width / 3) return 'previous';
    if (x > (width * 2) / 3) return 'next';
    return 'menu';
  };

  // Screen index -> what is on it, for a strip of `screens` screens.
  Layout.kind = function (screen, screens) {
    if (screen <= 0) return 'before';
    if (screen >= screens - 1) return 'after';
    return 'page';
  };

  Layout.chapterPage = function (screen) { return Math.max(0, screen - 1); };
  Layout.screenForChapterPage = function (page) { return page + 1; };
  Layout.chapterPageCount = function (screens) { return Math.max(1, screens - 2); };

  if (typeof module !== 'undefined') {
    module.exports = Layout;
  } else {
    global.Reader = global.Reader || {};
    global.Reader.Layout = Layout;
  }
})(this);
