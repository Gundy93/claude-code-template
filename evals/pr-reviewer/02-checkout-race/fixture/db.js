'use strict';
// 재고 저장소 클라이언트(요약). get·set은 각각 원자적이고, withLock은 같은 키의 작업을 직렬화한다.
const data = new Map();
const locks = new Map();

async function get(sku) {
  return data.get(sku) ?? 0;
}

async function set(sku, value) {
  data.set(sku, value);
}

async function withLock(key, fn) {
  const prev = locks.get(key) ?? Promise.resolve();
  let release;
  const mine = new Promise((r) => { release = r; });
  locks.set(key, prev.then(() => mine));
  await prev;
  try {
    return await fn();
  } finally {
    release();
  }
}

module.exports = { get, set, withLock };
