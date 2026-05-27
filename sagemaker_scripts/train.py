"""
SageMaker training entry point.

Runs inside the sagemaker-scikit-learn container. SageMaker mounts:
    /opt/ml/input/data/train/   parquet files from the parquet bucket
    /opt/ml/model/              save the trained model here
    /opt/ml/output/             extra outputs

Toy task: predict `temperature` from the other sensor features so we have
a working regressor for the homework. Swap the target / model for anything
more interesting.
"""
import argparse
import json
import os
import pathlib
import sys

import joblib
import pandas as pd
from sklearn.ensemble import RandomForestRegressor
from sklearn.metrics import mean_absolute_error, r2_score
from sklearn.model_selection import train_test_split

FEATURE_COLUMNS = ["humidity", "pressure", "vibration", "voltage", "current", "rpm"]
TARGET_COLUMN = "temperature"


def load_parquet(input_dir: str) -> pd.DataFrame:
    """Load every parquet file under input_dir into a single DataFrame."""
    paths = sorted(pathlib.Path(input_dir).rglob("*.parquet"))
    if not paths:
        raise FileNotFoundError(f"No parquet files found under {input_dir}")
    print(f"Found {len(paths)} parquet files")
    frames = [pd.read_parquet(p) for p in paths]
    df = pd.concat(frames, ignore_index=True)
    print(f"Loaded {len(df):,} rows total, columns: {list(df.columns)}")
    return df


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--n-estimators", type=int, default=100)
    parser.add_argument("--max-depth", type=int, default=12)
    parser.add_argument("--test-size", type=float, default=0.2)
    parser.add_argument("--random-state", type=int, default=42)
    # SageMaker injects these as env vars; fall back to defaults if running locally
    parser.add_argument("--model-dir", type=str, default=os.environ.get("SM_MODEL_DIR", "/opt/ml/model"))
    parser.add_argument("--train", type=str, default=os.environ.get("SM_CHANNEL_TRAIN", "/opt/ml/input/data/train"))
    parser.add_argument("--output-data-dir", type=str, default=os.environ.get("SM_OUTPUT_DATA_DIR", "/opt/ml/output/data"))
    args = parser.parse_args()

    df = load_parquet(args.train)

    # Filter to rows with all needed columns present
    needed = FEATURE_COLUMNS + [TARGET_COLUMN]
    missing = [c for c in needed if c not in df.columns]
    if missing:
        sys.exit(f"FATAL: parquet missing required columns: {missing}")

    df = df.dropna(subset=needed)
    if df.empty:
        sys.exit("FATAL: zero rows after dropping nulls on feature/target columns")

    X = df[FEATURE_COLUMNS]
    y = df[TARGET_COLUMN]

    X_train, X_test, y_train, y_test = train_test_split(
        X, y, test_size=args.test_size, random_state=args.random_state
    )
    print(f"Train size {len(X_train):,} | Test size {len(X_test):,}")

    model = RandomForestRegressor(
        n_estimators=args.n_estimators,
        max_depth=args.max_depth,
        random_state=args.random_state,
        n_jobs=-1,
    )
    model.fit(X_train, y_train)

    preds = model.predict(X_test)
    mae = mean_absolute_error(y_test, preds)
    r2 = r2_score(y_test, preds)
    print(f"Eval -- MAE: {mae:.4f}  R^2: {r2:.4f}")

    # Persist model + metadata
    os.makedirs(args.model_dir, exist_ok=True)
    joblib.dump(model, os.path.join(args.model_dir, "model.joblib"))
    with open(os.path.join(args.model_dir, "feature_columns.json"), "w") as f:
        json.dump({"features": FEATURE_COLUMNS, "target": TARGET_COLUMN}, f)

    # Metrics for SageMaker to surface
    os.makedirs(args.output_data_dir, exist_ok=True)
    with open(os.path.join(args.output_data_dir, "metrics.json"), "w") as f:
        json.dump({"mae": mae, "r2": r2, "rows_total": len(df)}, f)

    print(f"Saved model to {args.model_dir}/model.joblib")


def model_fn(model_dir):
    """Inference container hook - called by sagemaker-inference."""
    return joblib.load(os.path.join(model_dir, "model.joblib"))


def input_fn(request_body, content_type):
    """Inference input: accept CSV or JSON list of feature rows."""
    import io
    if content_type == "application/json":
        data = json.loads(request_body)
        if isinstance(data, dict) and "instances" in data:
            data = data["instances"]
        return pd.DataFrame(data, columns=FEATURE_COLUMNS)
    if content_type == "text/csv":
        return pd.read_csv(io.StringIO(request_body), header=None, names=FEATURE_COLUMNS)
    raise ValueError(f"Unsupported content type: {content_type}")


def predict_fn(input_df, model):
    return model.predict(input_df).tolist()


def output_fn(prediction, accept):
    if accept == "text/csv":
        return "\n".join(str(p) for p in prediction), "text/csv"
    return json.dumps({"predictions": prediction}), "application/json"


if __name__ == "__main__":
    main()
