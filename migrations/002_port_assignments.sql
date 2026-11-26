
-- Phase 3: Configurations and IP-driven assignments

-- Remove the obsolete server rotation interval.
ALTER TABLE servers
    DROP COLUMN rotation_days;

-- Each user can have multiple persistent configurations.
CREATE TABLE port_slots (
    id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    user_id BIGINT NOT NULL
        REFERENCES users(id) ON DELETE RESTRICT,

    slot_number INTEGER NOT NULL
        CHECK (slot_number > 0),

    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    retired_at TIMESTAMPTZ,

    CONSTRAINT unique_user_slot
        UNIQUE (user_id, slot_number),

    CONSTRAINT valid_slot_retirement
        CHECK (
            retired_at IS NULL
            OR retired_at >= created_at
        )
);

-- Historical IP/port assignments for configurations.
CREATE TABLE port_assignments (
    id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    slot_id BIGINT NOT NULL
        REFERENCES port_slots(id) ON DELETE RESTRICT,

    server_ip_id BIGINT NOT NULL
        REFERENCES server_ips(id) ON DELETE RESTRICT,

    protocol TEXT NOT NULL
        CHECK (protocol IN ('tcp', 'udp')),

    port_number INTEGER NOT NULL
        CHECK (port_number BETWEEN 1 AND 65535),

    assigned_at TIMESTAMPTZ NOT NULL,
    released_at TIMESTAMPTZ,

    CONSTRAINT valid_assignment_period
        CHECK (
            released_at IS NULL
            OR released_at > assigned_at
        ),

    -- A configuration cannot have overlapping assignments.
    CONSTRAINT slot_assignment_no_overlap
        EXCLUDE USING gist (
            slot_id WITH =,
            tstzrange(
                assigned_at,
                released_at,
                '[)'
            ) WITH &&
        ),

    -- A physical endpoint cannot be assigned twice
    -- during overlapping time periods.
    CONSTRAINT endpoint_assignment_no_overlap
        EXCLUDE USING gist (
            server_ip_id WITH =,
            protocol WITH =,
            port_number WITH =,
            tstzrange(
                assigned_at,
                released_at,
                '[)'
            ) WITH &&
        )
);

CREATE INDEX idx_port_slots_user
    ON port_slots(user_id);

CREATE INDEX idx_port_assignments_slot
    ON port_assignments(slot_id, assigned_at);

CREATE INDEX idx_port_assignments_active_server_ip
    ON port_assignments(server_ip_id)
    WHERE released_at IS NULL;
