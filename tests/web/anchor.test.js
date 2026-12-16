'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { bodyFrom } = require('./dom');
const Anchor = require('../../web/anchor');

test('offsetOf counts the characters of all earlier text', () => {
  const body = bodyFrom('<p>Hello <em>big</em> world</p>');
  const big = body.querySelector('em').firstChild;
  const world = body.querySelector('p').lastChild;
  assert.equal(Anchor.offsetOf(body, big, 0), 6);
  assert.equal(Anchor.offsetOf(body, big, 2), 8);
  assert.equal(Anchor.offsetOf(body, world, 1), 10);
});

test('offsetOf accepts an element boundary, as a Range reports it', () => {
  const body = bodyFrom('<p>One</p><p>Two</p>');
  assert.equal(Anchor.offsetOf(body, body, 0), 0);
  assert.equal(Anchor.offsetOf(body, body, 1), 3);
  assert.equal(Anchor.offsetOf(body, body, 2), 6);
});

test('positionAt finds the text node and offset for a character offset', () => {
  const body = bodyFrom('<p>Hello <em>big</em> world</p>');
  const big = body.querySelector('em').firstChild;
  const pos = Anchor.positionAt(body, 7);
  assert.equal(pos.node, big);
  assert.equal(pos.offset, 1);
});

test('positionAt round-trips with offsetOf for every offset', () => {
  const body = bodyFrom('<p>Hello <em>big</em> world</p><p>Two</p>');
  const length = body.textContent.length;
  for (let i = 0; i <= length; i++) {
    const pos = Anchor.positionAt(body, i);
    assert.equal(Anchor.offsetOf(body, pos.node, pos.offset), i);
  }
});

test('positionAt at a seam picks the next node, or the previous one for a range end', () => {
  const body = bodyFrom('<p>Hello <em>big</em> world</p>');
  const hello = body.querySelector('p').firstChild;
  const big = body.querySelector('em').firstChild;
  assert.equal(Anchor.positionAt(body, 6).node, big);
  const end = Anchor.positionAt(body, 6, true);
  assert.equal(end.node, hello);
  assert.equal(end.offset, 6);
});

test('positionAt rejects an offset outside the text', () => {
  const body = bodyFrom('<p>Hi</p>');
  assert.equal(Anchor.positionAt(body, 3), null);
  assert.equal(Anchor.positionAt(body, -1), null);
});

test('rangeFor and offsetsOf convert between offsets and a DOM Range', () => {
  const body = bodyFrom('<p>Hello <em>big</em> world</p>');
  const range = Anchor.rangeFor(body, 4, 9);
  assert.equal(range.toString(), 'o big');
  assert.deepEqual(Anchor.offsetsOf(body, range), { start: 4, end: 9 });
});

test('rangeFor returns null when either end is outside the text', () => {
  const body = bodyFrom('<p>Hi</p>');
  assert.equal(Anchor.rangeFor(body, 0, 5), null);
  assert.equal(Anchor.rangeFor(body, 2, 1), null);
});

test('offsets stay valid after text inside one node is wrapped in a highlight element', () => {
  const body = bodyFrom('<p>Hello <em>big</em> world</p>');
  const mark = body.ownerDocument.createElement('span');
  Anchor.rangeFor(body, 2, 4).surroundContents(mark); // "ll" inside the first text node
  assert.equal(body.textContent, 'Hello big world');
  assert.equal(Anchor.rangeFor(body, 2, 4).toString(), 'll');
  assert.equal(Anchor.rangeFor(body, 4, 9).toString(), 'o big');
  assert.equal(Anchor.positionAt(body, 12).node, body.querySelector('p').lastChild);
});
