#!/usr/bin/env python3
"""
Quick FastAPI application runner for testing.
Run this to start your air quality monitoring API.
"""

import uvicorn
import os
import sys

# Add the app directory to Python path
sys.path.insert(0, os.path.dirname(__file__))

if __name__ == "__main__":
    print("Starting Air Quality Monitoring API...")
    print("Dashboard will be available at: http://localhost:8000")
    print("API docs at: http://localhost:8000/docs")
    print("\nPress CTRL+C to stop\n")

    uvicorn.run(
        "app.main:app",
        host="0.0.0.0",
        port=8000,
        reload=True,  # Auto-reload on code changes
        log_level="info",
        access_log=False,  # app.core.access_log logs the path without the query string
    )