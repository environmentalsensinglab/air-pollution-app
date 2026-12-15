"""Public list of the polling boxes (the areas the app monitors)."""

from typing import Annotated, List

from fastapi import APIRouter, Depends, Request
from pydantic import BaseModel
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.database import get_session
from app.core.http_cache import encode, json_response
from app.models.polling import PollingBox

router = APIRouter()


class BoxPublic(BaseModel):
    id: str
    name: str
    north: float
    south: float
    east: float
    west: float


@router.get("/", response_model=List[BoxPublic])
async def list_boxes(request: Request, session: Annotated[AsyncSession, Depends(get_session)]):
    """Active polling boxes, in display order. No poll status or errors here:
    that detail is admin-only. Carries an ETag: an unchanged list is a 304."""
    rows = (await session.execute(
        select(PollingBox)
        .where(PollingBox.is_active.is_(True))
        .order_by(PollingBox.sort_order, PollingBox.name)
    )).scalars().all()
    return json_response(request, encode([
        BoxPublic(id=str(b.id), name=b.name, north=b.north, south=b.south, east=b.east, west=b.west).model_dump()
        for b in rows
    ]))
