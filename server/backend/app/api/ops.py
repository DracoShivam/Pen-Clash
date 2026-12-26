"""Health and metrics. /metrics is for the private network only."""

from fastapi import APIRouter
from fastapi.responses import PlainTextResponse
from sqlalchemy import text

from app.deps import ContainerDep
from app.errors import ApiError

router = APIRouter(tags=["ops"])


@router.get("/healthz")
def healthz() -> dict[str, str]:
    """The process is alive. Failing this should restart the container."""
    return {"status": "ok"}


@router.get("/readyz")
def readyz(container: ContainerDep) -> dict[str, str]:
    """The process can serve traffic. Failing this should only stop routing to it."""
    try:
        with container.sessions() as db:
            db.execute(text("SELECT 1"))
    except Exception as error:
        raise ApiError(503, "database_unavailable", "The database is not reachable") from error
    return {"status": "ready", "catalog_version": container.catalog.version}


@router.get("/metrics")
def metrics(container: ContainerDep) -> PlainTextResponse:
    return PlainTextResponse(container.metrics.render(), media_type="text/plain; version=0.0.4")
