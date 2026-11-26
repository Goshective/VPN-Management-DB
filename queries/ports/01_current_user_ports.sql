SELECT
    u.username,
    ps.slot_number,
    s.name AS server,
    si.ip_address,
    pa.protocol,
    pa.port_number,
    pa.assigned_at,
    pa.released_at
FROM users u
JOIN port_slots ps ON ps.user_id = u.id
JOIN port_assignments pa ON pa.slot_id = ps.id
JOIN server_ips si ON si.id = pa.server_ip_id
JOIN servers s ON s.id = si.server_id
WHERE u.username = 'alice'
  AND tstzrange(
      ps.created_at, ps.retired_at, '[)'
      @> NOW()
  AND tstzrange(
      pa.assigned_at, pa.released_at, '[)'
      @> NOW()
ORDER BY ps.slot_number;
