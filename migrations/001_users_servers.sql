CREATE EXTENSION IF NOT EXISTS btree_gist;

CREATE TABLE users (
    id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    username TEXT NOT NULL UNIQUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deactivated_at TIMESTAMPTZ,

    CONSTRAINT users_deactivation_valid
        CHECK (
            deactivated_at IS NULL
            OR deactivated_at >= created_at
        )
);

CREATE TABLE servers (
    id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name TEXT NOT NULL UNIQUE,
    provider TEXT NOT NULL,
    region TEXT NOT NULL,

    rotation_days INTEGER NOT NULL
        CHECK (rotation_days > 0),

    capacity_bytes_hour BIGINT NOT NULL
        CHECK (capacity_bytes_hour > 0),

    max_active_ports INTEGER NOT NULL
        CHECK (max_active_ports > 0),

    enabled BOOLEAN NOT NULL DEFAULT TRUE
);

CREATE TABLE server_ips (
    id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    server_id BIGINT NOT NULL
        REFERENCES servers(id) ON DELETE RESTRICT,

    ip_address INET NOT NULL,
    valid_from TIMESTAMPTZ NOT NULL,
    valid_to TIMESTAMPTZ,

    CONSTRAINT server_ip_valid_period
        CHECK (
            valid_to IS NULL
            OR valid_to > valid_from
        ),

    CONSTRAINT server_ip_host_address
        CHECK (
            masklen(ip_address) =
            CASE family(ip_address)
                WHEN 4 THEN 32
                WHEN 6 THEN 128
            END
        ),

    CONSTRAINT server_ip_no_overlap
        EXCLUDE USING gist (
            server_id WITH =,
            tstzrange(valid_from, valid_to, '[)') WITH &&
        )
);

CREATE INDEX idx_server_ips_server
    ON server_ips(server_id);
