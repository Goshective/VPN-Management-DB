SET TIME ZONE 'UTC';

SELECT u.username,
       date_trunc('month', (t.interval_end - INTERVAL '1 microsecond') AT TIME ZONE 'UTC') AS month_utc,
       SUM(t.upload_bytes) AS upload_bytes,
       SUM(t.download_bytes) AS download_bytes,
       SUM(t.upload_bytes::numeric + t.download_bytes) AS total_bytes,
       COUNT(*) AS sample_count
FROM v_traffic t
JOIN users u ON u.id = t.user_id
WHERE u.username LIKE 'sim5_%'
  AND t.interval_end > '2025-01-01'::timestamptz
  AND t.interval_end <= '2025-04-01'::timestamptz
GROUP BY u.id, u.username, month_utc
ORDER BY u.username, month_utc;
