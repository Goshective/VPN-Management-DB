SELECT
    u.username,
    ps.slot_number,
    s.name AS server,
    si.ip_address,
    pa.protocol,
    pa.port_number,
    pa.assigned_at,
    pa.released_at
FROM port_assignments pa
JOIN port_slots ps ON ps.id = pa.slot_id
JOIN users u ON u.id = ps.user_id
JOIN server_ips si ON si.id = pa.server_ip_id
JOIN servers s ON s.id = si.server_id
WHERE u.username = 'alice'
ORDER BY pa.assigned_at, ps.slot_number;
