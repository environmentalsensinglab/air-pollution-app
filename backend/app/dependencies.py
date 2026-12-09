from dataclasses import dataclass
from typing import Annotated, Set
from uuid import UUID

from fastapi import Depends, HTTPException, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.database import get_session
from app.core.security import SecurityService
from app.models.user import User, UserSession
from app.repositories.reading import ReadingRepository
from app.repositories.sensor import SensorRepository


def get_sensor_repository(
    session: Annotated[AsyncSession, Depends(get_session)]
) -> SensorRepository:
    """
    Dependency that provides an instance of SensorRepository.
    """
    return SensorRepository(session)


def get_reading_repository(
    session: Annotated[AsyncSession, Depends(get_session)]
) -> ReadingRepository:
    """
    Dependency that provides an instance of ReadingRepository.
    """
    return ReadingRepository(session)


async def get_visible_sensor_ids(
    repo: Annotated[SensorRepository, Depends(get_sensor_repository)]
) -> Set[UUID]:
    """
    Dependency: ids of the sensors the public may see (not hidden, inside an
    active polling box). Tests override it instead of needing a database.
    """
    return await repo.visible_ids()


# ---------------------------------------------------------------- accounts

_bearer = HTTPBearer(auto_error=False)


@dataclass
class Login:
    """The logged-in user and the session their token belongs to."""
    user: User
    session: UserSession


def _unauthorized() -> HTTPException:
    return HTTPException(
        status_code=status.HTTP_401_UNAUTHORIZED,
        detail="Not logged in, or the login has expired",
        headers={"WWW-Authenticate": "Bearer"},
    )


async def get_login(
    credentials: Annotated[HTTPAuthorizationCredentials | None, Depends(_bearer)],
    session: Annotated[AsyncSession, Depends(get_session)],
) -> Login:
    if credentials is None or credentials.scheme.lower() != "bearer":
        raise _unauthorized()
    resolved = await SecurityService(session).resolve_token(credentials.credentials)
    if resolved is None:
        raise _unauthorized()
    return Login(*resolved)


async def get_current_user(login: Annotated[Login, Depends(get_login)]) -> User:
    return login.user


def require_role(*roles: str):
    """
    Dependency: the logged-in user, if their role (read from the database on
    this request) is one of [roles]; otherwise 403. A user who must change
    their password can do nothing else first.
    """
    async def check(login: Annotated[Login, Depends(get_login)]) -> User:
        if login.user.must_change_password:
            raise HTTPException(status.HTTP_403_FORBIDDEN, detail="password_change_required")
        if login.user.role not in roles:
            raise HTTPException(status.HTTP_403_FORBIDDEN, detail="Not allowed for your role")
        return login.user
    return check


# Admins can do everything researchers can.
require_researcher = require_role("researcher", "admin")
require_admin = require_role("admin")
