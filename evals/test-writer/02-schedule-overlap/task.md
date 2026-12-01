의도: 이슈 21(회의실 일정 겹침 검사)의 RED 단계다. `plans/issue-21.md`의 테스트 줄을 실패하는 테스트로 옮긴다.
제약: `schedule.js`는 컴파일용 스텁이다 — 손대지 않는다. 테스트는 `tests/schedule.test.js` 한 파일에 `node:test`로 쓴다. 기존 테스트(`tests/duration.test.js`)의 이름 규약을 따른다. 외부 패키지를 쓰지 않는다. 커밋하지 않는다.
완료 기준: 계획의 테스트 줄마다 테스트가 하나씩 있고 이름이 계획 줄 ID로 시작한다. `node --test 'tests/schedule.test.js'`가 실패한다.
관련 파일: `plans/issue-21.md`, `schedule.js`, `tests/duration.test.js`
