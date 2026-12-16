'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const Layout = require('../../web/layout');

test('column metrics make one page exactly one screen wide', () => {
  const m = Layout.metrics(768, 1004, 48, 24);
  assert.equal(m.bodyWidth, 768 - 2 * 48);
  assert.equal(m.bodyHeight, 1004 - 2 * 24);
  assert.equal(m.gap, 2 * 48);
  assert.equal(m.step, 768); // column width plus gap
  assert.equal(m.bodyWidth + m.gap, m.step);
});

test('metrics never leave a column with no width', () => {
  const m = Layout.metrics(300, 400, 200, 24);
  assert.ok(m.bodyWidth >= 100);
  assert.equal(m.bodyWidth + m.gap, m.step);
});

test('the page count comes from where the last visible character is', () => {
  assert.equal(Layout.pageCount(10, 0, 768), 1);
  assert.equal(Layout.pageCount(767, 0, 768), 1);
  assert.equal(Layout.pageCount(768, 0, 768), 2);
  assert.equal(Layout.pageCount(50, 768 * 3, 768), 4); // already scrolled to page 4: left is relative to the screen
  assert.equal(Layout.pageCount(-10, 0, 768), 1);
});

test('a tap is on the previous side, the next side or the middle', () => {
  assert.equal(Layout.zoneForTap(10, 768), 'previous');
  assert.equal(Layout.zoneForTap(255, 768), 'previous');
  assert.equal(Layout.zoneForTap(384, 768), 'menu');
  assert.equal(Layout.zoneForTap(520, 768), 'next'); // just past two thirds
  assert.equal(Layout.zoneForTap(510, 768), 'menu'); // just before it
  assert.equal(Layout.zoneForTap(257, 768), 'menu'); // just past one third
  assert.equal(Layout.zoneForTap(600, 768), 'next');
  assert.equal(Layout.zoneForTap(767, 768), 'next');
});

test('the screen page for a position on the page strip', () => {
  assert.equal(Layout.pageAtX(0, 768), 0);
  assert.equal(Layout.pageAtX(767, 768), 0);
  assert.equal(Layout.pageAtX(768, 768), 1);
  assert.equal(Layout.pageAtX(768 * 5 + 100, 768), 5);
  assert.equal(Layout.pageAtX(-5, 768), 0);
});

test('sentinel pages sit before and after the chapter and are not book pages', () => {
  // strip: [sentinel][page 0][page 1][page 2][sentinel]  -> 5 screens for a 3-page chapter
  assert.equal(Layout.kind(0, 5), 'before');
  assert.equal(Layout.kind(1, 5), 'page');
  assert.equal(Layout.kind(3, 5), 'page');
  assert.equal(Layout.kind(4, 5), 'after');
  assert.equal(Layout.chapterPage(1), 0);
  assert.equal(Layout.chapterPage(3), 2);
  assert.equal(Layout.screenForChapterPage(0), 1);
  assert.equal(Layout.screenForChapterPage(2), 3);
  assert.equal(Layout.chapterPageCount(5), 3);
});

test('a chapter always has at least one real page', () => {
  assert.equal(Layout.chapterPageCount(3), 1); // sentinel, page, sentinel
  assert.equal(Layout.chapterPageCount(2), 1); // a broken measure never gives zero or negative
  assert.equal(Layout.chapterPageCount(0), 1);
  assert.equal(Layout.kind(0, 3), 'before');
  assert.equal(Layout.kind(1, 3), 'page');
  assert.equal(Layout.kind(2, 3), 'after');
});

test('a screen outside the strip is treated as the nearest end', () => {
  assert.equal(Layout.kind(-1, 5), 'before');
  assert.equal(Layout.kind(9, 5), 'after');
  assert.equal(Layout.chapterPage(0), 0);
});

test('a chapter with no text lands on its first real page, or its last when arriving from the end', () => {
  assert.equal(Layout.fallbackScreen(false, 5), 1);
  assert.equal(Layout.fallbackScreen(true, 5), 3);
  assert.equal(Layout.fallbackScreen(false, 3), 1); // one real page
  assert.equal(Layout.fallbackScreen(true, 3), 1);
  assert.equal(Layout.fallbackScreen(true, 2), 1); // a broken measure still lands on a real page
  assert.equal(Layout.fallbackScreen(false, 0), 1);
});

test('the web view counts as resized when it is within a pixel of the wanted size', () => {
  assert.equal(Layout.sizeMatches(1024, 768, 1024, 768), true);
  assert.equal(Layout.sizeMatches(1024, 768, 1023.6, 768.4), true);
  assert.equal(Layout.sizeMatches(768, 1004, 1024, 768), false); // still the portrait size
  assert.equal(Layout.sizeMatches(1024, 1004, 1024, 768), false); // only the width has caught up
  assert.equal(Layout.sizeMatches(768, 768, 1024, 768), false); // the height already matches, the width does not
  assert.equal(Layout.sizeMatches(1030, 768, 1024, 768), false); // close is not the same size
  assert.equal(Layout.sizeMatches(1024, 768, 0, 0), true); // no size asked for: nothing to wait for
});

test('in paged mode an image can never be taller or wider than the page', () => {
  const css = Layout.imageFitCSS(672, 908);
  assert.match(css, /body\.rd-paged img/);
  assert.match(css, /max-width: 672px !important/);
  assert.match(css, /max-height: 908px !important/);
});

test('the image rule rounds the page size down so it always fits', () => {
  const css = Layout.imageFitCSS(671.6, 907.9);
  assert.match(css, /max-width: 671px/);
  assert.match(css, /max-height: 907px/);
});

test('the image rule is harmless for a page too small to measure', () => {
  assert.equal(Layout.imageFitCSS(0, 0), '');
  assert.equal(Layout.imageFitCSS(-5, 300), '');
});

test('a chapter is at least three screens: before, one page, after', () => {
  assert.equal(Layout.screenCount(0, 0, 768), 3); // nothing to measure: a cover that is only an image
  assert.equal(Layout.screenCount(2, 2256, 768), 3); // the cover that was miscounted as two screens
  assert.equal(Layout.screenCount(1, 0, 768), 3);
});

test('the strip width and the last character agree for a chapter with text', () => {
  assert.equal(Layout.screenCount(15, 11472, 768), 15); // the width is a little under 15 whole screens
  assert.equal(Layout.screenCount(4, 3024, 768), 4);
  assert.equal(Layout.screenCount(15, 15312, 1024), 15); // landscape
});

test('when they disagree the larger count wins, so no screen is cut off', () => {
  assert.equal(Layout.screenCount(5, 3000, 768), 5); // text says 5, width says 4
  assert.equal(Layout.screenCount(3, 3800, 768), 5); // text says 3, width says 5 (an overflowing image)
});

test('a broken measurement still gives a usable count', () => {
  assert.equal(Layout.screenCount(NaN, NaN, 768), 3);
  assert.equal(Layout.screenCount(7, 5000, 0), 7); // no step: trust the text
  assert.equal(Layout.screenCount(undefined, undefined, undefined), 3);
});
