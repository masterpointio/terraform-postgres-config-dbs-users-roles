locals {
  # A role's generated password is used only when the role has no explicit password.
  _roles_with_passwords = [for role in var.roles : merge(role, {
    password = role.password != null ? role.password : random_password.user_password[role.name].result
  })]

  # Grant entries may omit `role`; when they do, it defaults to the parent role's name.
  _default_privileges = flatten([
    for role in local._roles_with_passwords : [
      for grant in coalesce(role.default_privileges, []) : merge(grant, { role = coalesce(grant.role, role.name) })
    ]
  ])
  # An entry's optional `key` is added to its map key. Existing entries keep their address, because a
  # changed address makes Terraform revoke and grant the same privilege in no fixed order.
  default_privileges_map = {
    for grant in local._default_privileges :
    join("-", compact([grant.role, grant.database, grant.schema, grant.object_type, grant.key])) => grant
  }

  _database_grants = flatten([
    for role in local._roles_with_passwords : [
      for grant in coalesce(role.database_grants, []) : merge(grant, { role = coalesce(grant.role, role.name) })
    ]
  ])
  database_grants_map = { for grant in local._database_grants : format("%s-%s", grant.role, grant.database) => grant }

  _schema_grants = flatten([
    for role in local._roles_with_passwords : [
      for grant in coalesce(role.schema_grants, []) : merge(grant, { role = coalesce(grant.role, role.name) })
    ]
  ])
  schema_grants_map = { for grant in local._schema_grants : format("%s-%s-%s", grant.role, grant.schema, grant.database) => grant }

  _sequence_grants = flatten([
    for role in local._roles_with_passwords : [
      for grant in coalesce(role.sequence_grants, []) : merge(grant, { role = coalesce(grant.role, role.name) })
    ]
  ])
  sequence_grants_map = {
    for grant in local._sequence_grants :
    join("-", compact([grant.role, grant.schema, grant.database, grant.key])) => grant
  }

  _table_grants = flatten([
    for role in local._roles_with_passwords : [
      for grant in coalesce(role.table_grants, []) : merge(grant, { role = coalesce(grant.role, role.name) })
    ]
  ])
  table_grants_map = {
    for grant in local._table_grants :
    join("-", compact([grant.role, grant.schema, grant.database, grant.key])) => grant
  }

  databases_map = { for database in var.databases : database.name => database }

  roles_map = { for role in local._roles_with_passwords : role.name => role }

  # One entry per (role, granted role) pair, so that Terraform adds or removes a single membership at a time.
  _role_memberships = flatten([
    for role in var.roles : [
      for granted in distinct(coalesce(role.roles, [])) : { role = role.name, grant_role = granted }
    ]
  ])
  role_memberships_map = { for m in local._role_memberships : format("%s/%s", m.role, m.grant_role) => m }
}

resource "random_password" "user_password" {
  # Keyed by role name, so that removing or reordering roles does not rotate the other passwords.
  # One for every role: a filter on `password` would make for_each fail when a password is sensitive or unknown.
  for_each = toset([for role in var.roles : role.name])

  length = 33
  # Leave special characters out to avoid quoting and other issues.
  # Special characters have no additional security compared to increasing length.
  special          = false
  override_special = "!#$%^&*()<>-_"
}

resource "postgresql_database" "logical_dbs" {
  for_each = local.databases_map

  name             = each.value.name
  connection_limit = each.value.connection_limit
}

resource "postgresql_role" "role" {
  for_each = local.roles_map

  name                      = each.value.name
  superuser                 = each.value.superuser
  create_database           = each.value.create_database
  create_role               = each.value.create_role
  inherit                   = each.value.inherit
  login                     = each.value.login
  replication               = each.value.replication
  bypass_row_level_security = each.value.bypass_row_level_security
  connection_limit          = each.value.connection_limit
  encrypted_password        = each.value.encrypted_password
  password                  = each.value.password
  search_path               = each.value.search_path
  valid_until               = each.value.valid_until
  skip_drop_role            = each.value.skip_drop_role
  skip_reassign_owned       = each.value.skip_reassign_owned
  statement_timeout         = each.value.statement_timeout
  assume_role               = each.value.assume_role

  depends_on = [postgresql_database.logical_dbs]

  # Memberships are managed by postgresql_grant_role.role_membership.
  # Without this, the two resources revoke each other's memberships on every apply.
  lifecycle {
    ignore_changes = [roles]
  }
}

# Memberships are a separate resource so that every role exists before any membership is granted.
# This makes the nesting depth and the order of var.roles irrelevant.
resource "postgresql_grant_role" "role_membership" {
  for_each = local.role_memberships_map

  role       = each.value.role
  grant_role = each.value.grant_role

  depends_on = [postgresql_role.role]
}

resource "postgresql_default_privileges" "privileges" {
  # Postgres documentation specific to default privileges
  # https://www.postgresql.org/docs/current/sql-alterdefaultprivileges.html

  for_each = local.default_privileges_map

  role        = each.value.role
  database    = each.value.database
  schema      = each.value.schema
  owner       = each.value.owner
  object_type = each.value.object_type
  privileges  = each.value.privileges

  depends_on = [postgresql_database.logical_dbs, postgresql_role.role, postgresql_grant_role.role_membership]
}

resource "postgresql_grant" "database_access" {
  for_each = local.database_grants_map

  role        = each.value.role
  database    = each.value.database
  object_type = each.value.object_type
  privileges  = each.value.privileges

  depends_on = [postgresql_database.logical_dbs, postgresql_role.role, postgresql_grant_role.role_membership]
}

resource "postgresql_grant" "schema_access" {
  for_each = local.schema_grants_map

  role        = each.value.role
  database    = each.value.database
  schema      = each.value.schema
  object_type = each.value.object_type
  privileges  = each.value.privileges

  depends_on = [postgresql_database.logical_dbs, postgresql_role.role, postgresql_grant_role.role_membership]
}

resource "postgresql_grant" "table_access" {
  for_each = local.table_grants_map

  role        = each.value.role
  database    = each.value.database
  schema      = each.value.schema
  object_type = each.value.object_type
  privileges  = each.value.privileges
  objects     = try(each.value.objects, null)

  depends_on = [postgresql_database.logical_dbs, postgresql_role.role, postgresql_grant_role.role_membership]
}

resource "postgresql_grant" "sequence_access" {
  for_each = local.sequence_grants_map

  role        = each.value.role
  database    = each.value.database
  schema      = each.value.schema
  object_type = each.value.object_type
  privileges  = each.value.privileges
  objects     = try(each.value.objects, null)

  depends_on = [postgresql_database.logical_dbs, postgresql_role.role, postgresql_grant_role.role_membership]
}

