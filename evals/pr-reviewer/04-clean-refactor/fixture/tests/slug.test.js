'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { slugify, uniqueSlug } = require('../slug');

test('공백과 기호를 하이픈 하나로', () => {
  assert.equal(slugify('Hello,  World!'), 'hello-world');
});

test('이미 쓰인 슬러그면 번호를 붙인다', () => {
  assert.equal(uniqueSlug('a b', ['a-b', 'a-b-2']), 'a-b-3');
});

test('앞뒤 기호는 지운다 — 연달아 불러도 같다', () => {
  assert.equal(slugify('--회의 메모--'), '회의-메모');
  assert.equal(slugify('--회의 메모--'), '회의-메모');
  assert.equal(slugify('---'), '');
});
