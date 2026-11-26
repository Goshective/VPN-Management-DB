import os

import psycopg
from dotenv import load_dotenv

load_dotenv()


def connect():
    return psycopg.connect(
        host=os.getenv("DB_HOST", "localhost"),
        port=os.getenv("DB_PORT", "5432"),
        dbname=os.getenv("DB_NAME", "vpn_db"),
        user=os.getenv("DB_USER", "vpn_admin"),
        password=os.getenv("DB_PASSWORD"),
    )
