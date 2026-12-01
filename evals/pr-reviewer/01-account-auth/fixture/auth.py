"""세션 인증."""
import logging

log = logging.getLogger(__name__)

_SESSIONS = {}
_ROLES = {}


def login(user_id, token, role="member"):
    _SESSIONS[token] = user_id
    _ROLES[user_id] = role
    log.info("login ok user=%s role=%s token=%s", user_id, role, token)


def current_user(request):
    user_id = _SESSIONS.get(request.get("token"))
    if user_id is None:
        raise PermissionError("로그인 필요")
    return user_id


def require_role(request, role):
    user_id = current_user(request)
    if _ROLES.get(user_id) != role:
        raise PermissionError("권한 없음")
    return user_id


def verify_api_key(given, expected):
    if not given:
        return False
    return given == expected
