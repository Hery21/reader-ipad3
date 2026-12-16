// The reading position rule. The anchor is the first visible character as of the last time the
// reader turned or scrolled. A layout change (font size, rotation) never changes it; it only
// re-places the view on the page that contains the anchor. Re-reading the position from the
// screen after a relayout would slide it back by up to a page each time.
(function (global) {
  'use strict';

  var Position = {};

  Position.create = function () {
    var anchor = 0;
    var placedPage = 0;

    return {
      anchor: function () { return anchor; },

      // The view was placed on `page` by us (after a relayout, or on open).
      placed: function (page) { placedPage = page; },

      // Start (or start again) at a known position: the saved anchor, shown on `page`.
      restore: function (savedAnchor, page) {
        anchor = savedAnchor;
        placedPage = page;
      },

      // A scroll or page event reported `page`, whose first visible character is
      // `firstVisibleOffset`. Only a change of page is the reader moving; later events
      // for the page we placed are echoes of our own placement. Returns true if it moved.
      moved: function (page, firstVisibleOffset) {
        if (page === placedPage) return false;
        placedPage = page;
        anchor = firstVisibleOffset;
        return true;
      }
    };
  };

  if (typeof module !== 'undefined') {
    module.exports = Position;
  } else {
    global.Reader = global.Reader || {};
    global.Reader.Position = Position;
  }
})(this);
