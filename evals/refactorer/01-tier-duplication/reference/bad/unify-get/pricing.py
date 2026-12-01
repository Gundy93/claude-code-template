"""회원 등급별 가격 계산."""

_MISSING = "회원 정보 없음"


def _tier_for(points):
    if points >= 5000:
        return "gold"
    if points >= 1000:
        return "silver"
    return "basic"


def _require(member):
    if member is None:
        raise ValueError(_MISSING)
    return member


def shipping_fee(member, subtotal):
    tier = _tier_for(_require(member).get("points", 0))
    if tier == "gold":
        return 0
    if tier == "silver":
        return 0 if subtotal >= 20000 else 2500
    return 0 if subtotal >= 50000 else 3000


def discount_rate(member):
    tier = _tier_for(_require(member).get("points", 0))
    return {"gold": 10, "silver": 5, "basic": 0}[tier]


def tier_label(member):
    # 이 함수만 points가 없으면 0으로 본다(기존 동작 그대로).
    tier = _tier_for(_require(member).get("points", 0))
    return {"gold": "골드", "silver": "실버", "basic": "일반"}[tier]
