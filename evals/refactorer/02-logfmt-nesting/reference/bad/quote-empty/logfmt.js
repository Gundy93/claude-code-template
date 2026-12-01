'use strict';

// 로그 한 줄을 key=value 꼴로 쓴다.
function quote(value) {
  const s = String(value);
  if (s === '' || s.includes(' ') || s.includes('"')) return `"${s.split('"').join('\\"')}"`;
  return s;
}

function formatEntry(entry) {
  if (!entry) throw new TypeError('entry가 없다');
  const parts = [`level=${entry.level || 'info'}`];
  if (entry.msg !== undefined) parts.push(`msg=${quote(entry.msg)}`);
  const fields = entry.fields || {};
  for (const key of Object.keys(fields).sort()) {
    const v = fields[key];
    if (v === undefined) continue;
    parts.push(v === null ? `${key}=null` : `${key}=${quote(v)}`);
  }
  return parts.join(' ');
}

module.exports = { formatEntry };
