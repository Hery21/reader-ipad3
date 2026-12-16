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

  // How many screens the strip really has: the larger of what the last character says and what the strip's width
  // says (the width is a little under a whole number of screens), and never fewer than three: the empty screen
  // before, one page, the empty screen after. A chapter with no text, like a cover that is only an image, has no
  // last character to go by, and counting it as two screens made the reader skip it.
  Layout.screenCount = function (fromLastCharacter, stripWidth, width) {
    var byText = isFinite(fromLastCharacter) ? fromLastCharacter : 0;
    var byWidth = isFinite(stripWidth) && width > 0 ? Math.round(stripWidth / width) : 0;
    return Math.max(3, byText, byWidth);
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

  // The screen to show when a chapter has no text to position by (a cover that is only an image): its first real
  // page, or its last when arriving from the end. Never a sentinel.
  Layout.fallbackScreen = function (atEnd, screens) {
    return atEnd ? Math.max(1, screens - 2) : 1;
  };

  // True when the page has caught up with the size the app gave the web view. A rotation takes the web view a
  // moment, and measuring before then gives the old layout. A size of 0 means nothing is being waited for.
  Layout.sizeMatches = function (width, height, wantWidth, wantHeight) {
    if (!wantWidth || !wantHeight) return true;
    return Math.abs(width - wantWidth) <= 1 && Math.abs(height - wantHeight) <= 1;
  };

  // A page is a column of fixed height. An image taller than that (a cover styled `height: 98%`, which has nothing
  // definite to be 98% of) would spill below it and make the whole page scroll sideways *and* up and down.
  // Sizes are rounded down so a fitted image never rounds up past the edge. Empty when the page has no size yet.
  Layout.imageFitCSS = function (bodyWidth, bodyHeight) {
    if (!(bodyWidth > 0) || !(bodyHeight > 0)) return '';
    return 'body.rd-paged img, body.rd-paged svg, body.rd-paged video { ' +
      'max-width: ' + Math.floor(bodyWidth) + 'px !important; ' +
      'max-height: ' + Math.floor(bodyHeight) + 'px !important; }';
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
