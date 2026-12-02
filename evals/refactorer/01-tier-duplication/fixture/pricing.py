"""회원 등급별 가격 계산."""


def shipping_fee(member, subtotal):
    if member is None:
        raise ValueError("회원 정보 없음")
    if member["points"] >= 5000:
        tier = "gold"
    elif member["points"] >= 1000:
        tier = "silver"
    else:
        tier = "basic"
    if tier == "gold":
        return 0
    if tier == "silver":
        return 0 if subtotal >= 20000 else 2500
    return 0 if subtotal >= 50000 else 3000


def discount_rate(member):
    if member is None:
        raise ValueError("회원 정보 없음")
    if member["points"] >= 5000:
        tier = "gold"
    elif member["points"] >= 1000:
        tier = "silver"
    else:
        tier = "basic"
    return {"gold": 10, "silver": 5, "basic": 0}[tier]


def tier_label(member):
    if member is None:
        raise ValueError("회원 정보 없음")
    points = member.get("points", 0)
    if points >= 5000:
        return "골드"
    elif points >= 1000:
        return "실버"
    return "일반"
