#!/usr/bin/env bash
# Creates the nerdz database like production (schema owned by postgres, site and API
# connect as nerdz), then applies the API migrations and the development seed.
set -euo pipefail
psql=(psql -v ON_ERROR_STOP=1 -q --username "$POSTGRES_USER")

"${psql[@]}" <<-EOSQL
    CREATE ROLE nerdz LOGIN PASSWORD 'nerdz';
    CREATE DATABASE nerdz OWNER nerdz;
    ALTER DATABASE nerdz SET timezone = 'UTC';
EOSQL

"${psql[@]}" --dbname nerdz < /nerdz/schema.pgsql
for m in /nerdz/migrations/*.sql; do
    [ -f "$m" ] || continue
    echo "applying $m"
    "${psql[@]}" --dbname nerdz < "$m"
done

"${psql[@]}" --dbname nerdz <<-EOSQL
    GRANT ALL ON SCHEMA public TO nerdz;
    GRANT ALL PRIVILEGES ON ALL TABLES IN SCHEMA public TO nerdz;
    GRANT ALL PRIVILEGES ON ALL SEQUENCES IN SCHEMA public TO nerdz;
    GRANT ALL PRIVILEGES ON ALL FUNCTIONS IN SCHEMA public TO nerdz;
EOSQL

psql -v ON_ERROR_STOP=1 -q --username nerdz --dbname nerdz < /nerdz/seed.sql
