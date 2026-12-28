#!/usr/bin/env bash
# Teste les migrations de signalement sur une base Postgres jetable.
# Usage : PGHOST=… PGUSER=… ./supabase/tests/run.sh   (serveur LOCAL uniquement)
set -euo pipefail
cd "$(dirname "$0")/.."

case "${PGHOST:-/}" in
  /*|localhost|127.0.0.1) ;;
  *) echo "Refus : PGHOST doit être local (reçu : $PGHOST)." >&2; exit 1 ;;
esac

db="purrly_test_$$"
createdb "$db"
trap 'dropdb --if-exists "$db"' EXIT
run() { psql -X -q -v ON_ERROR_STOP=1 -d "$db" "$@"; }

run -f tests/stubs.sql
run -f migrations/20261127_content_reports.sql
# pg_net n'existe que sur Supabase : la doublure de stubs.sql le remplace.
sed '/^create extension if not exists pg_net/d' migrations/20261228_content_report_alert.sql | run
run -f tests/content_report_alert.sql
