"""/admin: operator endpoints. Keep them off the public load balancer."""

from fastapi import APIRouter, Depends

from app.deps import SessionDep, require_admin
from app.models import RemoteConfigVersion
from app.observability import log_event
from app.schemas import RemoteConfigAdminResponse, RemoteConfigUpdate
from app.services import remote_config

router = APIRouter(prefix="/admin", tags=["admin"], dependencies=[Depends(require_admin)])


@router.get("/config")
def get_remote_config(db: SessionDep) -> RemoteConfigAdminResponse:
    return _response(remote_config.latest(db))


@router.put("/config")
def put_remote_config(body: RemoteConfigUpdate, db: SessionDep) -> RemoteConfigAdminResponse:
    """Replaces the whole config with a new version. Old versions stay in the table."""
    row = remote_config.save(db, body)
    log_event("remote_config_changed", version=row.version, note=row.note)
    return _response(row)


def _response(row: RemoteConfigVersion) -> RemoteConfigAdminResponse:
    return RemoteConfigAdminResponse(
        version=row.version, overrides=row.overrides, experiments=row.experiments, note=row.note
    )
