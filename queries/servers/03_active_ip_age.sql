SELECT
    s.name AS server,
    si.ip_address,
    si.valid_from,
    NOW() - si.valid_from AS ip_age,
    COUNT(pa.id) AS active_assignments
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
ORDER BY si.valid_from;
