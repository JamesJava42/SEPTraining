"""
Glue Job 2: convert cleaned csv to parquet.

Reads recursively from s3://CLEANED_BUCKET/cleaned/<run_id>/part-*.csv
and writes snappy parquet to s3://PARQUET_BUCKET/parquet/.
Uses explicit schema (no inference) because Spark in Glue 4.0 hits
"Unable to infer schema" when paths have nested directories.
"""
import sys
from awsglue.utils import getResolvedOptions
from pyspark.context import SparkContext
from awsglue.context import GlueContext
from awsglue.job import Job
from pyspark.sql.types import (
    StructType, StructField, StringType, DoubleType, TimestampType
)

args = getResolvedOptions(sys.argv, ["JOB_NAME", "CLEANED_BUCKET", "PARQUET_BUCKET"])
cleaned_bucket = args["CLEANED_BUCKET"]
parquet_bucket = args["PARQUET_BUCKET"]

sc = SparkContext()
glueContext = GlueContext(sc)
spark = glueContext.spark_session
job = Job(glueContext)
job.init(args["JOB_NAME"], args)

# Glob pattern - matches all part files under any cleaned/<run_id>/ subdir
input_path = f"s3://{cleaned_bucket}/cleaned/*/*.csv"
output_path = f"s3://{parquet_bucket}/parquet/"

print(f"Reading cleaned csv with glob {input_path}")

# Explicit schema avoids "Unable to infer schema" failures
schema = StructType([
    StructField("sensor_id",   StringType(),    True),
    StructField("timestamp",   TimestampType(), True),
    StructField("temperature", DoubleType(),    True),
    StructField("humidity",    DoubleType(),    True),
    StructField("pressure",    DoubleType(),    True),
    StructField("vibration",   DoubleType(),    True),
    StructField("voltage",     DoubleType(),    True),
    StructField("current",     DoubleType(),    True),
    StructField("rpm",         DoubleType(),    True),
    StructField("status",      StringType(),    True),
    StructField("ingest_run",  StringType(),    True),
])

df = (
    spark.read
    .option("header", "true")
    .schema(schema)
    .csv(input_path)
)

row_count = df.count()
print(f"Row count: {row_count}")
if row_count == 0:
    raise RuntimeError(f"Zero rows from {input_path}. Job 1 must have produced no output.")

# Drop rows with nulls in feature columns
feature_cols = ["temperature", "humidity", "pressure", "vibration", "voltage", "current", "rpm"]
df = df.dropna(subset=feature_cols)
print(f"Row count after dropna on features: {df.count()}")

df = df.withColumnRenamed("ingest_run", "ingest_run_id")

print(f"Writing parquet to {output_path}")
(
    df.write
      .mode("overwrite")
      .option("compression", "snappy")
      .parquet(output_path)
)

print("Job 2 done.")
job.commit()
