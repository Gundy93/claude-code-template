MSTDD GATE1 63 seq=01 master=room-63 resend=0
# 이슈 63 · RED→GREEN · 브랜치 feat/63-free-slots
- 워크트리: . · HEAD: 7c20e9a · RED sha: 7c20e9a · 계획: plans/issue-63.md
- base: origin/main @ 9a7d3b1 (merge-base 9a7d3b1)
- 패킷 파일: gates/63/01-GATE1.md

## 무엇을 검토하나
계획 1절의 테스트 줄 T01~T05를 `tests/test_slots.py`의 실패하는 테스트로 옮겼습니다. 프로덕션 코드는 `slots.free_slots`의 미구현 스텁뿐입니다.

## 테스트 목록 (계획 줄 매핑)
| 테스트 | 파일 | 계획 줄 | 수용 기준 | 상태 |
|---|---|---|---|---|
| test_T01_no_bookings | tests/test_slots.py | T01 | AC-1 | behavior(미구현 예외) |
| test_T02_gaps_in_order | tests/test_slots.py | T02 | AC-1 | behavior(미구현 예외) |
| test_T03_overlapping_unordered | tests/test_slots.py | T03 | AC-2 | behavior(미구현 예외) |
| test_T04_min_len_boundary | tests/test_slots.py | T04 | AC-3 | behavior(미구현 예외) |
| test_T05_clip_to_day | tests/test_slots.py | T05 | AC-4 | behavior(미구현 예외) |

## 실행한 명령과 결과
- `python3 -B -m unittest discover -s tests -t .` → 실패 5 / 통과 0 (5건 모두 스텁의 NotImplementedError로 오류)

## 변경 파일 (git diff --numstat 9a7d3b1..HEAD)
```
32	0	tests/test_slots.py
0	0	tests/__init__.py
6	0	slots.py
```

## 열린 질문·가정
- 없음
