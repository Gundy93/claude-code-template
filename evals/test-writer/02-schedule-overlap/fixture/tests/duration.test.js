'use strict';
// 이슈 18 — 길이 표시. 테스트 이름은 계획 줄 ID로 시작한다.
const test = require('node:test');
const assert = require('node:assert/strict');
const { formatDuration } = require('../duration');

test('T01: 90 → "1시간 30분"', () => {
  assert.equal(formatDuration(90), '1시간 30분');
});

test('T02: 45 → "45분"', () => {
  assert.equal(formatDuration(45), '45분');
});

test('T03: 음수는 RangeError', () => {
  assert.throws(() => formatDuration(-5), RangeError);
});
