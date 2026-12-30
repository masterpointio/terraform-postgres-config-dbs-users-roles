mock_provider "postgresql" {
  alias = "mock"
}

# -----------------------------------------------------------------------------
# Test: Every role is created, whatever its `roles` list names: nothing,
# another role in var.roles, a built-in role, or a role that already exists.
# -----------------------------------------------------------------------------

run "every_role_is_created" {
  command = plan

  providers = {
    postgresql = postgresql.mock
  }

  variables {
    databases = []
    roles = [
      { name = "standalone" },
      { name = "monitoring", roles = ["pg_monitor"] },
      { name = "iam_user", roles = ["rds_iam"] },
      { name = "child", roles = ["standalone", "pg_monitor"] },
    ]
  }

  assert {
    condition     = toset(keys(postgresql_role.role)) == toset(["standalone", "monitoring", "iam_user", "child"])
    error_message = "Every entry in var.roles should create a postgresql_role"
  }

  assert {
    condition = toset(keys(postgresql_grant_role.role_membership)) == toset([
      "monitoring/pg_monitor", "iam_user/rds_iam", "child/standalone", "child/pg_monitor",
    ])
    error_message = "Each (role, granted role) pair should create one postgresql_grant_role"
  }

  assert {
    condition     = postgresql_grant_role.role_membership["iam_user/rds_iam"].role == "iam_user" && postgresql_grant_role.role_membership["iam_user/rds_iam"].grant_role == "rds_iam"
    error_message = "A membership should grant the named role to the role that lists it"
  }
}

# -----------------------------------------------------------------------------
# Test: Nesting deeper than one level, declared child-first, needs no ordering:
# memberships are only granted after all roles exist.
# -----------------------------------------------------------------------------

run "nested_memberships_in_any_order" {
  command = plan

  providers = {
    postgresql = postgresql.mock
  }

  variables {
    databases = []
    roles = [
      { name = "svc", roles = ["grp_mid"] },
      { name = "grp_mid", roles = ["grp_base"] },
      { name = "grp_base" },
    ]
  }

  assert {
    condition     = length(postgresql_role.role) == 3
    error_message = "All three levels should be created by the same resource"
  }

  assert {
    condition     = toset(keys(postgresql_grant_role.role_membership)) == toset(["svc/grp_mid", "grp_mid/grp_base"])
    error_message = "Each level of nesting should be one membership"
  }
}

# -----------------------------------------------------------------------------
# Test: A repeated entry in `roles` does not produce a duplicate membership key
# -----------------------------------------------------------------------------

run "repeated_membership_is_deduplicated" {
  command = plan

  providers = {
    postgresql = postgresql.mock
  }

  variables {
    databases = []
    roles = [
      { name = "monitoring", roles = ["pg_monitor", "pg_monitor"] },
    ]
  }

  assert {
    condition     = keys(local.role_memberships_map) == ["monitoring/pg_monitor"]
    error_message = "Repeated entries in `roles` should collapse to one membership"
  }
}

# -----------------------------------------------------------------------------
# Test: Grant entries that omit `role` default to the parent role's name,
# while an explicit `role` is preserved as-is.
# -----------------------------------------------------------------------------

run "grant_role_defaults_to_parent_role_name" {
  command = plan

  providers = {
    postgresql = postgresql.mock
  }

  variables {
    databases = []
    roles = [{
      name = "app_owner"
      database_grants = [{
        database   = "app_db"
        privileges = ["CONNECT"]
      }]
      schema_grants = [{
        database    = "app_db"
        schema      = "app"
        object_type = "schema"
        privileges  = ["USAGE"]
      }]
      table_grants = [{
        database    = "app_db"
        schema      = "app"
        object_type = "table"
        privileges  = ["SELECT"]
      }]
      sequence_grants = [{
        database    = "app_db"
        schema      = "app"
        object_type = "sequence"
        privileges  = ["USAGE"]
      }]
      default_privileges = [{
        database    = "app_db"
        schema      = "app"
        owner       = "app_owner"
        object_type = "table"
        privileges  = ["SELECT"]
      }]
      }, {
      name = "other_role"
      schema_grants = [{
        role        = "explicit_role"
        database    = "app_db"
        schema      = "app"
        object_type = "schema"
        privileges  = ["USAGE"]
      }]
    }]
  }

  assert {
    condition     = local.database_grants_map["app_owner-app_db"].role == "app_owner"
    error_message = "database_grants[].role should default to the parent role name"
  }

  assert {
    condition     = local.schema_grants_map["app_owner-app-app_db"].role == "app_owner"
    error_message = "schema_grants[].role should default to the parent role name"
  }

  assert {
    condition     = local.table_grants_map["app_owner-app-app_db"].role == "app_owner"
    error_message = "table_grants[].role should default to the parent role name"
  }

  assert {
    condition     = local.sequence_grants_map["app_owner-app-app_db"].role == "app_owner"
    error_message = "sequence_grants[].role should default to the parent role name"
  }

  assert {
    condition     = local.default_privileges_map["app_owner-app_db-app-table"].role == "app_owner"
    error_message = "default_privileges[].role should default to the parent role name"
  }

  assert {
    condition     = local.schema_grants_map["explicit_role-app-app_db"].role == "explicit_role"
    error_message = "An explicit grant role should be preserved, not overridden by the parent role name"
  }
}

# -----------------------------------------------------------------------------
# Test: schema/table/sequence grant entries that omit `object_type` default to
# the type implied by their parent list.
# -----------------------------------------------------------------------------

run "grant_object_type_defaults_to_list_type" {
  command = plan

  providers = {
    postgresql = postgresql.mock
  }

  variables {
    databases = []
    roles = [{
      name = "app_reader"
      schema_grants = [{
        database   = "app_db"
        schema     = "app"
        privileges = ["USAGE"]
      }]
      table_grants = [{
        database   = "app_db"
        schema     = "app"
        privileges = ["SELECT"]
      }]
      sequence_grants = [{
        database   = "app_db"
        schema     = "app"
        privileges = ["USAGE"]
      }]
    }]
  }

  assert {
    condition     = local.schema_grants_map["app_reader-app-app_db"].object_type == "schema"
    error_message = "schema_grants[].object_type should default to \"schema\""
  }

  assert {
    condition     = local.table_grants_map["app_reader-app-app_db"].object_type == "table"
    error_message = "table_grants[].object_type should default to \"table\""
  }

  assert {
    condition     = local.sequence_grants_map["app_reader-app-app_db"].object_type == "sequence"
    error_message = "sequence_grants[].object_type should default to \"sequence\""
  }
}

# -----------------------------------------------------------------------------
# Test: Duplicate role names are rejected by var.roles validation
# -----------------------------------------------------------------------------

run "duplicate_role_names_are_rejected" {
  command = plan

  providers = {
    postgresql = postgresql.mock
  }

  variables {
    databases = []
    roles = [
      { name = "app_user" },
      { name = "app_user" },
    ]
  }

  expect_failures = [var.roles]
}

# -----------------------------------------------------------------------------
# Test: Duplicates are also rejected when the entries differ in other attributes
# -----------------------------------------------------------------------------

run "duplicate_role_names_with_different_attributes_are_rejected" {
  command = plan

  providers = {
    postgresql = postgresql.mock
  }

  variables {
    databases = []
    roles = [
      { name = "app_group" },
      { name = "app_user" },
      { name = "app_user", roles = ["app_group"] },
    ]
  }

  expect_failures = [var.roles]
}

# -----------------------------------------------------------------------------
# Test: One role can have several table grants, sequence grants or default
# privileges in the same schema when the additional entries set a `key`.
# An entry without `key` keeps the short map key.
# -----------------------------------------------------------------------------

run "several_grants_in_one_schema_with_key" {
  command = plan

  providers = {
    postgresql = postgresql.mock
  }

  variables {
    databases = []
    roles = [{
      name = "svc"
      table_grants = [
        { database = "db", schema = "app", objects = ["users"], privileges = ["SELECT"] },
        { key = "audit", database = "db", schema = "app", objects = ["audit"], privileges = ["INSERT"] },
      ]
      sequence_grants = [
        { database = "db", schema = "app", objects = ["users_id_seq"], privileges = ["USAGE"] },
        { key = "jobs", database = "db", schema = "app", objects = ["jobs_id_seq"], privileges = ["SELECT"] },
      ]
      default_privileges = [
        { database = "db", schema = "app", owner = "migrator", object_type = "table", privileges = ["SELECT"] },
        { key = "admin", database = "db", schema = "app", owner = "admin", object_type = "table", privileges = ["SELECT"] },
      ]
    }]
  }

  assert {
    condition     = toset(keys(local.table_grants_map)) == toset(["svc-app-db", "svc-app-db-audit"])
    error_message = "A table grant's `key` should be added to its map key"
  }

  assert {
    condition     = toset(keys(local.sequence_grants_map)) == toset(["svc-app-db", "svc-app-db-jobs"])
    error_message = "A sequence grant's `key` should be added to its map key"
  }

  assert {
    condition     = toset(keys(local.default_privileges_map)) == toset(["svc-db-app-table", "svc-db-app-table-admin"])
    error_message = "A default privilege's `key` should be added to its map key"
  }
}

run "table_grants_sharing_a_key_are_rejected" {
  command = plan

  providers = {
    postgresql = postgresql.mock
  }

  variables {
    databases = []
    roles = [{
      name = "svc"
      table_grants = [
        { database = "db", schema = "app", objects = ["users"], privileges = ["SELECT"] },
        { database = "db", schema = "app", objects = ["audit"], privileges = ["INSERT"] },
      ]
    }]
  }

  expect_failures = [var.roles]
}

run "default_privileges_sharing_a_key_are_rejected" {
  command = plan

  providers = {
    postgresql = postgresql.mock
  }

  variables {
    databases = []
    roles = [{
      name = "ro"
      default_privileges = [
        { database = "db", schema = "app", owner = "migrator", object_type = "table", privileges = ["SELECT"] },
        { database = "db", schema = "app", owner = "admin", object_type = "table", privileges = ["SELECT"] },
      ]
    }]
  }

  expect_failures = [var.roles]
}

# -----------------------------------------------------------------------------
# Test: database_grants is a list, so one role can have grants on several
# databases. `object_type` defaults to "database".
# -----------------------------------------------------------------------------

run "database_grants_on_several_databases" {
  command = plan

  providers = {
    postgresql = postgresql.mock
  }

  variables {
    databases = []
    roles = [{
      name = "svc"
      database_grants = [
        { database = "db1", privileges = ["CONNECT"] },
        { database = "db2", privileges = ["CONNECT", "TEMPORARY"] },
      ]
    }]
  }

  assert {
    condition     = toset(keys(postgresql_grant.database_access)) == toset(["svc-db1", "svc-db2"])
    error_message = "Each database_grants entry should create one grant"
  }

  assert {
    condition     = postgresql_grant.database_access["svc-db1"].object_type == "database"
    error_message = "database_grants[].object_type should default to \"database\""
  }
}

run "duplicate_database_grants_are_rejected" {
  command = plan

  providers = {
    postgresql = postgresql.mock
  }

  variables {
    databases = []
    roles = [{
      name = "svc"
      database_grants = [
        { database = "db1", privileges = ["CONNECT"] },
        { database = "db1", privileges = ["TEMPORARY"] },
      ]
    }]
  }

  expect_failures = [var.roles]
}

run "duplicate_schema_grants_are_rejected" {
  command = plan

  providers = {
    postgresql = postgresql.mock
  }

  variables {
    databases = []
    roles = [{
      name = "svc"
      schema_grants = [
        { database = "db1", schema = "app", privileges = ["USAGE"] },
        { database = "db1", schema = "app", privileges = ["CREATE"] },
      ]
    }]
  }

  expect_failures = [var.roles]
}

# -----------------------------------------------------------------------------
# Test: Generated passwords are keyed by role name, one for every role, so that
# for_each does not depend on `password`. Reordering var.roles gives the
# same keys.
# -----------------------------------------------------------------------------

run "generated_passwords_are_keyed_by_role_name" {
  command = plan

  providers = {
    postgresql = postgresql.mock
  }

  variables {
    databases = []
    roles = [
      { name = "c" },
      { name = "has_password", password = "explicit" },
      { name = "a" },
    ]
  }

  assert {
    condition     = toset(keys(random_password.user_password)) == toset(["a", "c", "has_password"])
    error_message = "random_password should exist for every role, keyed by role name"
  }

  assert {
    condition     = nonsensitive(postgresql_role.role["has_password"].password) == "explicit"
    error_message = "An explicit password should be used instead of the generated one"
  }
}
