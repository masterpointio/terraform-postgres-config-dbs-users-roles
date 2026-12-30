output "databases" {
  value = postgresql_database.logical_dbs
}

output "roles" {
  description = "All created roles, keyed by role name"
  value       = postgresql_role.role
  sensitive   = true
}

output "role_memberships" {
  description = "Role memberships, keyed by `<role>/<granted role>`"
  value       = postgresql_grant_role.role_membership
}

output "database_access" {
  value = postgresql_grant.database_access
}

output "schema_access" {
  value = postgresql_grant.schema_access
}

output "table_access" {
  value = postgresql_grant.table_access
}

output "sequence_access" {
  value = postgresql_grant.sequence_access
}

output "default_privileges" {
  value = postgresql_default_privileges.privileges
}
