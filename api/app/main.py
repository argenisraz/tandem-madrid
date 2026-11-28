"""Tandem Madrid API: language-exchange profiles for international students.

All configuration comes from environment variables, and logs go to stdout as JSON,
so the same image runs locally (Compose) and in the cloud (Container Apps).
"""

import json
import logging
import os
import sys
import time
from contextlib import asynccontextmanager

from fastapi import FastAPI, HTTPException, Response
from fastapi.middleware.cors import CORSMiddleware
from psycopg.rows import dict_row
from psycopg_pool import ConnectionPool
from pydantic import BaseModel, Field


class JsonFormatter(logging.Formatter):
    def format(self, record: logging.LogRecord) -> str:
        return json.dumps({"time": self.formatTime(record), "level": record.levelname, "msg": record.getMessage()})


handler = logging.StreamHandler(sys.stdout)
handler.setFormatter(JsonFormatter())
logging.basicConfig(level=logging.INFO, handlers=[handler])
log = logging.getLogger("api")

DB_URL = os.getenv("DB_URL")
if not DB_URL:
    log.error("DB_URL is required")
    sys.exit(1)

APP_MESSAGE = os.getenv("APP_MESSAGE", "Find your tandem partner in Madrid")
APP_VERSION = os.getenv("APP_VERSION", "dev")
CORS_ORIGIN = os.getenv("CORS_ORIGIN", "http://localhost:3000")

SCHEMA = """
CREATE TABLE IF NOT EXISTS profiles (
    id         SERIAL PRIMARY KEY,
    name       TEXT NOT NULL,
    country    TEXT NOT NULL,
    offers     TEXT NOT NULL,
    wants      TEXT NOT NULL,
    about      TEXT NOT NULL DEFAULT '',
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
)
"""

pool = ConnectionPool(DB_URL, min_size=1, max_size=5, open=False, kwargs={"row_factory": dict_row})


def init_db(attempts: int = 10) -> None:
    # The database can start after the API (Compose, or a cold managed server): retry for a while.
    for attempt in range(1, attempts + 1):
        try:
            with pool.connection() as conn:
                conn.execute(SCHEMA)
            log.info("database ready")
            return
        except Exception as exc:
            log.warning(f"database not ready (attempt {attempt}/{attempts}): {exc}")
            time.sleep(3)
    raise RuntimeError("could not reach the database")


@asynccontextmanager
async def lifespan(_: FastAPI):
    pool.open()
    init_db()
    log.info(f"starting API version={APP_VERSION}")
    yield
    log.info("shutting down")
    pool.close()


app = FastAPI(title="Tandem Madrid API", lifespan=lifespan)
app.add_middleware(CORSMiddleware, allow_origins=[CORS_ORIGIN], allow_methods=["GET", "POST"], allow_headers=["*"])


class ProfileIn(BaseModel):
    name: str = Field(min_length=1, max_length=60)
    country: str = Field(min_length=1, max_length=60)
    offers: str = Field(min_length=2, max_length=30, description="Language you can teach")
    wants: str = Field(min_length=2, max_length=30, description="Language you want to practise")
    about: str = Field(default="", max_length=280)


def normalise(language: str) -> str:
    return language.strip().lower()


@app.get("/livez")
def livez():
    return {"status": "alive"}


@app.get("/readyz")
def readyz(response: Response):
    # Ready only if the database answers: otherwise the platform should stop sending traffic here.
    try:
        with pool.connection() as conn:
            conn.execute("SELECT 1")
        return {"status": "ready"}
    except Exception:
        response.status_code = 503
        return {"status": "database unavailable"}


@app.get("/api/message")
def message():
    return {"message": APP_MESSAGE, "version": APP_VERSION}


@app.get("/api/profiles")
def list_profiles():
    with pool.connection() as conn:
        return conn.execute("SELECT * FROM profiles ORDER BY created_at DESC LIMIT 100").fetchall()


@app.post("/api/profiles", status_code=201)
def create_profile(profile: ProfileIn):
    with pool.connection() as conn:
        row = conn.execute(
            "INSERT INTO profiles (name, country, offers, wants, about) VALUES (%s, %s, %s, %s, %s) RETURNING *",
            (profile.name.strip(), profile.country.strip(), normalise(profile.offers), normalise(profile.wants), profile.about.strip()),
        ).fetchone()
    log.info(f"profile created id={row['id']} offers={row['offers']} wants={row['wants']}")
    return row


@app.get("/api/profiles/{profile_id}/matches")
def matches(profile_id: int):
    # A match teaches what I want to learn, and wants to learn what I teach.
    with pool.connection() as conn:
        me = conn.execute("SELECT * FROM profiles WHERE id = %s", (profile_id,)).fetchone()
        if me is None:
            raise HTTPException(status_code=404, detail="profile not found")
        return conn.execute(
            "SELECT * FROM profiles WHERE offers = %s AND wants = %s AND id <> %s ORDER BY created_at DESC",
            (me["wants"], me["offers"], profile_id),
        ).fetchall()
