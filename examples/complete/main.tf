# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║                     COMPLETE EXAMPLE - SCALEWAY IAM MODULE                    ║
# ║                                                                                ║
# ║  This example demonstrates all features of the Scaleway IAM module:           ║
# ║  - Applications (service accounts)                                            ║
# ║  - API Keys with expiration and Secret Manager secret storage                 ║
# ║  - Groups with memberships (applications and module users)                    ║
# ║  - Policies with organization and project-level rules and conditions          ║
# ║  - Users with invitation settings                                             ║
# ║  - SSH Keys                                                                    ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

# ==============================================================================
# Variables for the example
# ==============================================================================

variable "organization_id" {
  description = "Your Scaleway Organization ID"
  type        = string
}

variable "project_id" {
  description = "Your Scaleway Project ID"
  type        = string
}

# ==============================================================================
# Secret Manager secret receiving the secret key of one API key
# ==============================================================================
# The module does not create the secret. Reading the latest secret key later,
# for example in a consumer configuration:
#
#   ephemeral "scaleway_secret_version" "terraform_key" {
#     secret_id = scaleway_secret.terraform_key.id
#     revision  = "latest_enabled"
#   }

resource "scaleway_secret" "terraform_key" {
  name       = "iam-terraform-api-key"
  project_id = var.project_id
}

# ==============================================================================
# IAM Module - Complete Configuration
# ==============================================================================

module "iam" {
  source = "../.."

  organization_id = var.organization_id

  # Default project of the SSH keys and API keys that set none
  project_id = var.project_id

  # Global tags applied to all resources
  # Note: Scaleway tags cannot contain colons, use = or _ instead
  tags = [
    "environment=production",
    "managed-by=terraform",
    "example=complete"
  ]

  # ---------------------------------------------------------------------------
  # Security Configuration
  # ---------------------------------------------------------------------------
  # Production security settings

  enable_deletion_protection = false # Prevent accidental deletion
  require_api_key_expiration = false # Set to true in production

  # Explicit opt-out of the secure default (true): keys without secret_id are
  # accepted and their secret key lands in the state (read it from the
  # sensitive api_key_secret_keys output). Remove this line in production and
  # give every key a secret_id.
  require_api_key_secret_id = false

  # ---------------------------------------------------------------------------
  # Applications (Service Accounts)
  # ---------------------------------------------------------------------------
  # Create service accounts for automation and CI/CD pipelines

  applications = {
    terraform = {
      name        = "terraform-automation"
      description = "Terraform/OpenTofu infrastructure automation"
      tags        = ["automation", "infrastructure"]
    }

    github_actions = {
      name        = "github-actions-pipeline"
      description = "GitHub Actions deployment pipeline"
      tags        = ["cicd", "github"]
    }

    monitoring = {
      name        = "monitoring-service"
      description = "Monitoring and observability service"
      tags        = ["monitoring", "readonly"]
    }

    backup = {
      name        = "backup-service"
      description = "Automated backup service"
      tags        = ["backup", "automation"]
    }
  }

  # ---------------------------------------------------------------------------
  # API Keys
  # ---------------------------------------------------------------------------
  # Create API keys for applications with appropriate expiration

  api_keys = {
    terraform_key = {
      application_key = "terraform"
      description     = "Terraform automation API key"
      # The secret key goes to Secret Manager and never reaches the state
      secret_id = scaleway_secret.terraform_key.id
      # No expiration for long-running automation
    }

    # The keys below set no default_project_id: it falls back to project_id,
    # and they have no secret_id (allowed by the opt-out above).
    github_actions_key = {
      application_key = "github_actions"
      description     = "GitHub Actions deployment key"
      expires_at      = "2027-12-31T23:59:59Z"
    }

    monitoring_key = {
      application_key = "monitoring"
      description     = "Monitoring service read-only key"
      expires_at      = "2027-06-30T23:59:59Z"
    }

    backup_key = {
      application_key = "backup"
      description     = "Backup service API key"
      expires_at      = "2027-12-31T23:59:59Z"
    }
  }

  # ---------------------------------------------------------------------------
  # Groups
  # ---------------------------------------------------------------------------
  # Organize users and applications by role

  groups = {
    admins = {
      name             = "organization-admins"
      description      = "Full administrative access to all resources"
      tags             = ["admin", "privileged"]
      application_keys = ["terraform"]
      # A user invited by this module, added to the group in the same apply
      user_keys = ["admin"]
    }

    developers = {
      name             = "developers"
      description      = "Development team with project-level access"
      tags             = ["development"]
      application_keys = ["github_actions"]
    }

    readonly = {
      name             = "readonly-users"
      description      = "Read-only access for monitoring and auditing"
      tags             = ["readonly", "audit"]
      application_keys = ["monitoring"]
    }

    backup_operators = {
      name             = "backup-operators"
      description      = "Backup and restore operations"
      tags             = ["backup", "operations"]
      application_keys = ["backup"]
    }
  }

  # ---------------------------------------------------------------------------
  # Policies
  # ---------------------------------------------------------------------------
  # Define access permissions. A policy has exactly one principal: group_key,
  # application_key, user_id or no_principal = true.

  policies = {
    admin_full_access = {
      name        = "admin-full-access"
      description = "Full administrative access to all organization resources"
      group_key   = "admins"
      tags        = ["admin", "full-access"]
      rules = [
        {
          permission_set_names = ["AllProductsFullAccess"]
          organization_wide    = true
        }
      ]
    }

    # One rule per scope: organization-wide and project-level permission sets
    # cannot share a rule
    developer_project_access = {
      name        = "developer-project-access"
      description = "Developer access to specific projects"
      group_key   = "developers"
      tags        = ["developer", "project-access"]
      rules = [
        {
          permission_set_names = [
            "InstancesFullAccess",
            "ContainersFullAccess",
            "ObjectStorageFullAccess",
            "RelationalDatabasesFullAccess"
          ]
          project_ids = [var.project_id]
        },
        {
          permission_set_names = ["IAMReadOnly"]
          organization_wide    = true
        }
      ]
    }

    # A rule condition (CEL expression) restricts when the rule applies, here
    # to an IP allow-list (documentation range: replace it with your own)
    readonly_organization = {
      name        = "readonly-organization"
      description = "Read-only access to organization resources"
      group_key   = "readonly"
      tags        = ["readonly"]
      rules = [
        {
          permission_set_names = ["AllProductsReadOnly"]
          organization_wide    = true
          condition            = "request.ip in ['203.0.113.0/24']"
        }
      ]
    }

    # Attached to an application directly instead of a group
    backup_access = {
      name            = "backup-storage-access"
      description     = "Access for backup operations on Object Storage"
      application_key = "backup"
      tags            = ["backup", "storage"]
      rules = [
        {
          permission_set_names = ["ObjectStorageFullAccess"]
          project_ids          = [var.project_id]
        }
      ]
    }
  }

  # ---------------------------------------------------------------------------
  # Users (Optional - uncomment to invite users)
  # ---------------------------------------------------------------------------
  # Note: Creating users sends invitation emails

  users = {
    admin = {
      email               = "admin@example.com"
      username            = "admin"
      tags                = ["admin"]
      send_welcome_email  = true
      send_password_email = false # Requires password field if true
    }

    # developer = {
    #   email               = "developer@example.com"
    #   username            = "developer"
    #   tags                = ["developer"]
    #   send_welcome_email  = true
    #   send_password_email = true
    # }
  }

  # ---------------------------------------------------------------------------
  # SSH Keys
  # ---------------------------------------------------------------------------
  # SSH keys for Instance access

  ssh_keys = {
    admin_key = {
      name       = "admin-workstation"
      public_key = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIGk2xmMQnPM0XPxrwJGhLhmEHJnLlHjWwBkXxoYkMvy5 admin@example.com"
      disabled   = false
    }

    ci_deploy_key = {
      name       = "github-actions-deploy"
      public_key = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIHUzjJHLXtGqIWPQGMvaRWYYWDMRVGNZLJzgNc4VO1Yf github-actions@example.com"
      disabled   = false
    }

    emergency_access = {
      name       = "emergency-access"
      public_key = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIPkBEDKDj8qjGPnGbyuLpH8MsP6dtu0sftGmSYJLFkdR emergency@example.com"
      # IMPORTANT: Scaleway API requires SSH keys to be created with disabled=false first.
      # To disable this key after creation:
      # 1. Apply with disabled = false (creates the key)
      # 2. Change to disabled = true and apply again (disables the key)
      disabled = false
    }
  }
}
