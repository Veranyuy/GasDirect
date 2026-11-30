#!/usr/bin/env bash
#
# Runs the pgTAP database tests (supabase/tests/*_test.sql) against a throwaway
# local Supabase stack.
#
# Why a throwaway project: the migrations in supabase/migrations/ are hardening
# on top of supabase/baseline/, and the baseline is deliberately outside
# migrations/ so `supabase db push` never replays it on the live project. A
# fresh database therefore needs the baseline applied first, which `supabase
# start` does not do (it replays migrations/ only). This copies the baseline,
# the migrations and the pgTAP tests into a temporary project and runs there, so
# the working tree is never modified.
#
# Requirements: the Supabase CLI and Docker.
#
#   supabase/tests/run-db-tests.sh
#
# The CLI's default local ports (54320-54329) must be free. Set
# SUPABASE_TEST_WORKDIR to keep the project (and its database) for debugging
# instead of deleting it on exit; `supabase stop --no-backup` from there when
# you are done.

set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

if ! command -v supabase >/dev/null 2>&1; then
  echo "supabase CLI not found: https://supabase.com/docs/guides/local-development" >&2
  exit 1
fi

if [ -n "${SUPABASE_TEST_WORKDIR:-}" ]; then
  workdir="$SUPABASE_TEST_WORKDIR"
  cleanup_dir=""
else
  # A clean project folder name: `supabase init` derives the local project id
  # from it, and a random mktemp name is not a valid id.
  cleanup_dir="$(mktemp -d)"
  workdir="$cleanup_dir/gazdirect-db-tests"
fi

cleanup() {
  status=$?
  if [ -n "$cleanup_dir" ]; then
    (cd "$workdir" 2>/dev/null && supabase stop --no-backup >/dev/null 2>&1) || true
    rm -rf "$cleanup_dir"
  else
    echo "Kept $workdir: supabase stop --no-backup when done" >&2
  fi
  exit "$status"
}
trap cleanup EXIT

mkdir -p "$workdir"
cd "$workdir"

# A project skeleton the CLI accepts, so `supabase start` has a config to read.
if [ ! -f supabase/config.toml ]; then
  supabase init >/dev/null
fi

mkdir -p supabase/migrations supabase/tests

# Filename order is apply order: the baseline's 20261127000000 sorts before
# every hardening migration.
cp "$repo_root"/supabase/baseline/*.sql supabase/migrations/
cp "$repo_root"/supabase/migrations/*.sql supabase/migrations/

# `supabase test db` runs every .sql in the tests folder; only the pgTAP suites
# belong here. The psql fixtures beside them still roll themselves back.
cp "$repo_root"/supabase/tests/*_test.sql supabase/tests/

echo "Building a throwaway stack in $workdir"
supabase start

# Applying twice is deliberate: `start` replays migrations on a fresh volume and
# `reset` guarantees a known schema even when the volume is reused.
supabase db reset

supabase test db
