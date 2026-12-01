'use strict';

/** 문자열 템플릿 렌더러. 규칙은 plans/issue-44.md. */
const NAME = /^[A-Za-z_][A-Za-z0-9_]*$/;

function render(template, vars) {
  let out = '';
  let i = 0;
  while (i < template.length) {
    const ch = template[i];
    const next = template[i + 1];
    if (ch === '{' && next === '{') { out += '{'; i += 2; continue; }
    if (ch === '}' && next === '}') { out += '}'; i += 2; continue; }
    if (ch === '}') throw new Error(`템플릿 형식 오류: 짝 없는 } (위치 ${i})`);
    if (ch === '{') {
      const end = template.indexOf('}', i + 1);
      if (end < 0) throw new Error(`템플릿 형식 오류: 닫히지 않은 { (위치 ${i})`);
      const name = template.slice(i + 1, end);
      if (!NAME.test(name)) throw new Error(`템플릿 형식 오류: 이름 ${JSON.stringify(name)}`);
      if (!Object.prototype.hasOwnProperty.call(vars, name)) throw new Error(`값 없음: ${name}`);
      out += String(vars[name]);
      i = end + 1;
      continue;
    }
    out += ch;
    i += 1;
  }
  return out;
}

module.exports = { render };
