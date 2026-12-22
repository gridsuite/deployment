#!/bin/bash
# Local test: runs migrate_nad_panels_to_nad_configs.sql twice, the second run must change nothing.
# Locally studyconfig and diagram are two databases: they are linked as two schemas of the postgres database.
# Usage: ./migrate_nad_panels_to_nad_configs_locally.sh [postgres container, default gridstudy-postgres-1]
set -e
container=${1:-gridstudy-postgres-1}
script=$(dirname "$0")/migrate_nad_panels_to_nad_configs.sql
psql() { docker exec -i "$container" psql -U postgres -v ON_ERROR_STOP=1 "$@"; }

psql --single-transaction <<'SQL'
create extension postgres_fdw;
create server studyconfig foreign data wrapper postgres_fdw options (dbname 'studyconfig');
create server diagram foreign data wrapper postgres_fdw options (dbname 'diagram');
create user mapping for postgres server studyconfig options (user 'postgres');
create user mapping for postgres server diagram options (user 'postgres');
create schema studyconfig;
create schema diagram;
import foreign schema public from server studyconfig into studyconfig;
import foreign schema public from server diagram into diagram;
SQL
trap "psql -c 'drop extension postgres_fdw cascade' -c 'drop schema studyconfig, diagram'" EXIT

psql < "$script"
psql < "$script"
