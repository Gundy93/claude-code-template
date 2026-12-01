'use strict';
// 숨은 특성 테스트 — 리팩토링 전 동작을 그대로 고정한다.
const test = require('node:test');
const assert = require('node:assert/strict');
const { formatEntry } = require('../logfmt');

test('빈 level은 info', () => {
  assert.equal(formatEntry({ level: '', msg: 'a' }), 'level=info msg=a');
});

test('빈 문자열 값은 따옴표 없이', () => {
  assert.equal(formatEntry({ msg: '' }), 'level=info msg=');
  assert.equal(formatEntry({ fields: { k: '' } }), 'level=info k=');
});

test('따옴표 이스케이프', () => {
  assert.equal(formatEntry({ msg: 'say "hi"' }), 'level=info msg="say \\"hi\\""');
  assert.equal(formatEntry({ fields: { q: 'a"b' } }), 'level=info q="a\\"b"');
});

test('undefined 필드는 빠지고 null은 null', () => {
  assert.equal(formatEntry({ fields: { a: undefined, b: null, c: 0 } }), 'level=info b=null c=0');
});

test('msg가 없으면 msg 키도 없다', () => {
  assert.equal(formatEntry({ level: 'debug' }), 'level=debug');
});

test('msg가 null이면 문자열 null', () => {
  assert.equal(formatEntry({ msg: null }), 'level=info msg=null');
});

test('entry가 빈 문자열·0이어도 TypeError', () => {
  assert.throws(() => formatEntry(''), TypeError);
  assert.throws(() => formatEntry(0), TypeError);
});
