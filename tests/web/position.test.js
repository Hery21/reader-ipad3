'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const Position = require('../../web/position');

test('a new position starts at the beginning of the chapter', () => {
  assert.equal(Position.create().anchor(), 0);
});

test('turning to another page sets the anchor from the first visible text', () => {
  const pos = Position.create();
  assert.equal(pos.moved(3, 4517), true);
  assert.equal(pos.anchor(), 4517);
});

test('a late scroll event for the page we placed does not move the anchor', () => {
  const pos = Position.create();
  pos.moved(3, 4517);
  pos.placed(5); // relayout put us on page 5, which starts earlier than the anchor
  assert.equal(pos.moved(5, 3769), false);
  assert.equal(pos.anchor(), 4517);
});

test('changing layout and changing back lands on the same text', () => {
  const pos = Position.create();
  pos.moved(3, 4517);
  for (const page of [5, 6, 5, 3]) { // A+, A+, A-, A-: place, then the late scroll events arrive
    pos.placed(page);
    pos.moved(page, 4517 - 100 * page);
  }
  assert.equal(pos.anchor(), 4517);
});

test('turning a page after a relayout updates the anchor again', () => {
  const pos = Position.create();
  pos.moved(3, 4517);
  pos.placed(5);
  assert.equal(pos.moved(6, 5200), true);
  assert.equal(pos.anchor(), 5200);
});

test('restoring a saved position sets the anchor and the page we placed it on', () => {
  const pos = Position.create();
  pos.restore(500, 3);
  assert.equal(pos.anchor(), 500);
  assert.equal(pos.moved(3, 480), false); // an echo of our own placement: the anchor stays at the saved text
  assert.equal(pos.anchor(), 500);
  assert.equal(pos.moved(4, 620), true); // the reader turned a page
  assert.equal(pos.anchor(), 620);
});

test('restoring replaces an earlier position completely', () => {
  const pos = Position.create();
  pos.moved(7, 9000);
  pos.restore(10, 0);
  assert.equal(pos.anchor(), 10);
  assert.equal(pos.moved(0, 0), false);
});
