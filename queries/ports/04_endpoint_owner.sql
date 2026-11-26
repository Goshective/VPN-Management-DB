WITH lookup AS (
    SELECT
        '203.0.113.10'::inet AS ip,
        'tcp'::text AS protocol,
        20001::integer AS port,
        CURRENT_TIMESTAMP AS at_time
)
SELECT
    u.username,
    ps.slot_number,
    s.name AS server,
    si.ip_address,
    pa.protocol,
    pa.port_number,
    pa.assigned_at,
    pa.released_at
FROM lookup l
JOIN server_ips si
    ON si.ip_address = l.ip
JOIN servers s
    ON s.id = si.server_id
JOIN port_assignments pa
    ON pa.server_ip_id = si.id
JOIN port_slots ps
    ON ps.id = pa.slot_id
JOIN users u
    ON u.id = ps.user_id
WHERE pa.protocol = l.protocol
  AND pa.port_number = l.port
  AND tstzrange(
      pa.assigned_at, pa.released_at, '[)'
      @> l.at_time;
