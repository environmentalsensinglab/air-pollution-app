# Raw PurpleAir Data

This folder contains the raw PurpleAir sensor data exports and data pulling notebooks.

## Contents

### Data Files
- **`sensor_data_2020_hourly.csv`**: Hourly PurpleAir data for year 2020
- **`sensor_data_2021_2024_hourly.csv`**: Hourly PurpleAir data for years 2021-2024
- **`january.csv`**: January data export
- **`February batches 1 and 2.csv`**: February data export (batches 1 and 2)
- **`February batch 3.csv`**: February data export (batch 3)
- **`backup_until_november_batch_1.csv`**: Backup data export

### Notebooks
- **`sensor_raw_data_pulling.ipynb`**: Jupyter notebook for pulling raw PurpleAir data from the API

### Configuration
- **`API key.docx`**: API key documentation (keep secure, do not commit to version control)

## Purpose

This folder serves as the entry point for the data pipeline. Raw PurpleAir CSV exports are stored here before being processed by `02.1_enrich_sensor_data.py` in the next stage.

## Data Format

PurpleAir data typically includes:
- Sensor identifiers
- Timestamps
- Particle count data (for PM2.5 and PM10 calculations)
- Temperature and humidity readings
- Other sensor metadata

## Usage

1. Place raw PurpleAir CSV exports in this folder
2. Run `02.1_enrich_sensor_data.py` in the next folder to process and enrich this data
3. The enrichment script will concatenate all CSV files and merge with sensor location metadata

## Notes

- Ensure all CSV files follow the same column structure
- The enrichment script (`02.1_enrich_sensor_data.py`) handles column alignment automatically
- Keep API keys secure and never commit them to version control

