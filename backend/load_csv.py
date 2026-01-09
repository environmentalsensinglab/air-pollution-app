"""
CLI utility for bulk-loading PurpleAir CSV data into the database.

Usage:
    python load_csv.py --csv /path/to/sensor_data_2020_hourly.csv

This script:
1. Connects to the database
2. Loads all sensors from the DB
3. Parses the CSV file
4. Bulk-inserts readings with proper sensor_id mapping
"""

import asyncio
from pathlib import Path
from typing import Dict
from uuid import UUID

import click
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.database import AsyncSessionLocal, engine, Base
from app.models.sensor import Sensor
from app.repositories.reading import ReadingRepository
from app.services.ingestion import parse_purpleair_csv
from sqlalchemy import select


async def get_sensor_mapping() -> Dict[int, UUID]:
    """
    Query the database and build a mapping of:
    provider_sensor_id (int) -> id (UUID)
    """
    async with AsyncSessionLocal() as session:
        result = await session.execute(select(Sensor))
        sensors = result.scalars().all()
        
        # Map provider_sensor_id (int) -> id (UUID)
        mapping = {sensor.provider_sensor_id: sensor.id for sensor in sensors}
        return mapping


async def load_csv_to_db(csv_path: Path, batch_size: int = 1000) -> None:
    """
    Load readings from a CSV file into the database.
    
    **Args:**
    - csv_path: Path to PurpleAir CSV export
    - batch_size: Number of readings to insert per batch (for large files)
    """
    # Ensure DB tables exist
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.create_all)
    
    click.echo(f"📊 Loading sensors from database...")
    sensor_mapping = await get_sensor_mapping()
    click.echo(f"✅ Found {len(sensor_mapping)} sensors in database")
    
    click.echo(f"📖 Parsing CSV: {csv_path}")
    readings_data = parse_purpleair_csv(csv_path, sensor_mapping=sensor_mapping)
    click.echo(f"✅ Parsed {len(readings_data)} readings from CSV")
    
    if not readings_data:
        click.echo("⚠️  No readings to insert (empty CSV or no sensor matches)")
        return
    
    # Insert in batches
    async with AsyncSessionLocal() as session:
        repo = ReadingRepository(session)
        
        for i in range(0, len(readings_data), batch_size):
            batch = readings_data[i : i + batch_size]
            click.echo(f"📝 Inserting batch {i // batch_size + 1} ({len(batch)} readings)...")
            
            try:
                await repo.create_bulk(batch)
                click.secho(f"✅ Batch {i // batch_size + 1} inserted successfully", fg="green")
            except Exception as e:
                click.secho(f"❌ Error inserting batch: {e}", fg="red")
                raise
    
    click.secho(f"🎉 Successfully loaded {len(readings_data)} readings!", fg="green")


@click.command()
@click.option(
    "--csv",
    type=click.Path(exists=True),
    required=True,
    help="Path to PurpleAir CSV file"
)
@click.option(
    "--batch-size",
    type=int,
    default=1000,
    help="Number of readings per database insert batch"
)
async def main(csv: str, batch_size: int) -> None:
    """
    Load PurpleAir sensor readings from CSV into the database.
    """
    csv_path = Path(csv)
    await load_csv_to_db(csv_path, batch_size=batch_size)


if __name__ == "__main__":
    # Handle async CLI
    import sys
    try:
        asyncio.run(main())
    except click.exceptions.Exit as e:
        sys.exit(e.exit_code)
