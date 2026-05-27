"""
Glue Job 1: clean raw sensor CSV.

Inputs (Glue args):
    --RAW_BUCKET      raw csv bucket
    --CLEANED_BUCKET  destination for cleaned csv
    --SOURCE_KEY      (optional) specific s3 key to process; if absent, scan whole prefix

Steps:
    1. Read csv from s3://RAW_BUCKET/{SOURCE_KEY or uploads/}
    2. Cast timestamp + numeric columns
    3. Drop rows with null sensor_id or null timestamp
    4. Deduplicate on (sensor_id, timestamp)
    5. Clip outrageous values (defensive)
    6. Write back as csv to s3://CLEANED_BUCKET/cleaned/<run_id>/
    7. Push the cleaned prefix path into the job's output for the next job to consume
"""
import sys
from awsglue.transforms import *
from awsglue.utils import getResolvedOptions
from pyspark.context import SparkContext
from awsglue.context import GlueContext
from awsglue.job import Job
from pyspark.sql import functions as F
from pyspark.sql.types import (
    StructType, StructField, StringType,
    DoubleType, TimestampType
)
from datetime import datetime

OPTIONAL_ARGS = ["SOURCE_KEY"]

# Resolve required args first; SOURCE_KEY is optional and pulled separately
args = getResolvedOptions(sys.argv, ["JOB_NAME", "RAW_BUCKET", "CLEANED_BUCKET"])
source_key = None
if "--SOURCE_KEY" in sys.argv:
    source_key = getResolvedOptions(sys.argv, ["SOURCE_KEY"])["SOURCE_KEY"]

raw_bucket = args["RAW_BUCKET"]
cleaned_bucket = args["CLEANED_BUCKET"]

sc = SparkContext()
glueContext = GlueContext(sc)
spark = glueContext.spark_session
job = Job(glueContext)
job.init(args["JOB_NAME"], args)

# ---------------------------------------------------------------------------
# Build input path
# ---------------------------------------------------------------------------
if source_key:
    input_path = f"s3://{raw_bucket}/{source_key}"
else:
    input_path = f"s3://{raw_bucket}/uploads/"

print(f"Reading from {input_path}")

# Explicit schema = predictable types + faster than inferSchema
schema = StructType([
    StructField("sensor_id",   StringType(), True),
    StructField("timestamp",   StringType(), True),
    StructField("temperature", DoubleType(), True),
    StructField("humidity",    DoubleType(), True),
    StructField("pressure",    DoubleType(), True),
    StructField("vibration",   DoubleType(), True),
    StructField("voltage",     DoubleType(), True),
    StructField("current",     DoubleType(), True),
    StructField("rpm",         DoubleType(), True),
    StructField("status",      StringType(), True),
])

df = (
    spark.read
    .option("header", "true")
    .schema(schema)
    .csv(input_path)
)

print(f"Raw row count: {df.count()}")

# ---------------------------------------------------------------------------
# Cleaning
# ---------------------------------------------------------------------------
df = df.withColumn("timestamp", F.to_timestamp("timestamp"))

df = df.filter(F.col("sensor_id").isNotNull() & F.col("timestamp").isNotNull())

df = df.dropDuplicates(["sensor_id", "timestamp"])

# Defensive clipping - sensor world rarely has values outside these bounds
df = df.withColumn("temperature", F.when(F.col("temperature").between(-50, 200), F.col("temperature")))
df = df.withColumn("humidity",    F.when(F.col("humidity").between(0, 100), F.col("humidity")))
df = df.withColumn("voltage",     F.when(F.col("voltage").between(0, 1000), F.col("voltage")))

# Drop rows that ended up with all-null sensor readings after clipping
df = df.dropna(
    how="all",
    subset=["temperature", "humidity", "pressure", "vibration", "voltage", "current", "rpm"]
)

# Add run-id partitioning column for downstream observability
run_id = datetime.utcnow().strftime("%Y%m%d-%H%M%S")
df = df.withColumn("ingest_run", F.lit(run_id))

print(f"Cleaned row count: {df.count()}")

# ---------------------------------------------------------------------------
# Write
# ---------------------------------------------------------------------------
output_path = f"s3://{cleaned_bucket}/cleaned/{run_id}/"
print(f"Writing cleaned csv to {output_path}")

(
    df.coalesce(1)
      .write
      .mode("overwrite")
      .option("header", "true")
      .csv(output_path)
)

print(f"Job 1 done. run_id={run_id}")
job.commit()
