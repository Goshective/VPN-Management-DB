SET TIME ZONE 'UTC';

WITH params AS (
    SELECT '2025-03-15 12:00:00+00'::timestamptz AS as_of
), recent AS (
    SELECT t.server_id,
           SUM(t.upload_bytes::numeric + t.download_bytes) AS bytes_1h,
           COUNT(*) AS sample_count
    FROM v_traffic t
    CROSS JOIN params p
    WHERE t.interval_end > p.as_of - INTERVAL '1 hour'
      AND t.interval_end <= p.as_of
    GROUP BY t.server_id
)
SELECT s.name, s.region,
       COALESCE(r.bytes_1h, 0) AS bytes_1h,
       s.capacity_bytes_hour,
       ROUND(100 * COALESCE(r.bytes_1h, 0) / s.capacity_bytes_hour, 2) AS utilization_percent,
       COALESCE(r.sample_count, 0) AS sample_count
FROM servers s
LEFT JOIN recent r ON r.server_id = s.id
WHERE s.name LIKE 'sim5_%'
ORDER BY utilization_percent DESC;
