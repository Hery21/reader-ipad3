// Throwaway spike code: paged layout, turn timing, selection to offsets, highlight re-anchoring.
// Not tested and not shipped; the tested parts live in web/anchor.js.
(function () {
  'use strict';
  var PAD = 24, root = document.body, Anchor = Reader.Anchor;
  var mode = 'scroll', page = 0, pages = 1, fontPx = 20, highlights = [], busy = false;
  // The reading position is stored, not re-read from the screen: a page starts at or before the
  // text you were reading, so re-reading it after each relayout drifts backwards.
  var position = Reader.Position.create();
  function currentPage() { return mode === 'native' ? Math.round(window.pageXOffset / pageWidth()) : page; }
  function userMoved() { position.moved(currentPage(), firstVisibleOffset()); }

  // One iframe per message: assigning window.location twice in one turn loses the first.
  function post(kind, data) {
    var frame = document.createElement('iframe');
    frame.style.display = 'none';
    frame.src = 'spike://' + kind + '?' + encodeURIComponent(JSON.stringify(data));
    document.documentElement.appendChild(frame);
    setTimeout(function () { document.documentElement.removeChild(frame); }, 0);
  }
  function pageWidth() { return window.innerWidth; }

  function layout() {
    var t0 = performance.now(), W = pageWidth(), H = window.innerHeight, s = root.style;
    root.style.fontSize = fontPx + 'px';
    root.style.lineHeight = '1.5';
    root.style.fontFamily = 'Georgia';
    s.webkitTransition = 'none'; s.webkitTransform = ''; page = 0;
    if (mode === 'scroll') {
      document.documentElement.style.overflow = '';
      s.margin = PAD + 'px'; s.width = ''; s.height = 'auto';
      s.webkitColumnWidth = 'auto'; s.webkitColumnGap = 'normal';
      pages = 1;
    } else {
      // 'paged' moves the page with a CSS transform; 'native' lets the UIScrollView page it.
      document.documentElement.style.overflow = mode === 'paged' ? 'hidden' : '';
      s.margin = PAD + 'px'; s.width = (W - 2 * PAD) + 'px'; s.height = (H - 2 * PAD) + 'px';
      s.webkitColumnWidth = (W - 2 * PAD) + 'px'; s.webkitColumnGap = (2 * PAD) + 'px';
      s.webkitColumnFill = 'auto';
      // scrollWidth was unreliable on iOS 9; the last character's position is not.
      // Trailing whitespace is collapsed and has no position, so measure the last visible character.
      var len = root.textContent.replace(/\s+$/, '').length, last = Anchor.rangeFor(root, len - 1, len);
      pages = Math.floor((last.getBoundingClientRect().left + window.pageXOffset) / W) + 1;
    }
    window.scrollTo(0, 0);
    return performance.now() - t0;
  }

  function showPage(p, animate) {
    page = Math.max(0, Math.min(pages - 1, p));
    if (mode === 'native') { // only the UIScrollView can animate; the app does it for taps
      if (animate) post('turnTo', { x: page * pageWidth() }); else window.scrollTo(page * pageWidth(), 0);
      return;
    }
    root.style.webkitTransition = animate ? '-webkit-transform 0.25s ease-out' : 'none';
    root.style.webkitTransform = 'translate3d(' + (-page * pageWidth()) + 'px,0,0)';
  }

  function firstVisibleOffset() {
    var r = document.caretRangeFromPoint(PAD + 4, PAD + 4);
    return r ? Anchor.offsetOf(root, r.startContainer, r.startOffset) : 0;
  }

  function goToOffset(off) {
    var r = Anchor.rangeFor(root, off, off + 1);
    if (!r) return;
    var rect = r.getBoundingClientRect();
    if (mode === 'scroll') { window.scrollTo(0, rect.top + window.pageYOffset - PAD); return; }
    var absolute = rect.left + window.pageXOffset + (mode === 'paged' ? page * pageWidth() : 0);
    showPage(Math.floor(absolute / pageWidth()), false);
  }

  // Wraps every text-node piece of [start, end) in <span class="hl">.
  function wrap(start, end) {
    var walker = document.createTreeWalker(root, 4), n, at = 0, hits = [];
    while ((n = walker.nextNode())) {
      var len = n.data.length;
      if (at < end && at + len > start) hits.push({ node: n, lo: Math.max(start, at) - at, hi: Math.min(end, at + len) - at });
      at += len;
    }
    hits.forEach(function (h) {
      var mid = h.lo > 0 ? h.node.splitText(h.lo) : h.node;
      if (h.hi - h.lo < mid.data.length) mid.splitText(h.hi - h.lo);
      var span = document.createElement('span');
      span.className = 'hl'; span.style.background = '#ffe066';
      mid.parentNode.replaceChild(span, mid); span.appendChild(mid);
    });
  }
  function unwrapAll() {
    var spans = root.querySelectorAll('span.hl'), i, s, p;
    for (i = 0; i < spans.length; i++) {
      s = spans[i]; p = s.parentNode;
      while (s.firstChild) p.insertBefore(s.firstChild, s);
      p.removeChild(s); p.normalize();
    }
  }
  function verify() {
    var ok = 0, bad = [];
    highlights.forEach(function (h) {
      var r = Anchor.rangeFor(root, h.start, h.end);
      if (r && r.toString() === h.quote) ok++; else bad.push(h.quote.slice(0, 20));
    });
    return { ok: ok, total: highlights.length, bad: bad, spans: root.querySelectorAll('span.hl').length };
  }

  function relayout(label) {
    var sel = window.getSelection();
    var saved = sel.rangeCount && !sel.isCollapsed ? Anchor.offsetsOf(root, sel.getRangeAt(0)) : null;
    var before = position.anchor(), ms = layout();
    root.style.visibility = 'hidden'; // no flash of the wrong page while the scroll view catches up
    unwrapAll(); highlights.forEach(function (h) { wrap(h.start, h.end); });
    goToOffset(before);
    // The native selection overlay does not reflow, and re-creating the range did not move it,
    // so a layout change just clears the selection.
    if (saved) sel.removeAllRanges();
    position.placed(currentPage());
    var after = firstVisibleOffset(), v = verify();
    setTimeout(function () { root.style.visibility = ''; }, 250);
    post('probe', { wantPage: page, pages: pages, cleared: !!saved, mode: mode });
    post('result', { test: 'C ' + label, layoutMs: Math.round(ms), pages: pages,
      anchor: before, anchorText: root.textContent.substr(before, 18), pageStartText: root.textContent.substr(after, 18), drift: Math.abs(after - before), highlights: v.ok + '/' + v.total, spans: v.spans, bad: v.bad });
  }

  window.Spike = {
    setMode: function (m) { mode = m; relayout('mode ' + m); },
    setFont: function (delta) { fontPx = Math.max(12, Math.min(40, fontPx + delta)); relayout('font ' + fontPx); },
    rotated: function () { relayout('rotate ' + window.innerWidth + 'x' + window.innerHeight); },
    turnTest: function () {
      if (mode === 'native') return post('nativeTurns', { pages: pages });
      if (mode !== 'paged' || busy) return post('result', { test: 'A', error: 'switch to a paged mode first' });
      busy = true; showPage(0, false);
      var stamps = [], running = true, turns = Math.min(30, pages - 1), done = 0;
      (function tick(ts) { if (!running) return; stamps.push(ts); requestAnimationFrame(tick); })(performance.now());
      var timer = setInterval(function () {
        if (done >= turns) {
          clearInterval(timer); running = false; busy = false;
          var gaps = [], i; for (i = 1; i < stamps.length; i++) gaps.push(stamps[i] - stamps[i - 1]);
          gaps.sort(function (a, b) { return a - b; });
          post('result', { test: 'A turns', pages: pages, turns: done, frames: gaps.length,
            medianMs: Math.round(gaps[Math.floor(gaps.length / 2)]), p95Ms: Math.round(gaps[Math.floor(gaps.length * 0.95)]),
            maxMs: Math.round(gaps[gaps.length - 1]), over34ms: gaps.filter(function (g) { return g > 34; }).length });
          return;
        }
        showPage(page + 1, true); done++;
      }, 450);
    },
    selection: function () {
      var sel = window.getSelection();
      if (!sel.rangeCount || sel.isCollapsed) return null;
      var o = Anchor.offsetsOf(root, sel.getRangeAt(0));
      return JSON.stringify({ start: o.start, end: o.end, quote: sel.toString() });
    },
    highlightSelection: function () {
      var json = Spike.selection(); if (!json) return;
      var h = JSON.parse(json); highlights.push(h); wrap(h.start, h.end);
      window.getSelection().removeAllRanges();
      post('result', { test: 'B highlight', start: h.start, end: h.end, quote: h.quote.slice(0, 40), highlights: highlights.length });
    }
  };

  // iOS only fires click for elements it thinks are clickable, and taps in the margin hit <html>.
  document.documentElement.style.cursor = 'pointer';
  // Clickable elements get a translucent grey box on tap in iOS; hide it.
  document.documentElement.style.webkitTapHighlightColor = 'rgba(0,0,0,0)';
  root.style.webkitTapHighlightColor = 'rgba(0,0,0,0)';
  document.documentElement.addEventListener('click', function (e) {
    if (mode === 'scroll' || !window.getSelection().isCollapsed) return;
    var x = e.clientX / pageWidth();
    if (mode === 'native') page = Math.round(window.pageXOffset / pageWidth());
    if (x > 0.66) showPage(page + 1, true); else if (x < 0.33) showPage(page - 1, true);
    setTimeout(userMoved, 350);
  });
  var scrollTimer;
  window.addEventListener('scroll', function () { clearTimeout(scrollTimer); scrollTimer = setTimeout(userMoved, 150); });
  layout();
})();
