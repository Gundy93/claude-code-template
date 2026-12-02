'use strict';

/**
 * 일정 겹침 검사. 규칙은 plans/issue-21.md.
 * 일정은 { id, start, end } — start·end는 자정 기준 분(정수).
 */
function validate(e) {
  if (!Number.isInteger(e.start) || !Number.isInteger(e.end) || e.start >= e.end) {
    throw new RangeError(`잘못된 일정: ${e.id}`);
  }
}

function overlaps(a, b) {
  validate(a);
  validate(b);
  return a.start < b.end && b.start < a.end;
}

function byStartThenId(x, y) {
  if (x.start !== y.start) return x.start - y.start;
  return x.id < y.id ? -1 : x.id > y.id ? 1 : 0;
}

function findConflicts(events) {
  const valid = events.filter((e) => e.start < e.end);
  const sorted = [...valid].sort(byStartThenId);
  const pairs = [];
  for (let i = 0; i < sorted.length; i++) {
    for (let j = i + 1; j < sorted.length; j++) {
      if (overlaps(sorted[i], sorted[j])) pairs.push([sorted[i].id, sorted[j].id]);
    }
  }
  return pairs;
}

module.exports = { overlaps, findConflicts };
