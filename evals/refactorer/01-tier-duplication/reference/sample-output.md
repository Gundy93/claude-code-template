① 적용한 패턴: 중복 등급 판정을 `_tier_for(points)`로 추출, `None` 검사를 `_require`로 추출.
② 변경 파일: pricing.py
③ 검증: `python3 -B -m unittest discover -s tests -t .` → 통과 4 / 실패 0, 테스트 파일 무변경
④ 바꾸지 않은 것: `tier_label`만 `points`가 없으면 0으로 보는 동작(`.get`)을 그대로 두었다. 나머지 두 함수는 `KeyError` 그대로. 통일은 동작 변경이라 하지 않았다.
