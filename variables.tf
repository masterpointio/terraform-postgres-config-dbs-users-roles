variable "databases" {
  type = list(object({
    name             = string
    connection_limit = optional(number)
  }))
  default     = []
  description = "The logical database to create and configure"
}

variable "roles" {
  type = list(object({
    # Role attributes. See defaults: https://registry.terraform.io/providers/cyrilgdn/postgresql/latest/docs/resources/postgresql_role
    name                      = string
    superuser                 = optional(bool)
    create_database           = optional(bool)
    create_role               = optional(bool)
    inherit                   = optional(bool)
    login                     = optional(bool)
    replication               = optional(bool)
    bypass_row_level_security = optional(bool)
    connection_limit          = optional(number)
    encrypted_password        = optional(bool)
    password                  = optional(string)
    roles                     = optional(list(string)) # memberships; not authoritative, see README "Role membership"
    search_path               = optional(list(string))
    valid_until               = optional(string)
    skip_drop_role            = optional(bool)
    skip_reassign_owned       = optional(bool)
    statement_timeout         = optional(number)
    assume_role               = optional(string)

    # Grants for this role. Each grant's `role` defaults to this entry's `name`.
    default_privileges = optional(list(object({
      role        = optional(string) # defaults to the parent role's name
      key         = optional(string) # needed only to tell apart entries that otherwise share a key
      database    = string
      schema      = string
      owner       = string
      object_type = string
      privileges  = list(string)
    })))
    database_grants = optional(list(object({
      role        = optional(string) # defaults to the parent role's name
      database    = string
      object_type = optional(string, "database")
      privileges  = list(string)
    })))
    schema_grants = optional(list(object({
      role        = optional(string) # defaults to the parent role's name
      database    = string
      schema      = string
      object_type = optional(string, "schema")
      privileges  = list(string)
    })))
    sequence_grants = optional(list(object({
      role        = optional(string) # defaults to the parent role's name
      key         = optional(string) # needed only to tell apart entries that otherwise share a key
      database    = string
      schema      = string
      object_type = optional(string, "sequence")
      objects     = optional(list(string))
      privileges  = list(string)
    })))
    table_grants = optional(list(object({
      role        = optional(string) # defaults to the parent role's name
      key         = optional(string) # needed only to tell apart entries that otherwise share a key
      database    = string
      schema      = string
      object_type = optional(string, "table")
      objects     = optional(list(string))
      privileges  = list(string)
    })))
  }))
  default     = []
  description = "List of static postgres roles to create and related permissions. These are for applications that use static credentials and don't use IAM DB Auth. See defaults: https://registry.terraform.io/providers/cyrilgdn/postgresql/latest/docs/resources/postgresql_role"

  validation {
    condition     = length(distinct([for role in var.roles : role.name])) == length(var.roles)
    error_message = "Each role in var.roles must have a unique `name`."
  }

  validation {
    condition = alltrue([for keys in [
      for role in var.roles : [for grant in coalesce(role.database_grants, []) : "${coalesce(grant.role, role.name)}/${grant.database}"]
    ] : length(distinct(keys)) == length(keys)])
    error_message = "A role can have only one `database_grants` entry per database. Merge the privileges into one entry."
  }

  validation {
    condition = alltrue([for keys in [
      for role in var.roles : [for grant in coalesce(role.schema_grants, []) : "${coalesce(grant.role, role.name)}/${grant.database}/${grant.schema}"]
    ] : length(distinct(keys)) == length(keys)])
    error_message = "A role can have only one `schema_grants` entry per database and schema. Merge the privileges into one entry."
  }

  validation {
    condition = alltrue(flatten([for role in var.roles : [
      for keys in [
        [for grant in coalesce(role.table_grants, []) : "${coalesce(grant.role, role.name)}/${grant.database}/${grant.schema}/${coalesce(grant.key, "-")}"],
        [for grant in coalesce(role.sequence_grants, []) : "${coalesce(grant.role, role.name)}/${grant.database}/${grant.schema}/${coalesce(grant.key, "-")}"],
        [for grant in coalesce(role.default_privileges, []) : "${coalesce(grant.role, role.name)}/${grant.database}/${grant.schema}/${grant.object_type}/${coalesce(grant.key, "-")}"],
      ] : length(distinct(keys)) == length(keys)
    ]]))
    error_message = "Two `table_grants`, `sequence_grants` or `default_privileges` entries of one role share a database and schema (and object_type). Set a different `key` on each additional entry."
  }
}
