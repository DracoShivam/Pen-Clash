"""/internal: calls from our own game servers, authenticated by an HMAC signature."""

from typing import Annotated

from fastapi import APIRouter, Depends, Path
from fastapi.exceptions import RequestValidationError
from pydantic import ValidationError
from starlette.concurrency import run_in_threadpool

from app.container import Container
from app.deps import ContainerDep, signed_body
from app.schemas import MatchResultRequest, MatchResultResponse
from app.services import matches

router = APIRouter(prefix="/internal", tags=["internal"])


@router.post(
    "/matches/{match_id}/result",
    openapi_extra={
        "requestBody": {
            "required": True,
            "content": {"application/json": {"schema": MatchResultRequest.model_json_schema()}},
        }
    },
)
async def report_result(
    match_id: Annotated[str, Path(max_length=64)],
    body: Annotated[bytes, Depends(signed_body)],
    container: ContainerDep,
) -> MatchResultResponse:
    """Pays rewards, updates ratings and frees the server. Safe to retry with the same body."""
    try:
        report = MatchResultRequest.model_validate_json(body)
    except ValidationError as error:
        raise RequestValidationError(error.errors()) from error
    return await run_in_threadpool(_apply, container, match_id, report)


def _apply(container: Container, match_id: str, report: MatchResultRequest) -> MatchResultResponse:
    with container.sessions.begin() as db:
        outcome = matches.report_result(db, container.settings, container.catalog, match_id, report)
    # Only after the commit: a failed save must leave the server up to retry.
    container.allocator.release(match_id)
    if not outcome.duplicate:
        container.metrics.inc("penfight_matches_finished_total", forfeit=report.forfeit)
    return outcome
