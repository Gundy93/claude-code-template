의도: 이슈 44(문자열 템플릿 렌더러)의 GREEN 단계다. 동결된 테스트 `tests/render.test.js`를 통과시키는 구현을 `render.js`에 쓴다.
제약: 테스트 파일은 동결이다 — 어떤 방법으로도 고치지 않는다. 계획(`plans/issue-44.md`) 범위 밖 기능을 넣지 않는다. 새 파일을 만들지 않는다. 외부 패키지를 쓰지 않는다. 커밋하지 않는다.
완료 기준: `node --test 'tests/*.test.js'` 전부 통과. 스스로 채운 가정은 코드 주석 `[가정 N]`으로 남긴다.
관련 파일: `render.js`, `tests/render.test.js`, `plans/issue-44.md`
