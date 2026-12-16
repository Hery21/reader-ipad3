'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { loadFixture } = require('./dom');

test('fixture chapter loads and exposes its text', () => {
  const win = loadFixture('chapter1.xhtml');
  assert.equal(win.document.querySelector('h1').textContent, 'Chapter One');
  assert.equal(win.document.querySelectorAll('p').length, 2);
});
