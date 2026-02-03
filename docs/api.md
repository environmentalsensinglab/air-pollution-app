# API Reference

## Overview

The Air Pollution Monitoring API is a RESTful service built with FastAPI.

- **Base URL**: `http://localhost:8000`
- **API Version**: `v1`
- **Format**: JSON
- **Authentication**: None required (public endpoints)

Interactive documentation: http://localhost:8000/docs

---

## Endpoints

### Health & Status

#### `GET /health`
Basic health check (for load balancers).

**Response:**
```json
{
    "status": "ok",
    "timestamp": "2026-01-27T12:00:00Z"
}
```

---

#### `GET /api/v1/status`
Detailed system status including database and cache health.

**Response (healthy):**
```json
{
    "status": "operational",
    "timestamp": "2026-01-27T12:00:00Z",
    "cache": {
        "health": "healthy",
        "is_available": true,
        "last_successful_connection": "2026-01-27T12:00:00Z",
        "message": "All systems operational"
    },
    "database": {
        "is_connected": true,
        "pool_size": 10,
        "last_error": null
    },
    "overall_health": "healthy",
    "user_message": "All systems operational. Data is up to date."
}
```

**Response (degraded - cache down):**
```json
{
    "status": "degraded",
    "timestamp": "2026-01-27T12:00:00Z",
    "cache": {
        "health": "unavailable",
        "is_available": false,
        "last_error": "Connection refused",
        "available_without_cache": ["Sensor data", "Historical readings", "AQI calculations"],
        "unavailable_without_cache": ["Fast map loading"],
        "message": "Cache service is unavailable. Data is being fetched directly from the database."
    },
    "database": {
        "is_connected": true,
        "pool_size": 10
    },
    "overall_health": "degraded",
    "user_message": "Cache service is temporarily unavailable. All data is still accessible but may load slightly slower."
}
```

---

#### `GET /api/v1/cache/status`
Cache-only status for quick checks.

**Response:**
```json
{
    "health": "healthy",
    "is_available": true,
    "last_successful_connection": "2026-01-27T12:00:00Z",
    "message": "All systems operational"
}
```

---

### Sensors

#### `GET /api/v1/sensors`
List all sensors.

**Response:**
```json
[
    {
        "id": "550e8400-e29b-41d4-a716-446655440000",
        "provider": "PurpleAir",
        "provider_sensor_id": 72171,
        "name": "Downtown LA",
        "lat": 34.0522,
        "lon": -118.2437,
        "is_active": true
    }
]
```

---

#### `GET /api/v1/sensors/{sensor_id}`
Get a single sensor by ID.

**Parameters:**
| Name | Type | Description |
|------|------|-------------|
| `sensor_id` | UUID (path) | Sensor ID |

**Response:**
```json
{
    "id": "550e8400-e29b-41d4-a716-446655440000",
    "provider": "PurpleAir",
    "provider_sensor_id": 72171,
    "name": "Downtown LA",
    "lat": 34.0522,
    "lon": -118.2437,
    "is_active": true
}
```

**Errors:**
- `404` - Sensor not found

---

#### `POST /api/v1/sensors`
Create a new sensor.

**Request Body:**
```json
{
    "provider_sensor_id": 72171,
    "name": "Downtown LA",
    "lat": 34.0522,
    "lon": -118.2437
}
```

**Response:** `201 Created`
```json
{
    "id": "550e8400-e29b-41d4-a716-446655440000",
    "provider": "PurpleAir",
    "provider_sensor_id": 72171,
    "name": "Downtown LA",
    "lat": 34.0522,
    "lon": -118.2437,
    "is_active": true
}
```

---

### Readings

#### `GET /api/v1/readings/sensor/{sensor_id}`
Get readings for a sensor within a time range (paginated).

**Parameters:**
| Name | Type | Description |
|------|------|-------------|
| `sensor_id` | UUID (path) | Sensor ID |
| `start_time` | datetime (query) | Start of range (ISO 8601) |
| `end_time` | datetime (query) | End of range (ISO 8601) |
| `limit` | int (query, optional) | Max items (default: 100, max: 1000) |
| `offset` | int (query, optional) | Items to skip (default: 0) |

**Example:**
```
GET /api/v1/readings/sensor/550e8400-e29b-41d4-a716-446655440000?start_time=2026-01-01T00:00:00Z&end_time=2026-01-24T23:59:59Z&limit=50&offset=0
```

**Response:**
```json
{
    "items": [
        {
            "id": "660e8400-e29b-41d4-a716-446655440001",
            "timestamp": "2026-01-24T12:00:00Z",
            "pm2.5": 12.8,
            "pm10.0": 18.5,
            "temperature_c": 22.5,
            "humidity": 45.0,
            "aqi_value": 53,
            "aqi_category": "Moderate",
            "aqi_color": "#FFFF00"
        }
    ],
    "total": 150,
    "limit": 50,
    "offset": 0,
    "has_more": true
}
```

---

#### `GET /api/v1/readings/sensor/{sensor_id}/latest`
Get the most recent reading for a sensor.

**Use Case:** Display current AQI for a sensor on the map.

**Response:**
```json
{
    "id": "660e8400-e29b-41d4-a716-446655440001",
    "timestamp": "2026-01-27T12:00:00Z",
    "pm2.5": 12.8,
    "aqi_value": 53,
    "aqi_category": "Moderate",
    "aqi_color": "#FFFF00"
}
```

---

#### `GET /api/v1/readings/latest`
Get the most recent reading for ALL sensors.

**Use Case:** Map display - show current AQI for all sensors in one request.

**Response:**
```json
[
    {
        "id": "660e8400-e29b-41d4-a716-446655440001",
        "sensor_id": "550e8400-e29b-41d4-a716-446655440000",
        "timestamp": "2026-01-27T12:00:00Z",
        "pm2.5": 12.8,
        "aqi_value": 53,
        "aqi_category": "Moderate",
        "aqi_color": "#FFFF00"
    },
    {
        "id": "770e8400-e29b-41d4-a716-446655440002",
        "sensor_id": "660e8400-e29b-41d4-a716-446655440000",
        "timestamp": "2026-01-27T12:00:00Z",
        "pm2.5": 35.5,
        "aqi_value": 101,
        "aqi_category": "Unhealthy for Sensitive Groups",
        "aqi_color": "#FF7E00"
    }
]
```

---

#### `POST /api/v1/readings`
Create a single reading.

**Request Body:**
```json
{
    "sensor_id": "550e8400-e29b-41d4-a716-446655440000",
    "timestamp": "2026-01-24T12:00:00Z",
    "pm2.5": 12.8,
    "temperature_c": 22.5,
    "humidity": 45.0
}
```

---

#### `POST /api/v1/readings/bulk`
Create multiple readings at once.

**Request Body:**
```json
[
    {
        "sensor_id": "550e8400-e29b-41d4-a716-446655440000",
        "timestamp": "2026-01-24T12:00:00Z",
        "pm2.5": 12.8
    },
    {
        "sensor_id": "550e8400-e29b-41d4-a716-446655440000",
        "timestamp": "2026-01-24T12:05:00Z",
        "pm2.5": 13.1
    }
]
```

---

### Admin Endpoints

#### `POST /api/v1/admin/monitor-sensor`
Add a sensor to the monitoring group.

**Parameters:**
| Name | Type | Description |
|------|------|-------------|
| `sensor_index` | int (query) | PurpleAir sensor index |
| `name` | string (query, optional) | Human-readable name |

**Example:**
```
POST /api/v1/admin/monitor-sensor?sensor_index=72171&name=Downtown%20LA
```

**Response:**
```json
{
    "status": "ok",
    "sensor_index": 72171,
    "message": "Now monitoring sensor 72171 (Downtown LA)"
}
```

**Errors:**
- `409` - Already monitoring this sensor

---

#### `DELETE /api/v1/admin/monitor-sensor/{sensor_index}`
Stop monitoring a sensor.

**Parameters:**
| Name | Type | Description |
|------|------|-------------|
| `sensor_index` | int (path) | PurpleAir sensor index |

**Response:**
```json
{
    "status": "ok",
    "sensor_index": 72171,
    "message": "Stopped monitoring sensor 72171"
}
```

**Errors:**
- `404` - Not monitoring this sensor

---

#### `GET /api/v1/admin/monitored-sensors`
List all sensors currently being monitored.

**Response:**
```json
{
    "count": 2,
    "sensors": [
        {
            "sensor_index": 72171,
            "name": "Downtown LA",
            "is_active": true,
            "last_polled_at": "2026-01-24T12:00:00Z"
        },
        {
            "sensor_index": 12066,
            "name": "Westside",
            "is_active": true,
            "last_polled_at": "2026-01-24T12:00:00Z"
        }
    ]
}
```

---

## Error Responses

All errors follow this format:

```json
{
    "error": {
        "code": "ERROR_CODE",
        "message": "Human-readable description",
        "details": {
            "field": "value"
        }
    }
}
```

### Error Codes

| Code | HTTP Status | Description |
|------|-------------|-------------|
| `SENSOR_NOT_FOUND` | 404 | Sensor ID doesn't exist |
| `READING_NOT_FOUND` | 404 | No readings for query |
| `INVALID_TIME_RANGE` | 400 | start_time > end_time |
| `SENSOR_ALREADY_MONITORED` | 409 | Sensor already in group |
| `PURPLEAIR_API_ERROR` | 503 | PurpleAir API unavailable |

---

## Data Types

### Reading Fields
| Field | Type | Unit | Description |
|-------|------|------|-------------|
| `pm1.0` | float | μg/m³ | Particulate matter < 1μm |
| `pm2.5` | float | μg/m³ | Particulate matter < 2.5μm |
| `pm10.0` | float | μg/m³ | Particulate matter < 10μm |
| `temperature_c` | float | °C | Temperature |
| `humidity` | float | % | Relative humidity |
| `pressure` | float | mbar | Atmospheric pressure |
| `aqi_value` | float | 0-500 | Air Quality Index |
| `aqi_category` | string | - | Category (Good, Moderate, etc.) |
| `aqi_color` | string | hex | Color for map display (#00E400) |
| `0.3_um_count` | float | #/dL | Particles > 0.3μm |
| `0.5_um_count` | float | #/dL | Particles > 0.5μm |
| `1.0_um_count` | float | #/dL | Particles > 1.0μm |
| `2.5_um_count` | float | #/dL | Particles > 2.5μm |
| `5.0_um_count` | float | #/dL | Particles > 5.0μm |
| `10.0_um_count` | float | #/dL | Particles > 10μm |

### AQI Categories (US EPA)
| AQI Range | Category | Color | Hex |
|-----------|----------|-------|-----|
| 0-50 | Good | Green | #00E400 |
| 51-100 | Moderate | Yellow | #FFFF00 |
| 101-150 | Unhealthy for Sensitive Groups | Orange | #FF7E00 |
| 151-200 | Unhealthy | Red | #FF0000 |
| 201-300 | Very Unhealthy | Purple | #8F3F97 |
| 301-500 | Hazardous | Maroon | #7E0023 |

---

## Rate Limits

Currently no rate limits are enforced. This will change in production.

---

## CORS

The API allows cross-origin requests from:
- `http://localhost:3000`
- `http://localhost:8080`
- `http://127.0.0.1:3000`
- `http://127.0.0.1:8080`

Additional origins can be configured in `.env`:
```env
CORS_ORIGINS=["https://your-domain.com"]
```
