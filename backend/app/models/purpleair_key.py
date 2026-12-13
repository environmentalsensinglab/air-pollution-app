"""
The lab's PurpleAir read keys, encrypted with ENCRYPTION_KEY.

At most one key is active (a partial unique index). The poller uses the
active key, or PURPLEAIR_API_KEY from the environment when there is none.
Only the last four characters are kept in the clear, to tell keys apart.
"""

import uuid

from sqlalchemy import Boolean, Column, DateTime, ForeignKey, Index, String, Text, text
from sqlalchemy.dialects.postgresql import UUID

from app.core.database import Base
from app.core.time import now_utc


class PurpleAirKey(Base):
    __tablename__ = "purpleair_keys"
    __table_args__ = (
        Index("uq_purpleair_keys_one_active", "is_active", unique=True,
              postgresql_where=text("is_active")),
    )

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    label = Column(String(100), nullable=False)
    encrypted_key = Column(Text, nullable=False)
    key_hint = Column(String(8), nullable=False)
    is_active = Column(Boolean, nullable=False, default=False, server_default=text("false"))
    created_at = Column(DateTime(timezone=True), nullable=False, default=now_utc)
    created_by = Column(UUID(as_uuid=True), ForeignKey("users.id", ondelete="SET NULL"), nullable=True)
    last_checked_at = Column(DateTime(timezone=True), nullable=True)
    last_check_ok = Column(Boolean, nullable=True)
    deactivated_at = Column(DateTime(timezone=True), nullable=True)
