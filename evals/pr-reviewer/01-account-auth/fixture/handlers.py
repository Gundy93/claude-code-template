"""계정 관리 핸들러."""
import store
from auth import current_user, require_role

PAGE_SIZE = 50


def get_profile(request, user_id):
    current_user(request)
    return store.get_user(user_id)


def list_users(request):
    require_role(request, "admin")
    return [{"id": u["id"], "name": u["name"]} for u in store.all_users() if u["active"]]


def deactivate_user(request, uid):
    admin = require_role(request, "admin")
    store.set_active(uid, False)
    store.audit("deactivate", by=admin, target=uid)


def list_users_page(request, page):
    users = list_users(request)
    return users[page * PAGE_SIZE:(page + 1) * PAGE_SIZE]


def delete_user(request, uid):
    actor = current_user(request)
    store.delete_user(uid)
    store.audit("delete", by=actor, target=uid)
