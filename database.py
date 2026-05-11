import os

import psycopg2

conn = psycopg2.connect(
    host=os.environ["DB_HOST"],
    port=int(os.getenv("DB_PORT", "5432")),
    dbname=os.environ["DB_NAME"],
    user=os.environ["DB_USER"],
    password=os.environ["DB_PASSWORD"],
    sslmode=os.getenv("DB_SSLMODE", "require"),
)

print("DB connected")
