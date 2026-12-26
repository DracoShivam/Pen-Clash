"""/v1/catalog: prices, products and rewards. Public and cacheable."""

from typing import Annotated

from fastapi import APIRouter, Header, Response
from fastapi.responses import JSONResponse

from app.deps import ContainerDep

router = APIRouter(prefix="/v1/catalog", tags=["catalog"])


@router.get("")
def get_catalog(
    container: ContainerDep, if_none_match: Annotated[str | None, Header()] = None
) -> Response:
    """Send the last ETag in If-None-Match to get an empty 304 when nothing changed."""
    etag = f'"{container.catalog.version}"'
    if if_none_match is not None and etag in if_none_match:  # also W/"..." and lists
        return Response(status_code=304, headers={"ETag": etag})
    return JSONResponse(container.catalog.raw, headers={"ETag": etag})


@router.get("/version")
def get_catalog_version(container: ContainerDep) -> dict[str, str]:
    """Cheap check whether the client's bundled catalog matches the server's."""
    return {"version": container.catalog.version}
