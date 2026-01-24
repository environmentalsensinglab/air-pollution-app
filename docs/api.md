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

### Health Check

#### `GET /health`
Check if the API is running.

**Response:**
```json
{
    "status": "ok"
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
Get readings for a sensor within a time range.

**Parameters:**
| Name | Type | Description |
|------|------|-------------|
| `sensor_id` | UUID (path) | Sensor ID |
| `start_time` | datetime (query) | Start of range (ISO 8601) |
| `end_time` | datetime (query) | End of range (ISO 8601) |

**Example:**
```
GET /api/v1/readings/sensor/550e8400-e29b-41d4-a716-446655440000?start_time=2026-01-01T00:00:00Z&end_time=2026-01-24T23:59:59Z
```

**Response:**
```json
[
    {
        "id": "660e8400-e29b-41d4-a716-446655440001",
        "timestamp": "2026-01-24T12:00:00Z",
        "pm1.0": 5.2,
        "pm2.5": 12.8,
        "pm10.0": 18.5,
        "temperature_c": 22.5,
        "humidity": 45.0,
        "pressure": 1013.25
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
| `um_0_3_count` | float | #/dL | Particles > 0.3μm |
| `um_0_5_count` | float | #/dL | Particles > 0.5μm |
| `um_1_0_count` | float | #/dL | Particles > 1.0μm |
| `um_2_5_count` | float | #/dL | Particles > 2.5μm |
| `um_5_0_count` | float | #/dL | Particles > 5.0μm |
| `um_10_0_count` | float | #/dL | Particles > 10μm |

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
