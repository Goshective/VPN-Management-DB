"""Run a rollback-only allocation demo against sim5_user_001 and sim5_nl."""

from db import connect


def main():
    with connect() as conn:
        with conn.cursor() as cur:
            cur.execute("SELECT id FROM users WHERE username = 'sim5_user_001'")
            user = cur.fetchone()
            cur.execute("SELECT id FROM servers WHERE name = 'sim5_nl'")
            server = cur.fetchone()
            if user is None or server is None:
                raise RuntimeError("Required Phase 5 demo user/server was not found")

            with conn.transaction():
                cur.execute("SELECT allocate_user_config(%s, 'tcp', %s)", (user[0], server[0]))
                slot_id = cur.fetchone()[0]
                cur.execute(
                    """SELECT ps.slot_number, s.name, si.ip_address, pa.protocol, pa.port_number
                       FROM port_assignments pa JOIN port_slots ps ON ps.id = pa.slot_id
                       JOIN server_ips si ON si.id = pa.server_ip_id
                       JOIN servers s ON s.id = si.server_id WHERE ps.id = %s""",
                    (slot_id,),
                )
                print(cur.fetchone())
                raise RollBackDemo


class RollBackDemo(Exception):
    pass


if __name__ == "__main__":
    try:
        main()
    except RollBackDemo:
        print("Demo rolled back; no configuration was persisted.")
