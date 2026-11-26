SELECT
    s.name AS server,
    si.ip_address,
    COUNT(pa.id) AS active_assignments,
    s.max_active_ports,
    s.max_active_ports - COUNT(pa.id)
        AS remaining_capacity
FROM servers s
JOIN server_ips si
    ON si.server_id = s.id
   AND tstzrange(
       si.valid_from, si.valid_to, '[)'
       @> NOW()
LEFT JOIN port_assignments pa
    ON pa.server_ip_id = si.id
   AND tstzrange(
       pa.assigned_at, pa.released_at, '[)'
       @> NOW()
GROUP BY s.id, si.id
ORDER BY active_assignments DESC;
