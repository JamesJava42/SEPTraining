"""
Generate synthetic sensor data csv for testing the pipeline.

Usage:
    python sensor_data_generator.py --rows 5000 --out sensors.csv --sensors 50
"""
import argparse
import csv
import random
from datetime import datetime, timedelta, timezone


def generate(rows: int, sensors: int, out: str, start_iso: str | None = None) -> None:
    if start_iso:
        start = datetime.fromisoformat(start_iso)
    else:
        start = datetime.now(timezone.utc) - timedelta(hours=rows // 60)

    rnd = random.Random(42)
    sensor_ids = [f"sensor-{i:04d}" for i in range(sensors)]
    statuses = ["ok", "ok", "ok", "ok", "ok", "warn", "warn", "fault"]  # weighted

    header = [
        "sensor_id", "timestamp", "temperature", "humidity", "pressure",
        "vibration", "voltage", "current", "rpm", "status"
    ]

    with open(out, "w", newline="") as f:
        writer = csv.writer(f)
        writer.writerow(header)
        for i in range(rows):
            sid = rnd.choice(sensor_ids)
            ts = (start + timedelta(seconds=i * 5)).isoformat()
            temp = round(rnd.uniform(20.0, 80.0), 2)
            humidity = round(rnd.uniform(20.0, 90.0), 2)
            pressure = round(rnd.uniform(950.0, 1050.0), 2)
            vibration = round(rnd.uniform(0.0, 5.0), 3)
            voltage = round(rnd.uniform(110.0, 240.0), 2)
            current = round(rnd.uniform(0.5, 15.0), 2)
            rpm = round(rnd.uniform(500, 3500), 0)
            status = rnd.choice(statuses)

            # Sprinkle a small fraction of nulls/dupes so the cleaner has something to do
            if rnd.random() < 0.01:
                temp = ""
            if rnd.random() < 0.005:
                writer.writerow([sid, ts, temp, humidity, pressure, vibration, voltage, current, rpm, status])

            writer.writerow([sid, ts, temp, humidity, pressure, vibration, voltage, current, rpm, status])

    print(f"Wrote {out} with ~{rows} rows ({sensors} sensors)")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--rows", type=int, default=5000)
    parser.add_argument("--sensors", type=int, default=50)
    parser.add_argument("--out", type=str, default="sensors.csv")
    parser.add_argument("--start", type=str, default=None)
    args = parser.parse_args()
    generate(args.rows, args.sensors, args.out, args.start)
