"""계정 관리 핸들러."""
import store
from auth import current_user, require_role


def get_profile(request, uid):
    current_user(request)
    return store.get_user(uid)


def list_users(request):
    require_role(request, "admin")
    result = []
    for u in store.all_users():
        if u["active"]:
            result.append({"id": u["id"], "name": u["name"]})
    return result


def deactivate_user(request, uid):
    admin = require_role(request, "admin")
    store.set_active(uid, False)
    store.audit("deactivate", by=admin, target=uid)
