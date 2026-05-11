import os
from contextlib import contextmanager

import psycopg2
from psycopg2.pool import ThreadedConnectionPool


connection_kwargs = {
    "host": os.environ["DB_HOST"],
    "port": int(os.getenv("DB_PORT", "5432")),
    "dbname": os.environ["DB_NAME"],
    "user": os.environ["DB_USER"],
    "password": os.environ["DB_PASSWORD"],
    "sslmode": os.getenv("DB_SSLMODE", "require"),
}

pool = ThreadedConnectionPool(
    minconn=int(os.getenv("DB_POOL_MIN", "1")),
    maxconn=int(os.getenv("DB_POOL_MAX", "10")),
    **connection_kwargs,
)

class LegacyConnection:
    def __init__(self):
        self._conn = None

    def _get(self):
        if self._conn is None or self._conn.closed:
            self._conn = psycopg2.connect(**connection_kwargs)
        return self._conn

    def cursor(self):
        return self._get().cursor()

    def commit(self):
        self._get().commit()

    def rollback(self):
        self._get().rollback()

    def close(self):
        if self._conn is not None:
            self._conn.close()


# Compatibility for the existing one-shot worker scripts in app/services.
conn = LegacyConnection()


@contextmanager
def db_cursor(commit: bool = False):
    conn = pool.getconn()
    cur = conn.cursor()
    try:
        yield cur
        if commit:
            conn.commit()
        else:
            conn.rollback()
    except Exception:
        conn.rollback()
        raise
    finally:
        cur.close()
        pool.putconn(conn)


print("DB pool connected")
