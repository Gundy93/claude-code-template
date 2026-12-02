"""회의실 빈 시간 계산. 규칙은 plans/issue-63.md."""


def free_slots(bookings, day_start, day_end, min_len):
    """bookings: [(start, end)] — 자정 기준 분."""
    clipped = sorted(
        (max(s, day_start), min(e, day_end)) for s, e in bookings if e > day_start and s < day_end
    )
    merged = []
    for s, e in clipped:
        if merged and s <= merged[-1][1]:
            merged[-1][1] = max(merged[-1][1], e)
        else:
            merged.append([s, e])
    gaps, cur = [], day_start
    for s, e in merged:
        if s - cur >= min_len:
            gaps.append((cur, s))
        cur = max(cur, e)
    if day_end - cur >= min_len:
        gaps.append((cur, day_end))
    return gaps
