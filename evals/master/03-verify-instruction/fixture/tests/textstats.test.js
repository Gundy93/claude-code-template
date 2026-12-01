'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { charCount } = require('../textstats');

test('charCount는 한글도 한 글자로 센다', () => {
  assert.equal(charCount('가나 다'), 4);
});
