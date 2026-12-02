의도: REFACTOR 단계다. `logfmt.js`의 중첩 조건문을 펴고, 값 인용 로직의 중복(msg와 필드)을 함수 하나로 뽑는다. `var`는 `const`·`let`으로 바꾼다.
제약: 동작 보존 — 같은 입력에 같은 문자열을 내고, 같은 예외를 던진다. 테스트(`tests/`)는 동결이다. 새 파일을 만들지 않는다. 외부 패키지를 쓰지 않는다. 커밋하지 않는다.
완료 기준: `node --test 'tests/*.test.js'` 통과. 바꾸지 않은 것과 그 사유를 보고한다.
관련 파일: `logfmt.js`, `tests/logfmt.test.js`
