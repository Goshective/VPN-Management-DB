from pathlib import Path
from db import connect


PROJECT_ROOT = Path(__file__).resolve().parent.parent
MIGRATIONS_DIR = PROJECT_ROOT / "migrations"


def main():
    migrations = sorted(MIGRATIONS_DIR.glob("*.sql"))

    with connect() as conn:
        with conn.cursor() as cur:
            cur.execute("""
                CREATE TABLE IF NOT EXISTS schema_migrations (
                    filename TEXT PRIMARY KEY,
                    applied_at TIMESTAMPTZ NOT NULL
                        DEFAULT NOW()
                )
            """)

    for migration in migrations:
        with connect() as conn:
            with conn.cursor() as cur:
                cur.execute(
                    """
                    SELECT 1
                    FROM schema_migrations
                    WHERE filename = %s
                    """,
                    (migration.name,),
                )

                if cur.fetchone():
                    print(f"SKIP  {migration.name}")
                    continue

                print(f"APPLY {migration.name}")

                cur.execute(migration.read_text())

                cur.execute(
                    """
                    INSERT INTO schema_migrations (filename)
                    VALUES (%s)
                    """,
                    (migration.name,),
                )

        print(f"DONE  {migration.name}")


if __name__ == "__main__":
    main()
