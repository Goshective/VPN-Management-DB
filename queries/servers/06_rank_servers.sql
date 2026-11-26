-- Diagnostic ranking at a historical completed-hour snapshot.
WITH params AS (SELECT '2025-03-15 12:00:00+00'::timestamptz AS as_of),
active_ips AS (
    SELECT s.id AS server_id, s.name, s.region, s.enabled,
           s.max_active_ports, s.capacity_bytes_hour, si.id AS server_ip_id
    FROM servers s JOIN server_ips si ON si.server_id = s.id CROSS JOIN params p
    WHERE tstzrange(si.valid_from, si.valid_to, '[)') @> p.as_of
), occupied AS (
    SELECT si.server_id, COUNT(pa.id) AS active_ports
    FROM server_ips si JOIN port_assignments pa ON pa.server_ip_id = si.id CROSS JOIN params p
    WHERE tstzrange(pa.assigned_at, pa.released_at, '[)') @> p.as_of
    GROUP BY si.server_id
), recent AS (
    SELECT t.server_id, SUM(t.upload_bytes::numeric + t.download_bytes) AS bytes_1h,
           COUNT(*) AS samples_1h
    FROM v_traffic t CROSS JOIN params p
    WHERE t.interval_end > p.as_of - INTERVAL '1 hour' AND t.interval_end <= p.as_of
    GROUP BY t.server_id
)
SELECT a.name, a.region, COALESCE(o.active_ports, 0) AS active_ports,
       a.max_active_ports, COALESCE(r.bytes_1h, 0) AS recorded_bytes_1h,
       COALESCE(r.samples_1h, 0) AS sample_count,
       ROUND(100 * COALESCE(r.bytes_1h, 0) / a.capacity_bytes_hour, 2) AS observed_utilization_pct,
       CASE WHEN COALESCE(o.active_ports, 0) = 0 THEN 'empty'
            WHEN COALESCE(r.samples_1h, 0)::numeric >= 0.8 * COALESCE(o.active_ports, 0) THEN 'usable'
            ELSE 'insufficient' END AS telemetry_status,
       ROUND(100 * COALESCE(o.active_ports, 0)::numeric / a.max_active_ports, 2) AS port_utilization_pct
FROM active_ips a LEFT JOIN occupied o ON o.server_id = a.server_id
LEFT JOIN recent r ON r.server_id = a.server_id
WHERE a.enabled
ORDER BY telemetry_status, observed_utilization_pct, port_utilization_pct, a.name;
