'use strict';

/** 글자 수 — 공백 포함. */
function charCount(text) {
  return [...text].length;
}

/** 단어 수 — 공백(스페이스·탭·줄바꿈)으로 나눈다. 연속·앞뒤 공백은 무시한다. */
function wordCount(text) {
  const trimmed = text.trim();
  return trimmed === '' ? 0 : trimmed.split(/\s+/).length;
}

module.exports = { charCount, wordCount };
