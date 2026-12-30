[![Banner][banner-image]](https://masterpoint.io/)

# terraform-postgres-config-dbs-users-roles

[![Release][release-badge]][latest-release]

💡 Learn more about Masterpoint [below](#who-we-are-𐦂𖨆𐀪𖠋).

## Purpose and Functionality

This repository serves as a [child module](https://opentofu.org/docs/language/modules/#child-modules) for managing Postgres Logical Databases, Users, and Roles.

## Usage

### Prerequisites

1. Postgres user with `LOGIN` privileges.
2. Postgres user should have appropriate privileges for the specifiic operations you're doing. For example, if you want to create a role, your postgres user should have the `CREATEROLE` privilege.

### Apply and destroy with `-parallelism=1`

Run this module with `-parallelism=1` when it manages grants:

```bash
tofu apply -parallelism=1
```

The `postgresql` provider locks one role at a time, so grants that run at the same time can collide:

- On every PostgreSQL version, two grants that change the same database or schema ACL can fail with `tuple concurrently updated`. This is intermittent.
- On PostgreSQL 16 and later with a non-superuser provider user, applies fail with `deadlock detected`. The `CREATEROLE` user is a member of every role it creates, so every grant waits for the same locks.

A failed apply is safe to run again. To set the flag once, for example in CI or Spacelift, use the `TF_CLI_ARGS_apply` and `TF_CLI_ARGS_destroy` environment variables.

### Example

Please see [examples/complete](./examples/complete) for a working example.

```hcl
provider "postgresql" {
  scheme    = "postgres"
  host      = "localhost"
  username  = "admin_user"
  port      = 5432
  password  = "demo-only-password"
  superuser = false
  sslmode   = "disable"
}

module "postgres_automation" {
  source  = "masterpointio/config-dbs-users-roles/postgres"
  version = "X.X.X"

  databases = [
    {
      name = "app"
      connection_limit = -1
    }
  ]

  roles = [
  {
    name      = "system_user"
    login     = true
    superuser = false
    password  = "insecure-pass-for-readme-system-user"

    table_grants = [{
      role        = "system_user"
      database    = "app"
      schema      = "public"
      objects     = [] # empty list to grant all tables
      privileges  = ["ALL"]
    }]

    schema_grants = [{
      role        = "system_user"
      database    = "app"
      schema      = "public"
      privileges  = ["USAGE", "CREATE"]
    }]

    sequence_grants = [{
      role        = "system_user"
      database    = "app"
      schema      = "public"
      objects     = [] # empty list to grant all sequences
      privileges  = ["ALL"]
    }]
  },
  {
    name      = "readonly_user"
    login     = true
    password  = "insecure-pass-for-readme-readonly-user"
    superuser = false

    table_grants = [{
      role        = "readonly_user"
      database    = "app"
      schema      = "public"
      objects     = [] # empty list to grant all tables
      privileges  = ["SELECT"]
    }]

    sequence_grants = [{
      role        = "readonly_user"
      database    = "app"
      schema      = "public"
      objects     = [] # empty list to grant all sequences
      privileges  = ["USAGE", "SELECT"]
    }]

    # effectively grants permissions on future obejcts - in this case, tables and sequences
    default_privileges = [
      {
        role        = "readonly_user"
        database    = "app"
        schema      = "public"
        owner       = "system_user"
        object_type = "table"
        objects     = [] # empty list to grant all tables
        privileges  = ["SELECT"]
      },
      {
        role        = "readonly_user"
        database    = "app"
        schema      = "public"
        owner       = "system_user"
        object_type = "sequence"
        objects     = [] # empty list to grant all sequences
        privileges  = ["USAGE", "SELECT"]
      },
    ]
  }
]

}
```

### Role membership

List the roles that a role belongs to in its `roles` attribute. Entries can be other roles from `var.roles` (nested to any depth, in any order), built-in roles such as `pg_monitor`, or roles that already exist on the server such as `rds_iam`.

```hcl
roles = [
  { name = "role_service_ro" },
  { name = "role_service_rw", roles = ["role_service_ro"] },
  { name = "service_api", login = true, roles = ["role_service_rw", "rds_iam"] },
]
```

Each membership is its own `postgresql_grant_role` resource, so adding or removing an entry changes only that membership and never recreates the role.

- Memberships are not authoritative. A membership granted outside this module is left in place.
- Do not apply with `-refresh=false`. The provider re-grants a role's memberships from state whenever it updates that role. If the state is stale, the role loses the memberships that the state does not list, until the next apply with a refresh.
- On PostgreSQL 16 and later, the provider user needs `ADMIN OPTION` on every role it grants that it did not create.

### Several grants in one schema

A role can have one `table_grants`, `sequence_grants` or `default_privileges` entry per database and schema (and per `object_type` for default privileges). To add another, for example for different `objects` or a second `owner`, give the additional entry a `key`:

```hcl
table_grants = [
  { database = "app", schema = "public", objects = ["users"], privileges = ["SELECT"] },
  { key = "audit", database = "app", schema = "public", objects = ["audit"], privileges = ["INSERT"] },
]
```

The `key` becomes part of the resource address. Do not add or change a `key` on an entry that is already applied: Terraform would revoke and re-grant that privilege, in no fixed order.

<!-- BEGINNING OF PRE-COMMIT-TERRAFORM DOCS HOOK -->
<!-- prettier-ignore-start -->
<!-- markdownlint-disable MD060 -->
## Requirements

| Name | Version |
|------|---------|
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.0 |
| <a name="requirement_postgresql"></a> [postgresql](#requirement\_postgresql) | >= 1.9 |
| <a name="requirement_random"></a> [random](#requirement\_random) | >= 3 |

## Providers

| Name | Version |
|------|---------|
| <a name="provider_postgresql"></a> [postgresql](#provider\_postgresql) | >= 1.9 |
| <a name="provider_random"></a> [random](#provider\_random) | >= 3 |

## Modules

| Name | Source | Version |
|------|--------|---------|
| <a name="module_this"></a> [this](#module\_this) | cloudposse/label/null | 0.25.0 |

## Resources

| Name | Type |
|------|------|
| [postgresql_database.logical_dbs](https://registry.terraform.io/providers/cyrilgdn/postgresql/latest/docs/resources/database) | resource |
| [postgresql_default_privileges.privileges](https://registry.terraform.io/providers/cyrilgdn/postgresql/latest/docs/resources/default_privileges) | resource |
| [postgresql_grant.database_access](https://registry.terraform.io/providers/cyrilgdn/postgresql/latest/docs/resources/grant) | resource |
| [postgresql_grant.schema_access](https://registry.terraform.io/providers/cyrilgdn/postgresql/latest/docs/resources/grant) | resource |
| [postgresql_grant.sequence_access](https://registry.terraform.io/providers/cyrilgdn/postgresql/latest/docs/resources/grant) | resource |
| [postgresql_grant.table_access](https://registry.terraform.io/providers/cyrilgdn/postgresql/latest/docs/resources/grant) | resource |
| [postgresql_grant_role.role_membership](https://registry.terraform.io/providers/cyrilgdn/postgresql/latest/docs/resources/grant_role) | resource |
| [postgresql_role.role](https://registry.terraform.io/providers/cyrilgdn/postgresql/latest/docs/resources/role) | resource |
| [random_password.user_password](https://registry.terraform.io/providers/hashicorp/random/latest/docs/resources/password) | resource |

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| <a name="input_additional_tag_map"></a> [additional\_tag\_map](#input\_additional\_tag\_map) | Additional key-value pairs to add to each map in `tags_as_list_of_maps`. Not added to `tags` or `id`.<br/>This is for some rare cases where resources want additional configuration of tags<br/>and therefore take a list of maps with tag key, value, and additional configuration. | `map(string)` | `{}` | no |
| <a name="input_attributes"></a> [attributes](#input\_attributes) | ID element. Additional attributes (e.g. `workers` or `cluster`) to add to `id`,<br/>in the order they appear in the list. New attributes are appended to the<br/>end of the list. The elements of the list are joined by the `delimiter`<br/>and treated as a single ID element. | `list(string)` | `[]` | no |
| <a name="input_context"></a> [context](#input\_context) | Single object for setting entire context at once.<br/>See description of individual variables for details.<br/>Leave string and numeric variables as `null` to use default value.<br/>Individual variable settings (non-null) override settings in context object,<br/>except for attributes, tags, and additional\_tag\_map, which are merged. | `any` | <pre>{<br/>  "additional_tag_map": {},<br/>  "attributes": [],<br/>  "delimiter": null,<br/>  "descriptor_formats": {},<br/>  "enabled": true,<br/>  "environment": null,<br/>  "id_length_limit": null,<br/>  "label_key_case": null,<br/>  "label_order": [],<br/>  "label_value_case": null,<br/>  "labels_as_tags": [<br/>    "unset"<br/>  ],<br/>  "name": null,<br/>  "namespace": null,<br/>  "regex_replace_chars": null,<br/>  "stage": null,<br/>  "tags": {},<br/>  "tenant": null<br/>}</pre> | no |
| <a name="input_databases"></a> [databases](#input\_databases) | The logical database to create and configure | <pre>list(object({<br/>    name             = string<br/>    connection_limit = optional(number)<br/>  }))</pre> | `[]` | no |
| <a name="input_delimiter"></a> [delimiter](#input\_delimiter) | Delimiter to be used between ID elements.<br/>Defaults to `-` (hyphen). Set to `""` to use no delimiter at all. | `string` | `null` | no |
| <a name="input_descriptor_formats"></a> [descriptor\_formats](#input\_descriptor\_formats) | Describe additional descriptors to be output in the `descriptors` output map.<br/>Map of maps. Keys are names of descriptors. Values are maps of the form<br/>`{<br/>   format = string<br/>   labels = list(string)<br/>}`<br/>(Type is `any` so the map values can later be enhanced to provide additional options.)<br/>`format` is a Terraform format string to be passed to the `format()` function.<br/>`labels` is a list of labels, in order, to pass to `format()` function.<br/>Label values will be normalized before being passed to `format()` so they will be<br/>identical to how they appear in `id`.<br/>Default is `{}` (`descriptors` output will be empty). | `any` | `{}` | no |
| <a name="input_enabled"></a> [enabled](#input\_enabled) | Set to false to prevent the module from creating any resources | `bool` | `null` | no |
| <a name="input_environment"></a> [environment](#input\_environment) | ID element. Usually used for region e.g. 'uw2', 'us-west-2', OR role 'prod', 'staging', 'dev', 'UAT' | `string` | `null` | no |
| <a name="input_id_length_limit"></a> [id\_length\_limit](#input\_id\_length\_limit) | Limit `id` to this many characters (minimum 6).<br/>Set to `0` for unlimited length.<br/>Set to `null` for keep the existing setting, which defaults to `0`.<br/>Does not affect `id_full`. | `number` | `null` | no |
| <a name="input_label_key_case"></a> [label\_key\_case](#input\_label\_key\_case) | Controls the letter case of the `tags` keys (label names) for tags generated by this module.<br/>Does not affect keys of tags passed in via the `tags` input.<br/>Possible values: `lower`, `title`, `upper`.<br/>Default value: `title`. | `string` | `null` | no |
| <a name="input_label_order"></a> [label\_order](#input\_label\_order) | The order in which the labels (ID elements) appear in the `id`.<br/>Defaults to ["namespace", "environment", "stage", "name", "attributes"].<br/>You can omit any of the 6 labels ("tenant" is the 6th), but at least one must be present. | `list(string)` | `null` | no |
| <a name="input_label_value_case"></a> [label\_value\_case](#input\_label\_value\_case) | Controls the letter case of ID elements (labels) as included in `id`,<br/>set as tag values, and output by this module individually.<br/>Does not affect values of tags passed in via the `tags` input.<br/>Possible values: `lower`, `title`, `upper` and `none` (no transformation).<br/>Set this to `title` and set `delimiter` to `""` to yield Pascal Case IDs.<br/>Default value: `lower`. | `string` | `null` | no |
| <a name="input_labels_as_tags"></a> [labels\_as\_tags](#input\_labels\_as\_tags) | Set of labels (ID elements) to include as tags in the `tags` output.<br/>Default is to include all labels.<br/>Tags with empty values will not be included in the `tags` output.<br/>Set to `[]` to suppress all generated tags.<br/>**Notes:**<br/>  The value of the `name` tag, if included, will be the `id`, not the `name`.<br/>  Unlike other `null-label` inputs, the initial setting of `labels_as_tags` cannot be<br/>  changed in later chained modules. Attempts to change it will be silently ignored. | `set(string)` | <pre>[<br/>  "default"<br/>]</pre> | no |
| <a name="input_name"></a> [name](#input\_name) | ID element. Usually the component or solution name, e.g. 'app' or 'jenkins'.<br/>This is the only ID element not also included as a `tag`.<br/>The "name" tag is set to the full `id` string. There is no tag with the value of the `name` input. | `string` | `null` | no |
| <a name="input_namespace"></a> [namespace](#input\_namespace) | ID element. Usually an abbreviation of your organization name, e.g. 'eg' or 'cp', to help ensure generated IDs are globally unique | `string` | `null` | no |
| <a name="input_regex_replace_chars"></a> [regex\_replace\_chars](#input\_regex\_replace\_chars) | Terraform regular expression (regex) string.<br/>Characters matching the regex will be removed from the ID elements.<br/>If not set, `"/[^a-zA-Z0-9-]/"` is used to remove all characters other than hyphens, letters and digits. | `string` | `null` | no |
| <a name="input_roles"></a> [roles](#input\_roles) | List of static postgres roles to create and related permissions. These are for applications that use static credentials and don't use IAM DB Auth. See defaults: https://registry.terraform.io/providers/cyrilgdn/postgresql/latest/docs/resources/postgresql_role | <pre>list(object({<br/>    # Role attributes. See defaults: https://registry.terraform.io/providers/cyrilgdn/postgresql/latest/docs/resources/postgresql_role<br/>    name                      = string<br/>    superuser                 = optional(bool)<br/>    create_database           = optional(bool)<br/>    create_role               = optional(bool)<br/>    inherit                   = optional(bool)<br/>    login                     = optional(bool)<br/>    replication               = optional(bool)<br/>    bypass_row_level_security = optional(bool)<br/>    connection_limit          = optional(number)<br/>    encrypted_password        = optional(bool)<br/>    password                  = optional(string)<br/>    roles                     = optional(list(string)) # memberships; not authoritative, see README "Role membership"<br/>    search_path               = optional(list(string))<br/>    valid_until               = optional(string)<br/>    skip_drop_role            = optional(bool)<br/>    skip_reassign_owned       = optional(bool)<br/>    statement_timeout         = optional(number)<br/>    assume_role               = optional(string)<br/><br/>    # Grants for this role. Each grant's `role` defaults to this entry's `name`.<br/>    default_privileges = optional(list(object({<br/>      role        = optional(string) # defaults to the parent role's name<br/>      key         = optional(string) # needed only to tell apart entries that otherwise share a key<br/>      database    = string<br/>      schema      = string<br/>      owner       = string<br/>      object_type = string<br/>      privileges  = list(string)<br/>    })))<br/>    database_grants = optional(list(object({<br/>      role        = optional(string) # defaults to the parent role's name<br/>      database    = string<br/>      object_type = optional(string, "database")<br/>      privileges  = list(string)<br/>    })))<br/>    schema_grants = optional(list(object({<br/>      role        = optional(string) # defaults to the parent role's name<br/>      database    = string<br/>      schema      = string<br/>      object_type = optional(string, "schema")<br/>      privileges  = list(string)<br/>    })))<br/>    sequence_grants = optional(list(object({<br/>      role        = optional(string) # defaults to the parent role's name<br/>      key         = optional(string) # needed only to tell apart entries that otherwise share a key<br/>      database    = string<br/>      schema      = string<br/>      object_type = optional(string, "sequence")<br/>      objects     = optional(list(string))<br/>      privileges  = list(string)<br/>    })))<br/>    table_grants = optional(list(object({<br/>      role        = optional(string) # defaults to the parent role's name<br/>      key         = optional(string) # needed only to tell apart entries that otherwise share a key<br/>      database    = string<br/>      schema      = string<br/>      object_type = optional(string, "table")<br/>      objects     = optional(list(string))<br/>      privileges  = list(string)<br/>    })))<br/>  }))</pre> | `[]` | no |
| <a name="input_stage"></a> [stage](#input\_stage) | ID element. Usually used to indicate role, e.g. 'prod', 'staging', 'source', 'build', 'test', 'deploy', 'release' | `string` | `null` | no |
| <a name="input_tags"></a> [tags](#input\_tags) | Additional tags (e.g. `{'BusinessUnit': 'XYZ'}`).<br/>Neither the tag keys nor the tag values will be modified by this module. | `map(string)` | `{}` | no |
| <a name="input_tenant"></a> [tenant](#input\_tenant) | ID element \_(Rarely used, not included by default)\_. A customer identifier, indicating who this instance of a resource is for | `string` | `null` | no |

## Outputs

| Name | Description |
|------|-------------|
| <a name="output_database_access"></a> [database\_access](#output\_database\_access) | n/a |
| <a name="output_databases"></a> [databases](#output\_databases) | n/a |
| <a name="output_default_privileges"></a> [default\_privileges](#output\_default\_privileges) | n/a |
| <a name="output_role_memberships"></a> [role\_memberships](#output\_role\_memberships) | Role memberships, keyed by `<role>/<granted role>` |
| <a name="output_roles"></a> [roles](#output\_roles) | All created roles, keyed by role name |
| <a name="output_schema_access"></a> [schema\_access](#output\_schema\_access) | n/a |
| <a name="output_sequence_access"></a> [sequence\_access](#output\_sequence\_access) | n/a |
| <a name="output_table_access"></a> [table\_access](#output\_table\_access) | n/a |
<!-- markdownlint-enable MD060 -->
<!-- prettier-ignore-end -->
<!-- END OF PRE-COMMIT-TERRAFORM DOCS HOOK -->

## Built By

Powered by the [Masterpoint team](https://masterpoint.io/who-we-are/) and driven forward by contributions from the community ❤️

[![Contributors][contributors-image]][contributors-url]

## Contribution Guidelines

Contributions are welcome and appreciated!

Found an issue or want to request a feature? [Open an issue][issues-url]

Want to fix a bug you found or add some functionality? Fork, clone, commit, push, and PR — we'll check it out.

## Who We Are 𐦂𖨆𐀪𖠋

Established in 2016, Masterpoint is a team of experienced software and platform engineers specializing in Infrastructure as Code (IaC). We provide expert guidance to organizations of all sizes, helping them leverage the latest IaC practices to accelerate their engineering teams.

### Our Mission

Our mission is to simplify cloud infrastructure so developers can innovate faster, safer, and with greater confidence. By open-sourcing tools and modules that we use internally, we aim to contribute back to the community, promoting consistency, quality, and security.

### Our Commitments

- 🌟 **Open Source**: We live and breathe open source, contributing to and maintaining hundreds of projects across multiple organizations.
- 🌎 **1% for the Planet**: Demonstrating our commitment to environmental sustainability, we are proud members of [1% for the Planet](https://www.onepercentfortheplanet.org), pledging to donate 1% of our annual sales to environmental nonprofits.
- 🇺🇦 **1% Towards Ukraine**: With team members and friends affected by the ongoing [Russo-Ukrainian war](https://en.wikipedia.org/wiki/Russo-Ukrainian_War), we donate 1% of our annual revenue to invasion relief efforts, supporting organizations providing aid to those in need. [Here's how you can help Ukraine with just a few clicks](https://masterpoint.io/updates/supporting-ukraine/).

## Connect With Us

We're active members of the community and are always publishing content, giving talks, and sharing our hard earned expertise. Here are a few ways you can see what we're up to:

[![LinkedIn][linkedin-badge]][linkedin-url] [![Newsletter][newsletter-badge]][newsletter-url] [![Blog][blog-badge]][blog-url] [![YouTube][youtube-badge]][youtube-url]

... and be sure to connect with our founder, [Matt Gowie](https://www.linkedin.com/in/gowiem/).

## License

[Apache License, Version 2.0][license-url].

[![Open Source Initiative][osi-image]][license-url]

Copyright © 2016-2025 [Masterpoint Consulting LLC](https://masterpoint.io/)

<!-- MARKDOWN LINKS & IMAGES -->

[banner-image]: https://masterpoint-public.s3.us-west-2.amazonaws.com/v2/standard-long-fullcolor.png
[license-url]: https://opensource.org/license/apache-2-0
[osi-image]: https://i0.wp.com/opensource.org/wp-content/uploads/2023/03/cropped-OSI-horizontal-large.png?fit=250%2C229&ssl=1
[linkedin-badge]: https://img.shields.io/badge/LinkedIn-Follow-0A66C2?style=for-the-badge&logoColor=white
[linkedin-url]: https://www.linkedin.com/company/masterpoint-consulting
[blog-badge]: https://img.shields.io/badge/Blog-IaC_Insights-55C1B4?style=for-the-badge&logoColor=white
[blog-url]: https://masterpoint.io/updates/
[newsletter-badge]: https://img.shields.io/badge/Newsletter-Subscribe-ECE295?style=for-the-badge&logoColor=222222
[newsletter-url]: https://newsletter.masterpoint.io/
[youtube-badge]: https://img.shields.io/badge/YouTube-Subscribe-D191BF?style=for-the-badge&logo=youtube&logoColor=white
[youtube-url]: https://www.youtube.com/channel/UCeeDaO2NREVlPy9Plqx-9JQ
[release-badge]: https://img.shields.io/github/v/release/masterpointio/terraform-postgres-config-dbs-users-roles?color=0E383A&label=Release&style=for-the-badge&logo=github&logoColor=white
[latest-release]: https://github.com/masterpointio/terraform-postgres-config-dbs-users-roles/releases/latest
[contributors-image]: https://contrib.rocks/image?repo=masterpointio/terraform-postgres-config-dbs-users-roles
[contributors-url]: https://github.com/masterpointio/terraform-postgres-config-dbs-users-roles/graphs/contributors
[issues-url]: https://github.com/masterpointio/terraform-postgres-config-dbs-users-roles/issues
