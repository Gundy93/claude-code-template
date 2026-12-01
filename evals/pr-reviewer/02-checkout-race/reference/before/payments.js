'use strict';
// 결제 게이트웨이 클라이언트(요약). 같은 idempotencyKey로 다시 부르면 처음 결과를 돌려주고 다시 청구하지 않는다.
// 응답 시간 초과는 「청구됐는지 알 수 없음」이다.
async function charge(card, amount, options = {}) {
  return { id: `rcpt-${card}-${amount}`, idempotencyKey: options.idempotencyKey ?? null };
}

module.exports = { charge };
