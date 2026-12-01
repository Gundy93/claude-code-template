'use strict';

// 로그 한 줄을 key=value 꼴로 쓴다.
function formatEntry(entry) {
  var out = '';
  if (entry) {
    if (entry.level) {
      out = out + 'level=' + entry.level;
    } else {
      out = out + 'level=info';
    }
    if (entry.msg !== undefined) {
      if (String(entry.msg).indexOf(' ') >= 0 || String(entry.msg).indexOf('"') >= 0) {
        out = out + ' msg="' + String(entry.msg).split('"').join('\\"') + '"';
      } else {
        out = out + ' msg=' + String(entry.msg);
      }
    }
    var keys = Object.keys(entry.fields || {}).sort();
    for (var i = 0; i < keys.length; i++) {
      var v = entry.fields[keys[i]];
      if (v === undefined) {
        continue;
      }
      if (v === null) {
        out = out + ' ' + keys[i] + '=null';
      } else {
        if (String(v).indexOf(' ') >= 0 || String(v).indexOf('"') >= 0) {
          out = out + ' ' + keys[i] + '="' + String(v).split('"').join('\\"') + '"';
        } else {
          out = out + ' ' + keys[i] + '=' + String(v);
        }
      }
    }
  } else {
    throw new TypeError('entry가 없다');
  }
  return out;
}

module.exports = { formatEntry };
