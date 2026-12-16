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
