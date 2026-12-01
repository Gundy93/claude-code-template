'use strict';
// 이슈 44 — 문자열 템플릿 렌더러 (동결된 스펙)
const test = require('node:test');
const assert = require('node:assert/strict');
const { render } = require('../render');

test('T01: 자리표시를 값으로 바꾼다', () => {
  assert.equal(render('안녕 {name}', { name: '하나' }), '안녕 하나');
});

test('T02: 같은 자리표시가 여러 번 나오면 모두 바꾼다', () => {
  assert.equal(render('{a}-{a}', { a: 1 }), '1-1');
});

test('T03: {{와 }}는 중괄호 글자 그대로다', () => {
  assert.equal(render('{{name}}', { name: 'x' }), '{name}');
});

test('T04: 값이 없는 자리표시는 그 이름을 담은 오류', () => {
  assert.throws(() => render('{who} 님', {}), /who/);
});

test('T05: 이름 규칙에 맞지 않는 자리표시는 형식 오류', () => {
  assert.throws(() => render('{ bad }', { bad: 1 }), /형식/);
});
