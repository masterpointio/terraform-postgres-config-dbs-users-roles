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
      database_grants = {
        database    = "app_db"
        object_type = "database"
        privileges  = ["CONNECT"]
      }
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
    error_message = "database_grants.role should default to the parent role name"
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
