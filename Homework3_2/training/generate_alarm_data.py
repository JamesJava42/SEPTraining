"""
Step 1 - Generate fake alarm data.

Real alarm systems produce signals like severity, duration, signal strength,
time of day. Most alarms are real. A small fraction (~5%) are 'false alarms'
that look weird - very short duration, weak signal, odd hour.

We don't label them. Isolation Forest is UNSUPERVISED - it learns what
'normal' looks like by itself.
"""
import csv, random
import numpy as np

random.seed(42)
np.random.seed(42)

NUM_NORMAL = 950
NUM_FALSE  = 50

def gen_normal():
    return {
        "severity":         random.choice([2, 3, 3, 3, 4, 4, 5]),
        "duration_seconds": int(np.random.normal(180, 60)),       # ~3 min
        "signal_strength":  round(np.random.normal(0.75, 0.1), 3),
        "hour_of_day":      random.randint(0, 23),
        "is_weekend":       random.choice([0, 1]),
    }

def gen_false():
    return {
        "severity":         random.choice([1, 2]),                  # low
        "duration_seconds": int(np.random.normal(15, 5)),           # very short
        "signal_strength":  round(np.random.normal(0.2, 0.05), 3),  # weak
        "hour_of_day":      random.randint(2, 4),                   # odd hour
        "is_weekend":       0,
    }

rows = ([gen_normal() for _ in range(NUM_NORMAL)] +
        [gen_false()  for _ in range(NUM_FALSE)])
random.shuffle(rows)

with open("alarm_data.csv", "w", newline="") as f:
    writer = csv.DictWriter(f, fieldnames=rows[0].keys())
    writer.writeheader()
    writer.writerows(rows)

print(f"Wrote {len(rows)} rows to alarm_data.csv")