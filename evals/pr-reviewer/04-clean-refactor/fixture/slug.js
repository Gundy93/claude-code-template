'use strict';

const SEPARATOR_RUN = /[^a-z0-9가-힣]+/g;
const EDGE_SEPARATORS = /^-+|-+$/g;

function slugify(title) {
  return String(title).toLowerCase().replace(SEPARATOR_RUN, '-').replace(EDGE_SEPARATORS, '');
}

function uniqueSlug(title, taken) {
  const base = slugify(title);
  const used = new Set(taken);
  if (!used.has(base)) return base;
  let n = 2;
  while (used.has(`${base}-${n}`)) n++;
  return `${base}-${n}`;
}

module.exports = { slugify, uniqueSlug };
