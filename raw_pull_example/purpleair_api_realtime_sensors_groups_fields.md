
# PurpleAir API Documentation (Practical MD for Real-Time Sensors, Groups, and Fields)

_Last rebuilt: 2026-03-18_

This Markdown file is a practical, project-focused rewrite of the PurpleAir API docs for the parts most relevant to:

- **real-time data pulling**
- **sensor endpoints**
- **group endpoints**
- **group member / members data**
- **query parameters**
- **field names and descriptions**

It is **not** a byte-for-byte mirror of the live docs site. It is a best-effort consolidated reference assembled from the PurpleAir docs landing page and PurpleAir / package reference pages that point back to the official API endpoints.

---

## 1) Base URL

```text
https://api.purpleair.com/v1
```

Most requests require a PurpleAir **READ** API key.

Common auth pattern:

```http
X-API-Key: YOUR_READ_KEY
```

Private sensors may also require a **read_key**.

---

## 2) What to use for your main use cases

### A. Real-time data for one sensor
Use **Get Sensor Data**.

### B. Real-time data for many sensors
Use **Get Sensors Data**.

### C. Real-time data for all sensors in one of your groups
Use **Get Members Data**.

### D. Historical data for one sensor
Use **Get Sensor History** or **Get Sensor History (CSV)**.

### E. Historical data for one specific member inside a group
Use **Get Member History**.

---

## 3) Endpoint summary

## 3.1 Keys

### Check API Key
**Docs anchor:** `#api-keys-check-api-key`

```http
GET /keys
```

Purpose:
- Validate key
- Check key type

Typical inputs:
- API key in header

---

## 3.2 Organization

### Get Organization Data
**Docs anchor:** `#api-organization-get-organization-data`

```http
GET /organization
```

Purpose:
- Returns information for the organization associated with the provided API key

---

## 3.3 Sensors

### Get Sensor Data
**Docs anchor:** `#api-sensors-get-sensor-data`

```http
GET /sensors/{sensor_index}
```

Purpose:
- Latest data for a **single** sensor

Common query parameters:
- `fields`
- `read_key` (for private sensors)

Example:

```bash
curl -H "X-API-Key: YOUR_READ_KEY"   "https://api.purpleair.com/v1/sensors/175413?fields=name,last_seen,pm2.5_atm,humidity,temperature"
```

---

### Get Sensors Data
**Docs anchor:** `#api-sensors-get-sensors-data`

```http
GET /sensors
```

Purpose:
- Latest data for **multiple** sensors

This is one of the most important endpoints for production ingestion.

Common ways to filter:
- by sensor list (`show_only`)
- by bounding box (`nwlat`, `nwlon`, `selat`, `selon`)
- by freshness / incremental update (`modified_since`)
- by location type (`location_type`)
- by age (`max_age`)

Common query parameters:
- `fields`
- `show_only`
- `location_type`
- `max_age`
- `modified_since`
- `nwlat`
- `nwlon`
- `selat`
- `selon`
- `read_keys` (when needed for private sensors)

Example: selected sensors

```bash
curl -H "X-API-Key: YOUR_READ_KEY"   "https://api.purpleair.com/v1/sensors?show_only=12345,67890&fields=sensor_index,name,last_seen,pm2.5_atm,humidity,temperature"
```

Example: incremental polling

```bash
curl -H "X-API-Key: YOUR_READ_KEY"   "https://api.purpleair.com/v1/sensors?modified_since=1719792000&fields=sensor_index,last_seen,pm2.5_atm,humidity,temperature"
```

Example: bounding box

```bash
curl -H "X-API-Key: YOUR_READ_KEY"   "https://api.purpleair.com/v1/sensors?nwlat=32.9&nwlon=34.7&selat=32.0&selon=35.1&fields=sensor_index,name,latitude,longitude,pm2.5_atm"
```

---

### Get Sensor History
**Docs anchor:** `#api-sensors-get-sensor-history`

```http
GET /sensors/{sensor_index}/history
```

Purpose:
- Historical data for one sensor

Common query parameters:
- `fields`
- `start_timestamp`
- `end_timestamp`
- `average`
- `read_key` (private sensors)

Average values commonly documented:
- `0` = raw
- `10`
- `30`
- `60`
- `360`
- `1440`

Some wrappers also expose labels like:
- `10min`
- `30min`
- `60min`
- `6hr`
- `1day`
- `1week`
- `1month`
- `1year`
- `real-time`

Example:

```bash
curl -H "X-API-Key: YOUR_READ_KEY"   "https://api.purpleair.com/v1/sensors/175413/history?start_timestamp=1719792000&end_timestamp=1719878400&average=10&fields=pm2.5_atm,humidity,temperature"
```

---

### Get Sensor History (CSV)
**Docs anchor:** `#api-sensors-get-sensor-history-csv`

```http
GET /sensors/{sensor_index}/history/csv
```

Purpose:
- Historical data for one sensor in CSV form

Common query parameters:
- `fields`
- `start_timestamp`
- `end_timestamp`
- `average`

---

## 3.4 Groups

> PurpleAir recommends groups for efficient **real-time** access to many sensors.  
> A common pattern is: create a group once, add sensors, then poll group members with a single request.

### Get Groups List
**Docs anchor:** `#api-groups-get-groups-list`

```http
GET /groups
```

Purpose:
- List groups owned by the provided API key

---

### Get Group Detail
**Docs anchor:** `#api-groups-get-group-detail`

```http
GET /groups/{group_id}
```

Purpose:
- Retrieve one group and its members
- Important because it provides the mapping between:
  - `group_id`
  - `member_id`
  - `sensor_index`

Use this when you need member IDs for member-specific operations.

---

### Get Member Data
**Docs anchor:** `#api-groups-get-member-data`

```http
GET /groups/{group_id}/members/{member_id}
```

Purpose:
- Real-time data for a **single member** inside a group

Common query parameters:
- `fields`

---

### Get Members Data
**Docs anchor:** `#api-groups-get-members-data`

```http
GET /groups/{group_id}/members
```

Purpose:
- Real-time data for **all sensors in a group**
- Best endpoint when your app owns or manages a fixed sensor collection

Common query parameters:
- `fields`
- `location_type`
- `max_age`

Parameter notes:
- `group_id`: group must be owned by the API key
- `fields`: comma-separated sensor fields to return
- `location_type`: `0 = outside`, `1 = inside`, omitted / null = both
- `max_age`: only sensors updated within the last N seconds; `0` means any age

Example:

```bash
curl -H "X-API-Key: YOUR_READ_KEY"   "https://api.purpleair.com/v1/groups/1234/members?fields=sensor_index,name,last_seen,pm2.5_atm,humidity,temperature,latitude,longitude&max_age=600"
```

---

### Get Member History
**Docs anchor:** `#api-groups-get-member-history`

```http
GET /groups/{group_id}/members/{member_id}/history
```

Purpose:
- Historical data for one member in a specific group

Common query parameters:
- `fields`
- `start_timestamp`
- `end_timestamp`
- `average`

Parameter notes:
- `member_id` is unique **within the group**
- to discover `member_id`, first call **Get Group Detail**

Example:

```bash
curl -H "X-API-Key: YOUR_READ_KEY"   "https://api.purpleair.com/v1/groups/1234/members/5678/history?start_timestamp=1719792000&end_timestamp=1719878400&average=10&fields=pm2.5_atm,humidity,temperature"
```

---

## 4) Parameters you will use most

## 4.1 `fields`
Comma-separated list of field names to include in the response.

Examples:

```text
fields=sensor_index,name,last_seen,pm2.5_atm,humidity,temperature
```

```text
fields=sensor_index,latitude,longitude,pm2.5_atm,pm10.0_atm
```

Notes:
- `sensor_index` is included by default in GET requests and should not be redundantly requested
- requesting fewer fields is more efficient
- fields differ somewhat between real-time and historical behavior

---

## 4.2 `read_key`
Used for private sensors on single-sensor endpoints.

---

## 4.3 `read_keys`
Used when querying multiple private sensors together.

---

## 4.4 `show_only`
Comma-separated list of sensor indexes to return from `GET /sensors`.

Example:

```text
show_only=12345,67890,77777
```

---

## 4.5 `modified_since`
Return only sensors modified since the given time.

This is one of the best parameters for **incremental real-time polling**.

Expected format:
- Unix timestamp

---

## 4.6 `max_age`
Only include sensors updated within the last N seconds.

Examples:
- `max_age=600` → last 10 minutes
- `max_age=604800` → last 7 days
- `max_age=0` → any age

---

## 4.7 `location_type`
Used to filter inside / outside sensors.

Common values:
- `0` = outside
- `1` = inside
- omitted = both

---

## 4.8 Bounding box parameters
Used with `GET /sensors` to query by map area.

- `nwlat`
- `nwlon`
- `selat`
- `selon`

Interpretation:
- north-west latitude / longitude
- south-east latitude / longitude

---

## 4.9 History window parameters

### `start_timestamp`
Start time (inclusive)

### `end_timestamp`
End time (exclusive)

Commonly represented as Unix timestamps.  
Some wrappers/documentation pages also describe ISO 8601 in wrapper-level docs, but the API usage examples commonly use Unix timestamps.

---

## 4.10 `average`
Averaging interval for history endpoints.

Commonly documented numeric values:
- `0` = raw
- `10`
- `30`
- `60`
- `360`
- `1440`

---

## 5) Fields reference (field names + descriptions)

Below is the consolidated field list from the PurpleAir field descriptions page, focused on the fields most relevant to sensor and history pulls.

> Important:
> - For dual-laser sensors, suffixes mean:
>   - `_a` = channel A
>   - `_b` = channel B
> - Many “average” fields use A/B values while excluding downgraded channels.
> - Some metadata fields do **not** work on historical endpoints.

## 5.1 Core metadata fields

| Field | Description |
|---|---|
| `sensor_index` | Sensor index. Can be used to add a sensor to a group or view its details. Included by default in GET requests; do not add it manually. |
| `name` | Sensor name from registration / map. Not currently available on some historical endpoints. |
| `last_seen` | Unix timestamp of the last time the server received data from the device. Not currently available on some historical endpoints. |
| `hardware` | Sensors and other hardware detected by the firmware. |
| `latitude` | Sensor latitude. Not currently available on some historical endpoints. |
| `longitude` | Sensor longitude. Not currently available on some historical endpoints. |
| `altitude` | Sensor altitude in feet. Not currently available on some historical endpoints. |
| `firmware_version` | Last known firmware version on the device. |
| `rssi` | Wi‑Fi signal strength. |
| `uptime` | Time in minutes since firmware start, as last reported by the sensor. |
| `pa_latency` | Time taken to send data to PurpleAir servers, in milliseconds. |
| `memory` | Free HEAP memory in KB. |

## 5.2 Environmental fields

| Field | Description |
|---|---|
| `humidity` | Average relative humidity for channels A and B. Relative humidity inside the sensor housing (%). PurpleAir notes this is, on average, lower than ambient conditions. Null if not equipped. |
| `humidity_a` | Humidity for channel A. |
| `humidity_b` | Humidity for channel B. |
| `temperature` | Average temperature for channels A and B. Temperature inside the sensor housing (°F). PurpleAir notes this is, on average, higher than ambient conditions. Null if not equipped. |
| `temperature_a` | Temperature for channel A. |
| `temperature_b` | Temperature for channel B. |
| `pressure` | Average pressure for channels A and B in millibars. |
| `pressure_a` | Pressure for channel A. |
| `pressure_b` | Pressure for channel B. |
| `voc` | Average VOC / IAQ value for channels A and B. Experimental. Null if not equipped. |
| `voc_a` | VOC for channel A. |
| `voc_b` | VOC for channel B. |
| `analog_input` | Analog voltage on the ADC input of the PurpleAir sensor control board, if used. |

## 5.3 PM mass concentration fields

| Field | Description |
|---|---|
| `pm1.0_atm` | ATM variant PM1 average for channels A/B excluding downgraded channels. Estimated PM1 mass concentration (µg/m³). |
| `pm1.0_atm_a` | PM1 ATM for channel A. |
| `pm1.0_atm_b` | PM1 ATM for channel B. |
| `pm1.0_cf_1` | CF=1 variant PM1 average for channels A/B excluding downgraded channels. |
| `pm1.0_cf_1_a` | PM1 CF=1 for channel A. |
| `pm1.0_cf_1_b` | PM1 CF=1 for channel B. |
| `pm2.5_alt` | ALT variant PM2.5 average for channels A/B excluding downgraded channels. Derived from particle counts. |
| `pm2.5_alt_a` | PM2.5 ALT for channel A. |
| `pm2.5_alt_b` | PM2.5 ALT for channel B. |
| `pm2.5_atm` | ATM variant PM2.5 average for channels A/B excluding downgraded channels. Estimated PM2.5 mass concentration (µg/m³). |
| `pm2.5_atm_a` | PM2.5 ATM for channel A. |
| `pm2.5_atm_b` | PM2.5 ATM for channel B. |
| `pm2.5_cf_1` | CF=1 variant PM2.5 average for channels A/B excluding downgraded channels. |
| `pm2.5_cf_1_a` | PM2.5 CF=1 for channel A. |
| `pm2.5_cf_1_b` | PM2.5 CF=1 for channel B. |
| `pm10.0_atm` | ATM variant PM10 average for channels A/B excluding downgraded channels. Estimated PM10 mass concentration (µg/m³). |
| `pm10.0_atm_a` | PM10 ATM for channel A. |
| `pm10.0_atm_b` | PM10 ATM for channel B. |
| `pm10.0_cf_1` | CF=1 variant PM10 average for channels A/B excluding downgraded channels. |
| `pm10.0_cf_1_a` | PM10 CF=1 for channel A. |
| `pm10.0_cf_1_b` | PM10 CF=1 for channel B. |

## 5.4 Optical / visibility-related fields

| Field | Description |
|---|---|
| `scattering_coefficient` | Average scattering coefficient for channels A/B. Related to fine particulate light scattering. |
| `scattering_coefficient_a` | Scattering coefficient for channel A. |
| `scattering_coefficient_b` | Scattering coefficient for channel B. |
| `deciviews` | Average deciview haze index for channels A/B. Approximately linearly related to human haze perception. |
| `deciviews_a` | Deciviews for channel A. |
| `deciviews_b` | Deciviews for channel B. |
| `visual_range` | Average visual range / visibility for channels A/B. |
| `visual_range_a` | Visual range for channel A. |
| `visual_range_b` | Visual range for channel B. |

## 5.5 Particle count fields

| Field | Description |
|---|---|
| `0.3_um_count` | Average particle count (particles / 100 mL) for particles > 0.3 µm across channels A/B excluding downgraded channels. |
| `0.3_um_count_a` | Particle count > 0.3 µm for channel A. |
| `0.3_um_count_b` | Particle count > 0.3 µm for channel B. |
| `0.5_um_count` | Average particle count for particles > 0.5 µm across channels A/B excluding downgraded channels. |
| `0.5_um_count_a` | Particle count > 0.5 µm for channel A. |
| `0.5_um_count_b` | Particle count > 0.5 µm for channel B. |
| `1.0_um_count` | Average particle count for particles > 1.0 µm across channels A/B excluding downgraded channels. |
| `1.0_um_count_a` | Particle count > 1.0 µm for channel A. |
| `1.0_um_count_b` | Particle count > 1.0 µm for channel B. |
| `2.5_um_count` | Average particle count for particles > 2.5 µm across channels A/B excluding downgraded channels. |
| `2.5_um_count_a` | Particle count > 2.5 µm for channel A. |
| `2.5_um_count_b` | Particle count > 2.5 µm for channel B. |
| `5.0_um_count` | Average particle count for particles > 5.0 µm across channels A/B excluding downgraded channels. |
| `5.0_um_count_a` | Particle count > 5.0 µm for channel A. |
| `5.0_um_count_b` | Particle count > 5.0 µm for channel B. |
| `10.0_um_count` | Average particle count for particles > 10.0 µm across channels A/B excluding downgraded channels. |
| `10.0_um_count_a` | Particle count > 10.0 µm for channel A. |
| `10.0_um_count_b` | Particle count > 10.0 µm for channel B. |

---

## 6) Practical field sets to use

### Minimal real-time air quality set
```text
fields=name,last_seen,pm2.5_atm,humidity,temperature
```

### Map / dashboard set
```text
fields=name,last_seen,latitude,longitude,pm2.5_atm,pm10.0_atm,humidity,temperature
```

### Diagnostics / device-health set
```text
fields=name,last_seen,firmware_version,rssi,uptime,pa_latency,memory
```

### Dual-channel QA set
```text
fields=name,last_seen,pm2.5_atm,pm2.5_atm_a,pm2.5_atm_b,humidity,temperature
```

### Particle-count / research set
```text
fields=name,last_seen,0.3_um_count,0.5_um_count,1.0_um_count,2.5_um_count,5.0_um_count,10.0_um_count
```

---

## 7) Recommended real-time ingestion patterns

## Pattern 1: Poll a fixed group
Best when:
- you control a known set of sensors
- you want a single request for all of them

Use:
```http
GET /groups/{group_id}/members
```

Recommended query:
```text
fields=name,last_seen,pm2.5_atm,humidity,temperature,latitude,longitude&max_age=600
```

---

## Pattern 2: Incremental polling across many sensors
Best when:
- you want changes only
- you manage a large network

Use:
```http
GET /sensors?modified_since=...
```

Recommended query:
```text
fields=sensor_index,last_seen,pm2.5_atm,humidity,temperature
```

Store:
- last poll timestamp
- last seen per sensor

---

## Pattern 3: Discover members, then fetch member history
Best when:
- you own a group
- you need one member's time series

Steps:
1. `GET /groups/{group_id}`
2. find `member_id`
3. `GET /groups/{group_id}/members/{member_id}/history`

---

## 8) Python examples

## 8.1 Single sensor real-time

```python
import requests

API_KEY = "YOUR_READ_KEY"
sensor_index = 175413

url = f"https://api.purpleair.com/v1/sensors/{sensor_index}"
params = {
    "fields": "name,last_seen,pm2.5_atm,humidity,temperature"
}
headers = {"X-API-Key": API_KEY}

resp = requests.get(url, headers=headers, params=params, timeout=30)
resp.raise_for_status()
data = resp.json()
print(data)
```

## 8.2 Multiple sensors by list

```python
import requests

API_KEY = "YOUR_READ_KEY"

url = "https://api.purpleair.com/v1/sensors"
params = {
    "show_only": "12345,67890,77777",
    "fields": "sensor_index,name,last_seen,pm2.5_atm,humidity,temperature"
}
headers = {"X-API-Key": API_KEY}

resp = requests.get(url, headers=headers, params=params, timeout=30)
resp.raise_for_status()
data = resp.json()
print(data)
```

## 8.3 Group members real-time

```python
import requests

API_KEY = "YOUR_READ_KEY"
group_id = 1234

url = f"https://api.purpleair.com/v1/groups/{group_id}/members"
params = {
    "fields": "sensor_index,name,last_seen,pm2.5_atm,humidity,temperature,latitude,longitude",
    "max_age": 600
}
headers = {"X-API-Key": API_KEY}

resp = requests.get(url, headers=headers, params=params, timeout=30)
resp.raise_for_status()
data = resp.json()
print(data)
```

## 8.4 Sensor history

```python
import requests

API_KEY = "YOUR_READ_KEY"
sensor_index = 175413

url = f"https://api.purpleair.com/v1/sensors/{sensor_index}/history"
params = {
    "start_timestamp": 1719792000,
    "end_timestamp": 1719878400,
    "average": 10,
    "fields": "pm2.5_atm,humidity,temperature"
}
headers = {"X-API-Key": API_KEY}

resp = requests.get(url, headers=headers, params=params, timeout=60)
resp.raise_for_status()
data = resp.json()
print(data)
```

---

## 9) Important caveats

1. **Groups are especially useful for real-time data.**  
   Historical access is still member- or sensor-specific rather than “whole-group history in one shot”.

2. **Not every metadata field works on historical endpoints.**  
   The field descriptions page explicitly notes that fields like `name`, `last_seen`, `latitude`, `longitude`, and `altitude` do not currently work on historical endpoints.

3. **`sensor_index` is included by default.**  
   You usually do not need to include it in `fields`.

4. **Dual-channel sensors have `_a` and `_b` fields.**  
   Use them when you care about channel disagreement or QA.

5. **Choose fields carefully.**  
   Smaller field lists are better for efficient production polling.

---

## 10) Sources used to assemble this Markdown

Official docs landing page:
- https://api.purpleair.com/

PurpleAir Community:
- About the PurpleAir API
- Making API Calls with the PurpleAir API
- How to Make Efficient API Calls
- API Fields Descriptions

Package references that point back to the official PurpleAir endpoints:
- CRAN `PurpleAir`
- MazamaScience `AirSensor`
- `rdrr.io` function references for sensors / groups / member history

---

## 11) Best quick-start recommendation

For your app, if your core job is **real-time pulling for a managed fleet**, start here:

1. Create / maintain a PurpleAir group
2. Use `GET /groups/{group_id}/members`
3. Request only needed fields:
   ```text
   fields=name,last_seen,pm2.5_atm,humidity,temperature,latitude,longitude
   ```
4. Set `max_age`
5. Persist results to your DB
6. Use sensor or member history only for backfills / drill-down

