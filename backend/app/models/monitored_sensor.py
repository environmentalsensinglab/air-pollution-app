"""
MonitoredSensor Model - Tracks Which Sensors We're Actively Polling

🎯 WHAT THIS IS:

NOT a sensor itself. Rather, a tracker that says:
"We are actively monitoring sensor #72171 (Downtown LA)"

Separate from the Sensor model which represents static sensor metadata.

🎯 WHY SEPARATE MODELS:

Sensor table:
  - All sensors in PurpleAir (millions exist worldwide)
  - Stores: name, location, provider_sensor_id
  - Mostly static data, updated infrequently
  - One record per unique sensor
  
MonitoredSensor table:
  - ONLY the sensors we're polling right now
  - Stores: sensor_index, polling status, error tracking
  - Dynamic - adds/removes as we enable/disable monitoring
  - One record per sensor we care about

🎯 HOW IT WORKS:

1. Developer edits config.py with sensor indices
2. App startup creates MonitoredSensor records for each
3. Celery polling task reads MonitoredSensor table
4. Polls only active=True sensors
5. Admin can add/remove without restarting

🎯 TRANSPARENCY NOTES:

sensor_index = the PurpleAir identifier (never changes)
is_active = can disable monitoring without deleting record
last_polled_at = debug visibility - when did we last succeed?
last_error = troubleshooting - why did it fail?

This design allows researchers to:
- Toggle sensors on/off (is_active flag)
- See monitoring history (created_at, last_polled_at)
- Understand failures (last_error for debugging)
"""

import uuid
from datetime import datetime
from sqlalchemy import Boolean, Column, DateTime, Integer, String
from sqlalchemy.dialects.postgresql import UUID

from app.core.database import Base


class MonitoredSensor(Base):
    """
    Represents a sensor we are actively monitoring via PurpleAir API.
    
    FIELDS EXPLAINED:
    
    id: UUID
        - Unique internal identifier (not used in API calls)
        - Generated automatically
        - Used for database relationships
        
    sensor_index: Integer
        - PurpleAir's sensor ID (from map.purpleair.com)
        - Unique across all PurpleAir sensors worldwide
        - Used in API calls: GET /v1/sensors/{sensor_index}
        - Cannot be changed after creation
        
    name: String
        - Human-readable label for UI/reports
        - Examples: "Downtown LA", "Research Site #1"
        - Stored for convenience (not sent to API)
        
    created_at: DateTime
        - When did we START monitoring this sensor?
        - Set once, never changes
        - Useful for audit trail
        
    last_polled_at: DateTime (nullable)
        - When did we last SUCCESSFULLY fetch data from API?
        - Null = never successfully polled yet
        - Updated after each successful poll
        - Useful for: "Is this sensor working?" status page
        
    is_active: Boolean
        - False = skip this sensor during polling
        - True = include in next polling cycle
        - Allows toggling without deleting records
        - Useful for: seasonal monitoring (on/off winter)
        
    last_error: String (nullable)
        - Error message from last failed API call
        - Null = no recent errors
        - Examples: "Connection timeout", "404 Not Found"
        - Helps debugging: "Why isn't sensor X getting data?"
        
    last_error_at: DateTime (nullable)
        - When did the last error occur?
        - Helps distinguish: old error vs ongoing problem
    """

    __tablename__ = "monitored_sensors"

    # === Primary Key ===
    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)

    # === PurpleAir Identifier (unique, immutable) ===
    sensor_index = Column(
        Integer,
        nullable=False,
        unique=True,  # Can't monitor same sensor twice
        index=True,  # Fast lookups by sensor_index
    )

    # === Human-Readable Name ===
    name = Column(
        String,
        nullable=False,
        index=True,  # Useful for searching by name
    )

    # === Audit Trail ===
    created_at = Column(
        DateTime(timezone=True),
        nullable=False,
        default=datetime.utcnow,  # Automatic timestamp
    )

    # === Polling Status ===
    last_polled_at = Column(
        DateTime(timezone=True),
        nullable=True,  # Null if never polled yet
        index=True,  # Useful query: "which sensors haven't polled recently?"
    )

    # === Control Flag ===
    is_active = Column(
        Boolean,
        default=True,
        nullable=False,
        index=True,  # Polling task filters on this: WHERE is_active = true
    )

    # === Error Tracking ===
    last_error = Column(
        String,
        nullable=True,  # Null = no errors
    )

    last_error_at = Column(
        DateTime(timezone=True),
        nullable=True,  # Null if never errored
    )

    def __repr__(self) -> str:
        """Debug representation"""
        status = "✓" if self.is_active else "✗"
        return (
            f"MonitoredSensor({status} {self.name} "
            f"[{self.sensor_index}] "
            f"polled={self.last_polled_at})"
        )
