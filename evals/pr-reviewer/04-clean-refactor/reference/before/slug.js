'use strict';

function slugify(title) {
  var s = String(title).toLowerCase();
  s = s.replace(/[^a-z0-9가-힣]+/g, '-');
  s = s.replace(/^-+/, '');
  s = s.replace(/-+$/, '');
  return s;
}

function uniqueSlug(title, taken) {
  var base = slugify(title);
  if (taken.indexOf(base) === -1) return base;
  var n = 2;
  while (taken.indexOf(base + '-' + n) !== -1) n++;
  return base + '-' + n;
}

module.exports = { slugify, uniqueSlug };
