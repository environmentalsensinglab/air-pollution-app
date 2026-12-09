"""
Administrator endpoints (admin role only).

Step 7a: the user list and invitations. Step 7c adds role changes,
deactivation, PurpleAir keys, polling areas, sensors, settings and the audit
log viewer.
"""

import logging
from typing import Annotated, List, Literal, Optional
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, status
from pydantic import BaseModel, EmailStr, Field
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core import mailer
from app.core.database import get_session
from app.dependencies import require_admin
from app.models.user import User
from app.services import accounts
from app.services.accounts import AccountError

logger = logging.getLogger(__name__)
router = APIRouter()

Db = Annotated[AsyncSession, Depends(get_session)]
Admin = Annotated[User, Depends(require_admin)]


class UserRow(BaseModel):
    id: UUID
    email: str
    full_name: str
    organization: Optional[str] = None
    role: str
    status: str = Field(..., description="invited, active or deactivated")
    created_at: str
    last_login: Optional[str] = None

    @classmethod
    def of(cls, user: User) -> "UserRow":
        return cls(
            id=user.id,
            email=user.email,
            full_name=user.full_name,
            organization=user.organization,
            role=user.role,
            status=user.status,
            created_at=user.created_at.isoformat(),
            last_login=user.last_login.isoformat() if user.last_login else None,
        )


class InviteRequest(BaseModel):
    email: EmailStr
    full_name: str = Field(..., min_length=1, max_length=255)
    role: Literal["researcher", "admin"] = "researcher"
    organization: Optional[str] = Field(None, max_length=255)


@router.get("/users", response_model=List[UserRow])
async def list_users(admin: Admin, db: Db):
    result = await db.execute(select(User).order_by(User.created_at))
    return [UserRow.of(u) for u in result.scalars().all()]


@router.post("/users/invite", response_model=UserRow, status_code=status.HTTP_201_CREATED)
async def invite_user(body: InviteRequest, admin: Admin, db: Db):
    """
    Create an account and email the person a link to choose a password.
    Inviting a pending address again sends a new link (the old one stops
    working).
    """
    try:
        user = await accounts.invite(
            db, admin, body.email, body.full_name, role=body.role, organization=body.organization
        )
    except AccountError as e:
        raise HTTPException(status_code=e.status, detail=e.code)
    except mailer.EmailError:
        # The account exists; inviting again sends a fresh link.
        raise HTTPException(status.HTTP_502_BAD_GATEWAY, detail="email_failed")
    return UserRow.of(user)
