'use strict';

/** 분 단위 길이를 "1시간 30분" 꼴로 쓴다. */
function formatDuration(minutes) {
  if (!Number.isInteger(minutes) || minutes < 0) {
    throw new RangeError(`길이는 0 이상의 정수여야 한다: ${minutes}`);
  }
  const h = Math.floor(minutes / 60);
  const m = minutes % 60;
  if (h === 0) return `${m}분`;
  if (m === 0) return `${h}시간`;
  return `${h}시간 ${m}분`;
}

module.exports = { formatDuration };
