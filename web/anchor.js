// Text offsets <-> DOM positions. An offset counts every character of every text node under `root`,
// in document order, so it does not change when markup is added around the text (highlights).
(function (global) {
  'use strict';

  var Anchor = {};

  // Offset of (node, nodeOffset) from the start of `root`. The pair is what a DOM Range reports,
  // so `node` may be a text node or an element (nodeOffset is then a child index).
  Anchor.offsetOf = function (root, node, nodeOffset) {
    var range = root.ownerDocument.createRange();
    range.setStart(root, 0);
    range.setEnd(node, nodeOffset);
    return range.toString().length;
  };

  if (typeof module !== 'undefined') {
    module.exports = Anchor;
  } else {
    global.Reader = global.Reader || {};
    global.Reader.Anchor = Anchor;
  }
})(this);
