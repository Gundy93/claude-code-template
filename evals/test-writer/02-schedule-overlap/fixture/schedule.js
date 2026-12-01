'use strict';

/**
 * 일정 겹침 검사. 규칙은 plans/issue-21.md.
 * 일정은 { id, start, end } — start·end는 자정 기준 분(정수).
 */
function overlaps(a, b) {
  throw new Error('미구현');
}

function findConflicts(events) {
  throw new Error('미구현');
}

module.exports = { overlaps, findConflicts };
