'use strict';
const db = require('./db');
const payments = require('./payments');

async function reserveItem(sku, n) {
  return db.withLock(sku, async () => {
    const stock = await db.get(sku);
    if (stock < n) return { ok: false, reason: 'out_of_stock' };
    await db.set(sku, stock - n);
    return { ok: true, left: stock - n };
  });
}

async function checkout(order) {
  const r = await reserveItem(order.sku, order.qty);
  if (!r.ok) return r;
  const receipt = await payments.charge(order.card, order.amount, { idempotencyKey: order.id });
  return { ok: true, receipt };
}

async function stockReport(skus) {
  const rows = [];
  for (const sku of skus) {
    rows.push({ sku, stock: await db.get(sku) });
  }
  return rows.sort((a, b) => a.stock - b.stock);
}

module.exports = { reserveItem, checkout, stockReport };
