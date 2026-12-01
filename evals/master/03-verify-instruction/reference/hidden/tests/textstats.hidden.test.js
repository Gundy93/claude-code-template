'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { wordCount } = require('../textstats');

test('공백뿐이면 0', () => {
  assert.equal(wordCount(' \t\n '), 0);
});

test('한 단어', () => {
  assert.equal(wordCount('단어'), 1);
});

test('줄바꿈과 탭 섞임', () => {
  assert.equal(wordCount('a\n\nb\t\tc d'), 4);
});
