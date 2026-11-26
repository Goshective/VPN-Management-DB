-- Phase 4: Atomic IP replacement and audit history.
-- Prerequisites: migrations 001 and 002, including btree_gist.

CREATE TABLE server_ip_change_events (
    id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    server_id BIGINT NOT NULL REFERENCES servers(id) ON DELETE RESTRICT,
    old_server_ip_id BIGINT NOT NULL REFERENCES server_ips(id) ON DELETE RESTRICT,
    new_server_ip_id BIGINT NOT NULL UNIQUE REFERENCES server_ips(id) ON DELETE RESTRICT,
    changed_at TIMESTAMPTZ NOT NULL,
    affected_assignments INTEGER NOT NULL CHECK (affected_assignments >= 0)
);

CREATE INDEX idx_ip_change_events_server_time
    ON server_ip_change_events(server_id, changed_at);

CREATE OR REPLACE FUNCTION change_server_ip(
    p_server_id BIGINT,
    p_new_ip INET,
    p_effective_at TIMESTAMPTZ DEFAULT NOW()
)
RETURNS BIGINT
LANGUAGE plpgsql
AS $$
DECLARE
    v_old_ip_id BIGINT;
    v_old_address INET;
    v_old_valid_from TIMESTAMPTZ;
    v_new_ip_id BIGINT;
    v_affected INTEGER;
BEGIN
    IF p_new_ip IS NULL OR p_effective_at IS NULL THEN
        RAISE EXCEPTION 'New IP and effective time are required';
    END IF;

    IF masklen(p_new_ip) <>
       (CASE family(p_new_ip)
           WHEN 4 THEN 32
           WHEN 6 THEN 128
       END) THEN
        RAISE EXCEPTION 'Expected a host IP address, not a network';
    END IF;

    -- Disallow future scheduling. This function updates actual current state.
    IF p_effective_at > clock_timestamp() THEN
        RAISE EXCEPTION 'Future IP changes are not supported';
    END IF;

    -- All future assignment-changing operations must acquire this same lock.
    PERFORM 1 FROM servers WHERE id = p_server_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Server % does not exist', p_server_id;
    END IF;

    -- The open-ended IP record is the current IP in this MVP.
    SELECT id, ip_address, valid_from
      INTO v_old_ip_id, v_old_address, v_old_valid_from
      FROM server_ips
     WHERE server_id = p_server_id
       AND valid_to IS NULL
     FOR UPDATE;

    IF v_old_ip_id IS NULL THEN
        RAISE EXCEPTION 'Server % has no current IP', p_server_id;
    END IF;

    IF p_effective_at <= v_old_valid_from THEN
        RAISE EXCEPTION 'Change time must be after current IP start';
    END IF;

    IF v_old_address = p_new_ip THEN
        RAISE EXCEPTION 'Server already uses IP %', p_new_ip;
    END IF;

    -- Never rewrite a period that already contains future-dated history.
    IF EXISTS (
        SELECT 1
          FROM port_assignments
         WHERE server_ip_id = v_old_ip_id
           AND assigned_at >= p_effective_at
    ) OR EXISTS (
        SELECT 1
          FROM port_assignments
         WHERE server_ip_id = v_old_ip_id
           AND released_at IS NOT NULL
           AND released_at > p_effective_at
    ) THEN
        RAISE EXCEPTION 'IP change would invalidate assignment history';
    END IF;

    -- Close old IP; any exclusion/check violation rolls back the transaction.
    UPDATE server_ips
       SET valid_to = p_effective_at
     WHERE id = v_old_ip_id;

    INSERT INTO server_ips (server_id, ip_address, valid_from)
    VALUES (p_server_id, p_new_ip, p_effective_at)
    RETURNING id INTO v_new_ip_id;

    -- Preserve slot, protocol and numeric port; only IP binding changes.
    WITH closed AS (
        UPDATE port_assignments
           SET released_at = p_effective_at
         WHERE server_ip_id = v_old_ip_id
           AND released_at IS NULL
        RETURNING slot_id, protocol, port_number
    )
    INSERT INTO port_assignments (
        slot_id, server_ip_id, protocol, port_number, assigned_at
    )
    SELECT slot_id, v_new_ip_id, protocol, port_number, p_effective_at
      FROM closed;

    GET DIAGNOSTICS v_affected = ROW_COUNT;

    INSERT INTO server_ip_change_events (
        server_id, old_server_ip_id, new_server_ip_id,
        changed_at, affected_assignments
    )
    VALUES (
        p_server_id, v_old_ip_id, v_new_ip_id,
        p_effective_at, v_affected
    );

    RETURN v_new_ip_id;
END;
$$;
