-- Phase 6: Traffic measurements and analytics

-- 1. Traffic measurements

CREATE TABLE traffic_records (
    id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    assignment_id BIGINT NOT NULL
        REFERENCES port_assignments(id) ON DELETE RESTRICT,

    interval_start TIMESTAMPTZ NOT NULL,
    interval_end TIMESTAMPTZ NOT NULL,

    upload_bytes BIGINT NOT NULL,
    download_bytes BIGINT NOT NULL,

    CONSTRAINT traffic_valid_interval
        CHECK (interval_end > interval_start),

    CONSTRAINT traffic_upload_nonnegative
        CHECK (upload_bytes >= 0),

    CONSTRAINT traffic_download_nonnegative
        CHECK (download_bytes >= 0),

    CONSTRAINT traffic_unique_start
        UNIQUE (assignment_id, interval_start),

    CONSTRAINT traffic_no_overlap
        EXCLUDE USING gist (
            assignment_id WITH =,
            tstzrange(
                interval_start,
                interval_end,
                '[)'
            ) WITH &&
        )
);

-- 2. Validate measurement boundaries.

CREATE OR REPLACE FUNCTION validate_traffic_interval()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_start TIMESTAMPTZ;
    v_end TIMESTAMPTZ;
BEGIN
    SELECT assigned_at, released_at
    INTO v_start, v_end
    FROM port_assignments
    WHERE id = NEW.assignment_id
    FOR SHARE;

    IF NOT FOUND THEN
        RAISE EXCEPTION
            'Assignment % does not exist',
            NEW.assignment_id;
    END IF;

    IF NEW.interval_start < v_start
       OR (
           v_end IS NOT NULL
           AND NEW.interval_end > v_end
       ) THEN
        RAISE EXCEPTION
            'Traffic interval is outside assignment validity';
    END IF;

    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_validate_traffic_interval
BEFORE INSERT OR UPDATE ON traffic_records
FOR EACH ROW
EXECUTE FUNCTION validate_traffic_interval();


-- 3. Prevent assignment updates from invalidating
-- existing traffic measurements.

CREATE OR REPLACE FUNCTION protect_assignment_traffic()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF EXISTS (
        SELECT 1
        FROM traffic_records tr
        WHERE tr.assignment_id = NEW.id
          AND (
              tr.interval_start < NEW.assigned_at
              OR (
                  NEW.released_at IS NOT NULL
                  AND tr.interval_end > NEW.released_at
              )
          )
    ) THEN
        RAISE EXCEPTION
            'Assignment update would invalidate traffic';
    END IF;

    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_protect_assignment_traffic
BEFORE UPDATE OF assigned_at, released_at
ON port_assignments
FOR EACH ROW
EXECUTE FUNCTION protect_assignment_traffic();


-- 4. Indexes

CREATE INDEX idx_traffic_interval_end
    ON traffic_records(interval_end);

CREATE INDEX idx_traffic_assignment_end
    ON traffic_records(assignment_id, interval_end);


-- 5. Analytics view

CREATE VIEW v_traffic AS
SELECT
    tr.id,
    ps.user_id,
    pa.slot_id,
    pa.id AS assignment_id,
    si.server_id,
    tr.interval_start,
    tr.interval_end,
    tr.upload_bytes,
    tr.download_bytes
FROM traffic_records tr
JOIN port_assignments pa
    ON pa.id = tr.assignment_id
JOIN port_slots ps
    ON ps.id = pa.slot_id
JOIN server_ips si
    ON si.id = pa.server_ip_id;
