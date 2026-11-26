-- Phase 7: traffic-aware allocation of new user configurations.

CREATE OR REPLACE FUNCTION allocate_user_config(
    p_user_id BIGINT,
    p_protocol TEXT DEFAULT 'tcp',
    p_preferred_server_id BIGINT DEFAULT NULL
)
RETURNS BIGINT
LANGUAGE plpgsql
AS $$
DECLARE
    v_now TIMESTAMPTZ := clock_timestamp();
    v_complete_hour TIMESTAMPTZ;
    v_server_row RECORD;
    v_user_active BOOLEAN;
    v_server_id BIGINT;
    v_server_ip_id BIGINT;
    v_port INTEGER;
    v_slot_number INTEGER;
    v_slot_id BIGINT;
BEGIN
    IF p_protocol IS NULL OR p_protocol NOT IN ('tcp', 'udp') THEN
        RAISE EXCEPTION 'Protocol must be tcp or udp';
    END IF;

    SELECT deactivated_at IS NULL INTO v_user_active
    FROM users WHERE id = p_user_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Unknown user ID %', p_user_id;
    END IF;
    IF NOT v_user_active THEN
        RAISE EXCEPTION 'User % is deactivated', p_user_id;
    END IF;

    FOR v_server_row IN SELECT id FROM servers ORDER BY id LOOP
        PERFORM 1 FROM servers WHERE id = v_server_row.id FOR UPDATE;
    END LOOP;

    v_now := clock_timestamp();
    v_complete_hour := date_trunc('hour', v_now AT TIME ZONE 'UTC') AT TIME ZONE 'UTC';

    WITH active_ips AS (
        SELECT s.id AS server_id, si.id AS server_ip_id,
               s.max_active_ports, s.capacity_bytes_hour
        FROM servers s JOIN server_ips si ON si.server_id = s.id
        WHERE s.enabled
          AND (p_preferred_server_id IS NULL OR s.id = p_preferred_server_id)
          AND tstzrange(si.valid_from, si.valid_to, '[)') @> v_now
    ), occupied AS (
        SELECT si.server_id, COUNT(pa.id)::integer AS active_ports
        FROM server_ips si JOIN port_assignments pa ON pa.server_ip_id = si.id
        WHERE tstzrange(pa.assigned_at, pa.released_at, '[)') @> v_now
        GROUP BY si.server_id
    ), recent AS (
        SELECT t.server_id,
               SUM(t.upload_bytes::numeric + t.download_bytes) AS bytes_1h,
               COUNT(*)::integer AS samples_1h
        FROM v_traffic t
        WHERE t.interval_end > v_complete_hour - INTERVAL '1 hour'
          AND t.interval_end <= v_complete_hour
        GROUP BY t.server_id
    ), candidates AS (
        SELECT a.*, COALESCE(o.active_ports, 0) AS active_ports,
               COALESCE(r.bytes_1h, 0) AS bytes_1h,
               COALESCE(r.samples_1h, 0) AS samples_1h,
               (COALESCE(o.active_ports, 0) = 0 OR
                COALESCE(r.samples_1h, 0)::numeric >= 0.8 * COALESCE(o.active_ports, 0)) AS telemetry_usable
        FROM active_ips a
        LEFT JOIN occupied o ON o.server_id = a.server_id
        LEFT JOIN recent r ON r.server_id = a.server_id
        WHERE COALESCE(o.active_ports, 0) < a.max_active_ports
    ), available AS (
        SELECT c.*, f.port_number
        FROM candidates c
        CROSS JOIN LATERAL (
            SELECT n AS port_number FROM generate_series(20000, 21000) AS n
            WHERE NOT EXISTS (
                SELECT 1 FROM port_assignments pa
                WHERE pa.server_ip_id = c.server_ip_id
                  AND pa.protocol = p_protocol AND pa.port_number = n
                  AND tstzrange(pa.assigned_at, pa.released_at, '[)') @> v_now
            ) ORDER BY n LIMIT 1
        ) f
    )
    SELECT a.server_id, a.server_ip_id, a.port_number
    INTO v_server_id, v_server_ip_id, v_port
    FROM available a
    ORDER BY CASE WHEN a.telemetry_usable THEN 0 ELSE 1 END,
             CASE WHEN a.telemetry_usable THEN a.bytes_1h / a.capacity_bytes_hour
                  ELSE a.active_ports::numeric / a.max_active_ports END,
             a.active_ports::numeric / a.max_active_ports, a.server_id
    LIMIT 1;

    IF v_server_id IS NULL THEN
        RAISE EXCEPTION 'No eligible server or free % port (preferred server: %)', p_protocol, p_preferred_server_id;
    END IF;

    SELECT COALESCE(MAX(slot_number), 0) + 1 INTO v_slot_number
    FROM port_slots WHERE user_id = p_user_id;
    INSERT INTO port_slots (user_id, slot_number, created_at)
    VALUES (p_user_id, v_slot_number, v_now) RETURNING id INTO v_slot_id;
    INSERT INTO port_assignments (slot_id, server_ip_id, protocol, port_number, assigned_at)
    VALUES (v_slot_id, v_server_ip_id, p_protocol, v_port, v_now);
    RETURN v_slot_id;
END;
$$;
