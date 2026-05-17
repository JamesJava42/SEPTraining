"""
Step 2 - Train Isolation Forest on the alarm data.

Why Isolation Forest?
  - Unsupervised (no labels needed).
  - It 'isolates' anomalies because they need fewer random splits to
    separate from the rest of the data.

We save BOTH the model and the feature column order in one .joblib file so
the Lambda doesn't have to guess column ordering at inference time.
"""
import pandas as pd
from sklearn.ensemble import IsolationForest
import joblib

df = pd.read_csv("alarm_data.csv")
print("Data shape:", df.shape)
print(df.head())

FEATURES = ["severity", "duration_seconds", "signal_strength",
            "hour_of_day", "is_weekend"]
X = df[FEATURES]

# contamination = expected fraction of anomalies (we made ~5%)
model = IsolationForest(
    n_estimators=100,
    contamination=0.05,
    random_state=42,
)
model.fit(X)

# Sanity check on training data.
# predict() returns 1 for normal, -1 for anomaly.
df["prediction"] = model.predict(X)
print("\nPrediction counts:")
print(df["prediction"].value_counts())

joblib.dump({"model": model, "features": FEATURES}, "alarm_model.joblib")
print("\nSaved alarm_model.joblib")