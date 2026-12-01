'use strict';
// 로그 포맷 (동결)
const test = require('node:test');
const assert = require('node:assert/strict');
const { formatEntry } = require('../logfmt');

test('기본 줄', () => {
  assert.equal(formatEntry({ level: 'warn', msg: 'disk' }), 'level=warn msg=disk');
});

test('공백이 있는 값은 따옴표로 감싼다', () => {
  assert.equal(formatEntry({ level: 'info', msg: 'two words' }), 'level=info msg="two words"');
});

test('필드는 키 이름 순서', () => {
  assert.equal(formatEntry({ level: 'info', msg: 'x', fields: { b: 2, a: 1 } }), 'level=info msg=x a=1 b=2');
});

test('entry가 없으면 TypeError', () => {
  assert.throws(() => formatEntry(null), TypeError);
});
