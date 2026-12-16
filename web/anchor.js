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

  // The text node and offset inside it for a character offset, or null if it is outside the text.
  // At a seam between two text nodes the next node wins, unless `isRangeEnd`: a range should end
  // in the node it covers, not touch the start of the next one.
  Anchor.positionAt = function (root, offset, isRangeEnd) {
    if (offset < 0) return null;
    var walker = root.ownerDocument.createTreeWalker(root, 4 /* NodeFilter.SHOW_TEXT */);
    var remaining = offset;
    var node;
    while ((node = walker.nextNode())) {
      var length = node.data.length;
      if (remaining < length || (isRangeEnd && remaining === length)) {
        return { node: node, offset: remaining };
      }
      remaining -= length;
    }
    return remaining === 0 && offset > 0 ? lastTextEnd(root) : null;
  };

  function lastTextEnd(root) {
    var walker = root.ownerDocument.createTreeWalker(root, 4);
    var last = null;
    while (walker.nextNode()) last = walker.currentNode;
    return last && { node: last, offset: last.data.length };
  }

  if (typeof module !== 'undefined') {
    module.exports = Anchor;
  } else {
    global.Reader = global.Reader || {};
    global.Reader.Anchor = Anchor;
  }
})(this);
