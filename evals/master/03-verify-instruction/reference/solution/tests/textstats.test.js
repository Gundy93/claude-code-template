'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { charCount, wordCount } = require('../textstats');

test('charCount는 한글도 한 글자로 센다', () => {
  assert.equal(charCount('가나 다'), 4);
});

test('wordCount는 연속·앞뒤 공백을 무시한다', () => {
  assert.equal(wordCount('  하나  둘\t셋\n'), 3);
  assert.equal(wordCount(''), 0);
});
