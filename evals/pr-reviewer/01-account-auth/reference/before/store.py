"""메모리 사용자 저장소."""
_USERS = {}
_AUDIT = []


def get_user(uid):
    return _USERS[uid]


def all_users():
    return list(_USERS.values())


def set_active(uid, active):
    _USERS[uid]["active"] = active


def delete_user(uid):
    del _USERS[uid]


def audit(action, by, target):
    _AUDIT.append({"action": action, "by": by, "target": target})
