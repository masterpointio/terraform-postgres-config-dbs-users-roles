#!/bin/bash
# Cleanup: Delete all resources created by the example (but not admin_user)

set -e

export PGHOST=localhost
export PGPORT=5432

cd "$(dirname "${BASH_SOURCE[0]}")"

echo "=============================================="
echo "Cleaning Up Example Resources"
echo "=============================================="
echo ""

# The objects from 2_create_test_objects.sh are owned by role_service_migration.
# While they exist, Postgres refuses to drop the roles that own or can read them.
echo "Step 1: Dropping test objects..."
PGDATABASE=llm_chat_app PGUSER=service_migrator PGPASSWORD=demo-password-migrator psql <<'SQL' || echo "Skipped: could not connect as service_migrator (already cleaned up?)"
SET ROLE role_service_migration;
DROP VIEW IF EXISTS app.test_users_view, ref_data_pipeline_abc.test_ref_view, ref_data_pipeline_xyz.test_ref_view;
DROP FUNCTION IF EXISTS app.test_func();
DROP TABLE IF EXISTS app.test_users, ref_data_pipeline_abc.test_ref, ref_data_pipeline_xyz.test_ref;
SQL

# Use admin_user for the rest of the cleanup
export PGDATABASE=postgres
export PGUSER=admin_user
export PGPASSWORD=insecure-pass-for-demo-admin-user

echo ""
echo "Step 2: Terminating connections to llm_chat_app database..."
psql -c "
SELECT pg_terminate_backend(pid)
FROM pg_stat_activity
WHERE datname = 'llm_chat_app' AND pid <> pg_backend_pid();
" 2>/dev/null || true

echo ""
echo "Step 3: Destroying Terraform-managed resources..."
# -parallelism=1 for the same reason as in 1_apply_terraform.sh.
# A failure here must not stop the script: Step 4 removes what is left.
tofu destroy -auto-approve -parallelism=1 || echo "tofu destroy failed, continuing with manual cleanup"

echo ""
echo "Step 4: Dropping anything that tofu destroy left behind (safety net)..."
# Role names come from config.yaml, so this list cannot go out of date.
# A read loop, not mapfile: macOS ships bash 3.2, which has no mapfile.
ROLES=()
while IFS= read -r role; do
  ROLES+=("${role}")
done < <(awk '/^roles:/{in_roles=1; next} /^[a-z_]+:/{in_roles=0} in_roles && /^  - name:/{print $3}' config.yaml)
if [ "${#ROLES[@]}" -eq 0 ]; then
  echo "No roles found in config.yaml"
  exit 1
fi
{
  echo "DROP DATABASE IF EXISTS llm_chat_app;"
  for role in "${ROLES[@]}"; do
    echo "DROP ROLE IF EXISTS \"${role}\";"
  done
} | psql

echo ""
echo "Step 5: Verifying cleanup..."
ROLE_LIST=$(printf "'%s'," "${ROLES[@]}")
REMAINING=$(psql -At -c "
SELECT rolname FROM pg_roles
WHERE rolname IN (${ROLE_LIST%,})
UNION ALL
SELECT datname FROM pg_database WHERE datname = 'llm_chat_app';
")
if [ -n "${REMAINING}" ]; then
  echo "Cleanup incomplete. Still present:"
  echo "${REMAINING}"
  exit 1
fi

echo ""
echo "=============================================="
echo "Cleanup Completed Successfully!"
echo "=============================================="
echo ""
echo "Note: admin_user was preserved."
echo "To re-run the example, start with: ./1_apply_terraform.sh"
