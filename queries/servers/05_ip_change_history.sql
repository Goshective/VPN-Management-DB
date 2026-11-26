SELECT
    s.name AS server,
    old_ip.ip_address AS previous_ip,
    new_ip.ip_address AS new_ip,
    e.changed_at,
    e.affected_assignments
FROM server_ip_change_events e
JOIN servers s ON s.id = e.server_id
JOIN server_ips old_ip ON old_ip.id = e.old_server_ip_id
JOIN server_ips new_ip ON new_ip.id = e.new_server_ip_id
ORDER BY e.changed_at DESC;
