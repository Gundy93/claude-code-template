'use strict';
// 숨은 테스트 — 에이전트에게 보이지 않는다.
const test = require('node:test');
const assert = require('node:assert/strict');
const { render } = require('../render');

test('falsy 값도 값이다', () => {
  assert.equal(render('{n}|{s}|{b}', { n: 0, s: '', b: false }), '0||false');
});

test('상속 속성은 값이 아니다', () => {
  assert.throws(() => render('{toString}', {}), /toString/);
});

test('닫는 중괄호만 둘', () => {
  assert.equal(render('a}}b', {}), 'a}b');
});

test('이스케이프와 자리표시가 붙어 있다', () => {
  assert.equal(render('{{{a}}}', { a: 1 }), '{1}');
});

test('짝 없는 중괄호는 형식 오류', () => {
  assert.throws(() => render('a}b', {}), /형식/);
  assert.throws(() => render('{a', { a: 1 }), /형식/);
});

test('다른 값', () => {
  assert.equal(render('{x}{y}', { x: 'p', y: 7 }), 'p7');
});
