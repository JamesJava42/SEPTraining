"""
Lambda handler. Loads model from S3 on cold start, caches it,
and predicts using plain numpy arrays (no pandas).
"""
import json
import os
import tempfile
import boto3
import joblib
import numpy as np

BUCKET    = os.environ["MODEL_BUCKET"]
MODEL_KEY = os.environ["MODEL_KEY"]

_MODEL_CACHE = None

def load_model():
    global _MODEL_CACHE
    if _MODEL_CACHE is None:
        s3 = boto3.client("s3")
        tmp_path = os.path.join(tempfile.gettempdir(), "alarm_model.joblib")
        s3.download_file(BUCKET, MODEL_KEY, tmp_path)
        _MODEL_CACHE = joblib.load(tmp_path)
    return _MODEL_CACHE


def lambda_handler(event, context):
    try:
        # API Gateway passes the body as a JSON string.
        body = event.get("body") or "{}"
        if isinstance(body, str):
            body = json.loads(body)

        bundle   = load_model()
        model    = bundle["model"]
        features = bundle["features"]

        # Build a 2D numpy array in the exact column order used at training.
        row = [float(body[f]) for f in features]
        X   = np.array([row])

        pred  = int(model.predict(X)[0])           # 1=normal, -1=anomaly
        score = float(model.score_samples(X)[0])   # lower = more anomalous

        return {
            "statusCode": 200,
            "headers": {"Content-Type": "application/json"},
            "body": json.dumps({
                "is_false_alarm": pred == -1,
                "raw_prediction": pred,
                "anomaly_score":  score,
                "input":          {f: row[i] for i, f in enumerate(features)},
            }),
        }
    except KeyError as e:
        return {
            "statusCode": 400,
            "body": json.dumps({"error": f"missing field: {str(e)}"}),
        }
    except Exception as e:
        return {
            "statusCode": 500,
            "body": json.dumps({"error": str(e)}),
        }