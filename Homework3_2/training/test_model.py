"""Load the saved model and run it on two hand-crafted inputs."""
import joblib
import pandas as pd

bundle = joblib.load("alarm_model.joblib")
model    = bundle["model"]
features = bundle["features"]

# Looks like a false alarm: low severity, very short, weak signal, odd hour
sketchy = {"severity": 1, "duration_seconds": 12, "signal_strength": 0.18,
           "hour_of_day": 3, "is_weekend": 0}

# Looks normal
normal = {"severity": 4, "duration_seconds": 180, "signal_strength": 0.78,
          "hour_of_day": 14, "is_weekend": 0}

for label, row in [("sketchy", sketchy), ("normal", normal)]:
    df = pd.DataFrame([row], columns=features)
    pred  = int(model.predict(df)[0])
    score = float(model.score_samples(df)[0])
    is_false_alarm = pred == -1
    print(f"{label:8s} -> is_false_alarm={is_false_alarm}  score={score:.3f}")