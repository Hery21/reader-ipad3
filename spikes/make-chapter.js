'use strict';
// Generates a long, deterministic test chapter (spikes only). Usage: node make-chapter.js [words]
const fs = require('node:fs');
const path = require('node:path');

const words = ('the of and to in a is that it was for on are as with his they at be this from have or by one had not but ' +
  'what all were when we there can an your which their said if do will each about how up out them then she many some so ' +
  'these would other into has more her two like him see time could no make than first been its who now people my made over did ' +
  'down only way find use may water long little very after words called just where most know winter lantern harbour ' +
  'quietly remembered across window bright distance morning silence river mountain letters weather').split(' ');
let seed = 451;
const rand = () => ((seed = (seed * 1664525 + 1013904223) >>> 0) / 4294967296);
const pick = () => words[Math.floor(rand() * words.length)];
const sentence = () => {
  const n = 6 + Math.floor(rand() * 14);
  const parts = Array.from({ length: n }, pick);
  if (rand() < 0.25) parts[1] = '<em>' + parts[1] + ' ' + parts[2] + '</em>';
  if (rand() < 0.1) parts[3] = '<a href="#n">' + parts[3] + '</a>';
  return parts.join(' ').replace(/^./, (c) => c.toUpperCase()) + '.';
};

const total = Number(process.argv[2]) || 12000;
let html = '<h1>Chapter <em>One</em></h1>\n';
for (let count = 0; count < total; ) {
  const sentences = Array.from({ length: 3 + Math.floor(rand() * 5) }, sentence);
  const text = sentences.join(' ');
  count += text.split(/\s+/).length;
  html += '<p>' + text + '</p>\n';
}
const page = '<!DOCTYPE html>\n<html><head><meta charset="utf-8">' +
  '<meta name="viewport" content="width=device-width, initial-scale=1, user-scalable=no">' +
  '<title>Spike chapter</title></head><body>\n' + html +
  '<script src="anchor.js"></script><script src="position.js"></script><script src="spike.js"></script></body></html>\n';
fs.writeFileSync(path.join(__dirname, 'Resources', 'chapter.html'), page);
console.log('chapter.html:', page.length, 'bytes');
