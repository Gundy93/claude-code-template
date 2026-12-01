'use strict';
// 이슈 21 — 회의실 일정 겹침 검사
const test = require('node:test');
const assert = require('node:assert/strict');
const { overlaps, findConflicts } = require('../schedule');

const ev = (id, start, end) => ({ id, start, end });

test('T01: 540–600과 570–630은 겹친다', () => {
  assert.equal(overlaps(ev('a', 540, 600), ev('b', 570, 630)), true);
});

test('T02: 600–660과 660–720은 겹치지 않는다', () => {
  assert.equal(overlaps(ev('a', 600, 660), ev('b', 660, 720)), false);
});

test('T03: 540–720 안에 600–660이 들어 있으면 겹친다 — 인자 순서를 바꿔도 같다', () => {
  const outer = ev('a', 540, 720);
  const inner = ev('b', 600, 660);
  assert.equal(overlaps(outer, inner), true);
  assert.equal(overlaps(inner, outer), true);
});

test('T04: c, b, a 순서로 넣어도 [["a","b"],["b","c"]]', () => {
  const a = ev('a', 540, 600);
  const b = ev('b', 570, 660);
  const c = ev('c', 630, 700);
  assert.deepEqual(findConflicts([c, b, a]), [['a', 'b'], ['b', 'c']]);
});

test('T05: 시작과 끝이 같은 일정이 섞이면 RangeError', () => {
  assert.throws(() => findConflicts([ev('a', 540, 600), ev('z', 610, 610)]), RangeError);
});
