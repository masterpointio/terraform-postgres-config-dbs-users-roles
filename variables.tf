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
      database    = string
      schema      = string
      owner       = string
      object_type = string
      privileges  = list(string)
    })))
    database_grants = optional(object({
      role        = optional(string) # defaults to the parent role's name
      database    = string
      object_type = string
      privileges  = list(string)
    }))
    schema_grants = optional(list(object({
      role        = optional(string) # defaults to the parent role's name
      database    = string
      schema      = string
      object_type = optional(string, "schema")
      privileges  = list(string)
    })))
    sequence_grants = optional(list(object({
      role        = optional(string) # defaults to the parent role's name
      database    = string
      schema      = string
      object_type = optional(string, "sequence")
      objects     = optional(list(string))
      privileges  = list(string)
    })))
    table_grants = optional(list(object({
      role        = optional(string) # defaults to the parent role's name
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
}
