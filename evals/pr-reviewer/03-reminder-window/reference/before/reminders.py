"""일정 알림 대상 고르기."""
from datetime import datetime, timedelta, timezone


def due_reminders(events, now, lead_minutes=30):
    """now부터 lead_minutes 안에 시작하는 일정의 알림을 만든다. 이미 시작한 일정은 뺀다."""
    out = []
    for ev in events:
        start = ev["start"]
        if now <= start <= now + timedelta(minutes=lead_minutes):
            out.append({"id": ev["id"], "at": start})
    return out


def parse_events(rows):
    events = []
    for row in rows:
        events.append({"id": row["id"], "start": datetime.fromisoformat(row["start"])})
    return events
