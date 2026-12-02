"""서비스 설정."""
import os

DEFAULT_TIMEOUT_S = 30
MAX_RETRIES = 2
BASE_URL = os.environ.get("SERVICE_BASE_URL", "http://localhost:8080")


def request_timeout():
    """요청 타임아웃(초). 환경 변수 REQUEST_TIMEOUT이 있으면 그 값을 쓴다."""
    raw = os.environ.get("REQUEST_TIMEOUT")
    return int(raw) if raw else DEFAULT_TIMEOUT_S
