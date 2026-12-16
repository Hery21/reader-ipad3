'use strict';
const fs = require('node:fs');
const path = require('node:path');
const { JSDOM } = require('jsdom');

// Loads a file from tests/fixtures as an XHTML document, like the app's web view does.
exports.loadFixture = function loadFixture(name) {
  const file = path.join(__dirname, '..', 'fixtures', name);
  return new JSDOM(fs.readFileSync(file, 'utf8'), { contentType: 'application/xhtml+xml' }).window;
};

// Parses an HTML fragment and returns its <body>, for tests that build their own DOM.
exports.bodyFrom = function bodyFrom(html) {
  return new JSDOM('<!DOCTYPE html><body>' + html + '</body>').window.document.body;
};
