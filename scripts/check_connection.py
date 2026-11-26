from db import connect


def main():
    with connect() as conn:
        with conn.cursor() as cursor:
            cursor.execute("""
                SELECT
                    current_database(),
                    current_user,
                    version()
            """)

            database, user, version = cursor.fetchone()

            print(f"Database: {database}")
            print(f"User: {user}")
            print(f"PostgreSQL: {version.split(',')[0]}")


if __name__ == "__main__":
    main()
