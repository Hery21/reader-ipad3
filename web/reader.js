// The page side of the reader: lays a chapter out, keeps the reading position, and talks to the app.
// Loaded last, after anchor.js, layout.js and position.js, at the end of the chapter's <body>.
// The app calls Reader.start / relayout / goToOffset / goToFragment; the page posts messages back as
// "reader://<kind>?<json>" navigations (see post). This glue touches real layout, so it is checked on the iPad
// (docs/device-checklist.md); the arithmetic it relies on is tested in tests/web.
(function () {
  'use strict';

  var Anchor = Reader.Anchor, Layout = Reader.Layout, Position = Reader.Position;
  var root = document.body;
  var PAD = 48; // space above and below the text in paged mode: the top bar and the progress line sit in it
  var config = null, ready = false, screens = 1, step = 1;
  var position = Position.create();
  var settleTimer = null;
  var timings = {}; // how long each stage of the last layout took, for the app's log
  var held = false; // the app is moving the page on purpose (pre-painting a neighbour): not a reader's move

  // One iframe per message: assigning window.location twice in one turn loses the first.
  function post(kind, data) {
    data = data || {};
    data.gen = config ? config.gen : 0; // the app ignores messages from a chapter it has already left
    var frame = document.createElement('iframe');
    frame.style.display = 'none';
    frame.src = 'reader://' + kind + '?' + encodeURIComponent(JSON.stringify(data));
    document.documentElement.appendChild(frame);
    setTimeout(function () { document.documentElement.removeChild(frame); }, 0);
  }

  function textEnd() { return root.textContent.replace(/\s+$/, '').length; } // trailing whitespace has no position

  function screenNow() { return Math.round(window.pageXOffset / step); }

  function ensureLayoutStyle() {
    if (document.getElementById('rd-layout')) return;
    var style = document.createElement('style');
    style.id = 'rd-layout';
    // One empty column before and after the chapter: swiping onto either means "previous/next chapter".
    style.textContent =
      'body.rd-paged::before{content:"";display:block;height:100%;-webkit-column-break-after:always}' +
      'body.rd-paged::after{content:"";display:block;height:100%;-webkit-column-break-before:always}' +
      'html{cursor:pointer;-webkit-tap-highlight-color:rgba(0,0,0,0)}';
    document.head.appendChild(style);
  }

  function setFitRule(css) {
    var style = document.getElementById('rd-fit');
    if (!style) {
      style = document.createElement('style');
      style.id = 'rd-fit';
      document.head.appendChild(style);
    }
    style.textContent = css;
  }

  function applyLayout() {
    var w = window.innerWidth, h = window.innerHeight, s = root.style;
    if (config.paged) {
      var m = Layout.metrics(w, h, config.margin, PAD);
      root.className = 'rd-paged';
      s.margin = PAD + 'px ' + (m.gap / 2) + 'px';
      s.padding = '0';
      s.width = m.bodyWidth + 'px';
      s.height = m.bodyHeight + 'px';
      s.webkitColumnWidth = m.bodyWidth + 'px';
      s.webkitColumnGap = m.gap + 'px';
      s.webkitColumnFill = 'auto';
      step = m.step;
      setFitRule(Layout.imageFitCSS(m.bodyWidth, m.bodyHeight));
      window.scrollTo(0, 0);
      var end = textEnd(), last = end ? Anchor.rangeFor(root, end - 1, end) : null;
      var fromText = last ? Layout.pageCount(last.getBoundingClientRect().left, window.pageXOffset, step) + 1 : 0;
      screens = Layout.screenCount(fromText, document.documentElement.scrollWidth, step);
    } else {
      root.className = '';
      s.cssText = '';
      setFitRule('');
      step = w;
      screens = 1;
      window.scrollTo(0, 0);
    }
  }

  // The offset of the first character on screen, or null if nothing is there (a sentinel screen).
  function firstVisibleOffset() {
    var x = config.paged ? (window.innerWidth - parseFloat(root.style.width)) / 2 + 4 : config.margin + 4;
    var range = document.caretRangeFromPoint(x, PAD + 4);
    return range ? Anchor.offsetOf(root, range.startContainer, range.startOffset) : null;
  }

  // Move so that `offset` is on screen; returns the screen (paged) or 0 (scroll). A chapter with no text to find
  // (a cover that is just an image) goes to its first real page, or its last when `atEnd`.
  function show(offset, atEnd) {
    var length = textEnd(), at = Math.min(Math.max(0, offset), Math.max(0, length - 1)), rect = null;
    for (var i = 0; i < 200 && at + i < length; i++) { // a character with no box (collapsed whitespace) has no position
      var range = Anchor.rangeFor(root, at + i, at + i + 1);
      var box = range && range.getBoundingClientRect();
      if (box && box.height > 0) { rect = box; break; }
    }
    if (!rect) {
      if (config.paged) {
        var fallback = Layout.fallbackScreen(atEnd, screens);
        window.scrollTo(fallback * step, 0);
        return fallback;
      }
      window.scrollTo(0, atEnd ? document.documentElement.scrollHeight : 0);
      return 0;
    }
    if (config.paged) {
      var screen = Layout.pageAtX(rect.left + window.pageXOffset, step);
      window.scrollTo(screen * step, 0);
      return screen;
    }
    window.scrollTo(0, Math.max(0, rect.top + window.pageYOffset - PAD));
    return 0;
  }

  function placeAt(offset, atEnd) {
    var screen = show(offset, atEnd);
    position.restore(offset, config.paged ? screen : scrollPage());
  }

  function scrollPage() { return Math.round(window.pageYOffset / Math.max(1, window.innerHeight)); }

  function describe() {
    return {
      offset: position.anchor(),
      screen: config.paged ? screenNow() : scrollPage(),
      screens: screens,
      chapterPages: config.paged ? Layout.chapterPageCount(screens) : 1,
      chapterPage: config.paged ? Layout.chapterPage(screenNow()) : 0,
      textLength: root.textContent.length,
      scrollY: window.pageYOffset,
      scrollHeight: document.documentElement.scrollHeight,
      timings: timings,
      // for diagnosing layout problems on the device
      innerWidth: window.innerWidth,
      innerHeight: window.innerHeight,
      scrollWidth: document.documentElement.scrollWidth,
      pageX: window.pageXOffset,
      step: step
    };
  }

  function settled() {
    settleTimer = null;
    if (!ready || held) return;
    var screen = config.paged ? screenNow() : scrollPage();
    if (config.paged) {
      var kind = Layout.kind(screen, screens);
      if (kind === 'before') return post('advance', { direction: 'previous' });
      if (kind === 'after') return post('advance', { direction: 'next' });
    }
    var offset = firstVisibleOffset();
    if (offset !== null && position.moved(screen, offset)) post('moved', describe());
    else if (offset === null) return;
  }

  window.addEventListener('scroll', function () {
    if (settleTimer) clearTimeout(settleTimer);
    settleTimer = setTimeout(settled, 120);
  });

  document.documentElement.addEventListener('click', function (event) {
    if (!ready || !window.getSelection().isCollapsed) return;
    for (var node = event.target; node && node !== document; node = node.parentNode) {
      if (node.nodeName === 'A' && node.getAttribute('href')) return; // the app handles links
    }
    post('tap', { zone: Layout.zoneForTap(event.clientX, window.innerWidth) });
  });

  // A rotation takes the web view a moment: measuring before it has the new size gives the old layout.
  function whenSized(c, then) {
    var waited = 0;
    (function check() {
      if (Layout.sizeMatches(window.innerWidth, window.innerHeight, c.width, c.height) || waited >= 4000) return then();
      waited += 50;
      setTimeout(check, 50);
    })();
  }

  var api = {
    // config: { paged, margin, offset (where to start, default 0), atEnd (start on the chapter's last page),
    //           width, height (the size the web view should have), gen }
    start: function (c) {
      config = c;
      ready = false;
      var began = Date.now();
      whenSized(c, function () {
        timings.sizedMs = Date.now() - began;
        ensureLayoutStyle();
        applyLayout();
        timings.layoutMs = Date.now() - began - timings.sizedMs;
        if (c.atEnd) {
          placeAt(Math.max(0, textEnd() - 1), true);
          var first = firstVisibleOffset();
          if (first !== null) position.restore(first, config.paged ? screenNow() : scrollPage());
        } else {
          placeAt(c.offset || 0, false);
        }
        timings.totalMs = Date.now() - began;
        ready = true;
        post('ready', describe());
      });
    },

    // After a settings change or a rotation: same text, new layout. The stored anchor decides where we land.
    relayout: function (c) {
      var anchor = position.anchor();
      ready = false;
      config = c;
      var began = Date.now();
      whenSized(c, function () {
        timings.sizedMs = Date.now() - began;
        applyLayout();
        timings.layoutMs = Date.now() - began - timings.sizedMs;
        placeAt(anchor, false);
        timings.totalMs = Date.now() - began;
        ready = true;
        post('ready', describe());
      });
    },

    goToOffset: function (offset) { placeAt(offset); post('moved', describe()); },

    goToFragment: function (id) {
      var target = document.getElementById(id) || document.getElementsByName(id)[0];
      if (!target) return false;
      api.goToOffset(Anchor.offsetOf(root, target, 0));
      return true;
    },

    // While held, scrolling is the app's own doing and is ignored. Releasing marks wherever the page is as placed.
    hold: function (on) {
      held = !!on;
      if (!held && config && ready) position.placed(config.paged ? screenNow() : scrollPage());
    },

    describe: function () { return JSON.stringify(describe()); }
  };

  window.Reader = window.Reader || {};
  for (var name in api) window.Reader[name] = api[name];
})();
