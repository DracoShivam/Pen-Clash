"""/v1/auth: guest login, token rotation, account-linking placeholders."""

from fastapi import APIRouter

from app.deps import ClientNetwork, ContainerDep, PlayerDep, SessionDep
from app.errors import ApiError
from app.schemas import GuestLoginRequest, LinkRequest, RefreshRequest, TokenResponse
from app.services import auth

router = APIRouter(prefix="/v1/auth", tags=["auth"])


@router.post("/guest")
def login_guest(
    body: GuestLoginRequest, network: ClientNetwork, container: ContainerDep, db: SessionDep
) -> TokenResponse:
    """Logs in with this install's random device id, creating the account the first time."""
    response = auth.login_guest(
        db, container.settings, body.device_id, lambda: container.check_signup_limit(network)
    )
    container.metrics.inc("penfight_logins_total", new=response.is_new_player)
    return response


@router.post("/refresh")
def refresh(body: RefreshRequest, container: ContainerDep, db: SessionDep) -> TokenResponse:
    """Swaps a refresh token for a new pair. Each refresh token works once; using an
    old one again revokes the whole session."""
    return auth.refresh(db, container.settings, body.refresh_token)


@router.post("/logout", status_code=204)
def logout(body: RefreshRequest, db: SessionDep) -> None:
    """Revokes the session the refresh token belongs to."""
    auth.logout(db, body.refresh_token)


@router.post("/link/google", status_code=501)
def link_google(_body: LinkRequest, _player: PlayerDep) -> None:
    """NOT IMPLEMENTED. Contract: `id_token` is a Google Sign-In ID token. The server
    verifies it against Google's JWKS (aud = our client id), then stores `sub` for this
    player. 200 = linked; 409 `identity_in_use` = already linked to another account."""
    raise _linking_not_implemented()


@router.post("/link/apple", status_code=501)
def link_apple(_body: LinkRequest, _player: PlayerDep) -> None:
    """NOT IMPLEMENTED. Contract: `id_token` is a Sign in with Apple identity token,
    verified against Apple's JWKS (aud = bundle id); otherwise the same as Google."""
    raise _linking_not_implemented()


def _linking_not_implemented() -> ApiError:
    return ApiError(501, "not_implemented", "Account linking is not available yet")
