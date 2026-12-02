"""일정 알림 대상 고르기."""
from datetime import datetime, timedelta


def due_reminders(events, now, lead_minutes=30, skip=[]):
    """now부터 lead_minutes 안에 시작하는 일정의 알림을 만든다. 이미 시작한 일정은 뺀다."""
    window_end = now + timedelta(minutes=lead_minutes)
    out = []
    for ev in events:
        if ev["id"] in skip:
            continue
        start = ev["start"]
        if now <= start < window_end:
            out.append({"id": ev["id"], "at": start})
            skip.append(ev["id"])
    return out


def parse_events(rows):
    events = []
    for row in rows:
        try:
            events.append({"id": row["id"], "start": datetime.fromisoformat(row["start"])})
        except (KeyError, ValueError):
            continue
    return events


def format_reminder(reminder):
    return f"{reminder['at']:%H:%M} 일정 알림 ({reminder['id']})"
