SELECT
    s.name AS server_name,
    si.ip_address,
    si.valid_from,
    si.valid_to
FROM server_ips si
JOIN servers s ON s.id = si.server_id
WHERE s.name = 'nl-01'
ORDER BY si.valid_from DESC;
