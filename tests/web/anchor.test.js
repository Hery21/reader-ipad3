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
