#!/usr/bin/env bash
set -euo pipefail

# Initializes shared homelab roles, databases, and observability extensions.
# Runs automatically on first PostgreSQL data directory initialization.

FORGEJO_PASS="$(tr -d '\n' < /run/secrets/forgejo_db_password)"
ALLOY_PASS="$(tr -d '\n' < /run/secrets/alloy_db_password)"

psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" <<-EOSQL
    CREATE EXTENSION IF NOT EXISTS pg_stat_statements;

    CREATE ROLE alloy_monitor WITH LOGIN PASSWORD '${ALLOY_PASS}';
    GRANT pg_monitor TO alloy_monitor;

    -- Reserve the admin 'postgres' database strictly for admin & monitoring
    REVOKE CONNECT ON DATABASE postgres FROM PUBLIC;
    GRANT CONNECT ON DATABASE postgres TO alloy_monitor;

    CREATE ROLE forgejo WITH LOGIN PASSWORD '${FORGEJO_PASS}';
    CREATE DATABASE forgejo OWNER forgejo ENCODING 'UTF8';
EOSQL

psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "forgejo" <<-EOSQL
    CREATE EXTENSION IF NOT EXISTS pg_stat_statements;
EOSQL
