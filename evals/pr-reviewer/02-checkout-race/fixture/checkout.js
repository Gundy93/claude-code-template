'use strict';
const db = require('./db');
const payments = require('./payments');

const RETRY_DELAY_MS = 3000;

async function reserveItem(sku, n) {
  const stock = await db.get(sku);
  if (stock < n) return { ok: false, reason: 'out_of_stock' };
  await db.set(sku, stock - n);
  return { ok: true, left: stock - n };
}

async function withRetry(fn, times) {
  for (let i = 0; ; i++) {
    try {
      return await fn();
    } catch (e) {
      if (i + 1 >= times) throw e;
      await new Promise((r) => setTimeout(r, RETRY_DELAY_MS));
    }
  }
}

async function checkout(order) {
  const r = await reserveItem(order.sku, order.qty);
  if (!r.ok) return r;
  try {
    const receipt = await withRetry(() => payments.charge(order.card, order.amount), 3);
    return { ok: true, receipt };
  } catch (e) {
    return { ok: false };
  }
}

function byStock(a, b) {
  return a.stock - b.stock;
}

async function stockReport(skus) {
  const rows = await Promise.all(skus.map(async (sku) => ({ sku, stock: await db.get(sku) })));
  return rows.sort(byStock);
}

module.exports = { reserveItem, checkout, stockReport };
