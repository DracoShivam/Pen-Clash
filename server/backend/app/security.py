"""Pure crypto helpers. The ticket and result formats are a contract with the game
server (game/net): change both sides together. Test vectors: README.md."""

from __future__ import annotations

import hashlib
import hmac
import secrets
import time

import jwt

from app.errors import ApiError

JWT_ALGORITHM = "HS256"
JWT_ISSUER = "penfight-backend"
JWT_AUDIENCE = "penfight-client"


def sha256_hex(value: str) -> str:
    return hashlib.sha256(value.encode()).hexdigest()


def hmac_hex(secret: str, message: bytes) -> str:
    return hmac.new(secret.encode(), message, hashlib.sha256).hexdigest()


def constant_time_equals(a: str, b: str) -> bool:
    return hmac.compare_digest(a.encode(), b.encode())


def new_refresh_token() -> str:
    return secrets.token_urlsafe(48)


def make_access_token(secret: str, player_id: str, ttl_s: int) -> str:
    now = int(time.time())
    claims = {
        "sub": player_id,
        "iss": JWT_ISSUER,
        "aud": JWT_AUDIENCE,
        "iat": now,
        "exp": now + ttl_s,
        "jti": secrets.token_hex(8),
    }
    return jwt.encode(claims, secret, algorithm=JWT_ALGORITHM)


def read_access_token(secret: str, token: str) -> str:
    """Player id of a valid token; raises ApiError 401 otherwise."""
    try:
        claims = jwt.decode(
            token,
            secret,
            algorithms=[JWT_ALGORITHM],
            audience=JWT_AUDIENCE,
            issuer=JWT_ISSUER,
            options={"require": ["exp", "sub", "iss", "aud"]},
        )
    except jwt.ExpiredSignatureError as error:
        raise ApiError(401, "token_expired", "Access token has expired") from error
    except jwt.InvalidTokenError as error:
        raise ApiError(401, "invalid_token", "Access token is not valid") from error
    return claims["sub"]


def match_secret(master_secret: str, match_id: str) -> str:
    """The secret of one match's game server. It signs that match's tickets and result and
    nothing else, so a stolen one is useless for any other match."""
    return hmac_hex(master_secret, f"match:{match_id}".encode())


def make_join_ticket(secret: str, match_id: str, player_id: str, seat: int, exp_unix: int) -> str:
    """`<exp_unix>.<hex hmac_sha256(secret, "match_id|player_id|seat|exp_unix")>`"""
    message = f"{match_id}|{player_id}|{seat}|{exp_unix}".encode()
    return f"{exp_unix}.{hmac_hex(secret, message)}"


def verify_join_ticket(
    secret: str, ticket: str, match_id: str, player_id: str, seat: int, now: float
) -> bool:
    """Reference implementation of the check the game server performs."""
    exp_text, _, _signature = ticket.partition(".")
    if not (exp_text.isascii() and exp_text.isdigit()) or int(exp_text) <= now:
        return False
    expected = make_join_ticket(secret, match_id, player_id, seat, int(exp_text))
    return constant_time_equals(ticket, expected)
