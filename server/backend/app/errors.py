"""The one error type services raise, and the envelope every failure is sent in."""

from __future__ import annotations


class ApiError(Exception):
    """An expected failure. `code` is a stable machine-readable string clients switch on."""

    def __init__(
        self, status: int, code: str, message: str, headers: dict[str, str] | None = None
    ) -> None:
        super().__init__(message)
        self.status = status
        self.code = code
        self.message = message
        self.headers = headers or {}


def envelope(code: str, message: str) -> dict[str, dict[str, str]]:
    return {"error": {"code": code, "message": message}}
