"""접근 토큰 만료 판정. 규칙은 plans/issue-52.md."""
from dataclasses import dataclass


@dataclass(frozen=True)
class Token:
    id: str
    expires_at: int  # 유닉스 시각(초)


def is_expired(token, now):
    raise NotImplementedError("미구현")


def valid_tokens(tokens, now):
    raise NotImplementedError("미구현")
