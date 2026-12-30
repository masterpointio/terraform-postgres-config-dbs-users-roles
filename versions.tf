terraform {
  required_version = ">= 1.0"
  required_providers {
    postgresql = {
      source = "cyrilgdn/postgresql"
      # 1.9 is the first release with postgresql_grant_role
      version = ">= 1.9"
    }
    random = {
      source  = "hashicorp/random"
      version = ">= 3"
    }
  }

}
