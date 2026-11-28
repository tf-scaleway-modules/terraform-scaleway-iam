<p align="center">
  <img src="https://raw.githubusercontent.com/tf-scaleway-modules/.github/main/profile/assets/modules/tf-scaleway-iam-logo.png" alt="TF Scaleway IAM" width="600">
</p>

# Scaleway IAM Terraform Module

[![License: Apache 2.0][apache-shield]][apache]
[![OpenTofu | Terraform >= 1.11][terraform-badge]][terraform-url]
[![Scaleway provider ~> 2.89][scaleway-badge]][scaleway-url]
[![Latest release][release-badge]][release-url]
[![Pipeline status][pipeline-badge]][pipeline-url]
[![GitHub mirror][github-badge]][github-url]

A **production-ready** Terraform/OpenTofu module for creating and managing Scaleway IAM (Identity and Access Management) resources.

## Overview

This module provides comprehensive IAM management for Scaleway, enabling you to:

- Create and manage **Applications** (service accounts) for automation
- Generate **API Keys** with configurable expiration
- Organize identities using **Groups** with flexible membership
- Define access controls through **Policies** with fine-grained rules
- Invite and manage **Users** with customizable onboarding
- Manage **SSH Keys** for Instance access

### Key Features

- **Complete IAM Coverage**: Manage all Scaleway IAM resources from a single module
- **Flexible Architecture**: Use only the features you need
- **Security Best Practices**: Built-in validation, sensitive output handling, and expiration support
- **Production Ready**: Comprehensive outputs for integration with other modules
- **Well Documented**: Extensive inline documentation and examples

## Quick Start

### Prerequisites

- OpenTofu >= 1.11.0 or Terraform >= 1.11.0
- Scaleway account with appropriate permissions
- Organization ID from Scaleway Console

### Minimal Example

```hcl
module "iam" {
  source = "path/to/scaleway-iam"

  organization_id = "xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx"
  project_id      = "xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx"

  # Create a Terraform automation application with API key
  applications = {
    terraform = {
      name        = "terraform"
      description = "Terraform automation"
    }
  }

  # Every key needs a Secret Manager secret by default (require_api_key_secret_id)
  api_keys = {
    terraform_key = {
      application_key = "terraform"
      description     = "Terraform API key"
      secret_id       = "fr-par/xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx"
    }
  }
}

# The access key is public; the secret key is read from the secret
output "access_key" {
  value = module.iam.api_keys["terraform_key"].access_key
}
```

## Usage Examples

### Complete IAM Setup

```hcl
module "iam" {
  source = "path/to/scaleway-iam"

  organization_id = var.organization_id
  project_id      = var.project_id

  tags = ["environment=production", "managed-by=terraform"]

  # Applications
  applications = {
    terraform = {
      name        = "terraform-automation"
      description = "Infrastructure automation"
      tags        = ["automation"]
    }
    cicd = {
      name        = "gitlab-ci"
      description = "CI/CD pipeline"
      tags        = ["ci-cd"]
    }
  }

  # API Keys
  api_keys = {
    terraform_key = {
      application_key = "terraform"
      description     = "Terraform key"
      secret_id       = var.terraform_secret_id # default_project_id falls back to project_id
    }
    cicd_key = {
      application_key = "cicd"
      description     = "CI/CD key"
      expires_at      = "2027-12-31T23:59:59Z"
      secret_id       = var.cicd_secret_id
    }
  }

  # Groups
  groups = {
    admins = {
      name             = "admins"
      description      = "Administrators"
      application_keys = ["terraform"]
    }
    developers = {
      name             = "developers"
      description      = "Development team"
      application_keys = ["cicd"]
    }
  }

  # Policies
  policies = {
    admin_policy = {
      name      = "admin-full-access"
      group_key = "admins"
      rules = [{
        permission_set_names = ["AllProductsFullAccess"]
        organization_wide    = true
        condition            = "request.ip in ['203.0.113.0/24']" # optional CEL condition
      }]
    }
    dev_policy = {
      name      = "developer-access"
      group_key = "developers"
      rules = [{
        permission_set_names = ["InstancesFullAccess", "ObjectStorageFullAccess"]
        project_ids          = [var.project_id]
      }]
    }
  }

  # SSH Keys
  ssh_keys = {
    admin_key = {
      name       = "admin-laptop"
      public_key = file("~/.ssh/id_ed25519.pub")
    }
  }
}
```

### User Management

```hcl
module "iam" {
  source = "path/to/scaleway-iam"

  organization_id = var.organization_id

  users = {
    admin = {
      email               = "admin@example.com"
      username            = "admin"
      tags                = ["admin"]
      send_welcome_email  = true
      send_password_email = false  # Set to true only if password field is set
    }
    developer = {
      email               = "dev@example.com"
      username            = "developer"
      tags                = ["developer"]
      send_welcome_email  = true
      send_password_email = false
    }
  }

  groups = {
    admins = {
      name      = "admins"
      user_keys = ["admin"]                                  # user invited above, added in the same apply
      user_ids  = ["xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx"] # existing users, by ID
    }
  }
}
```

The module declares external membership on every group and manages members only through `application_keys`, `user_keys` and `user_ids`. A group with empty lists gets no member from the module, so members added elsewhere are left alone.

### Input reference

Every map input is keyed by a stable reference of your choice. The key becomes part of the resource address and is what other inputs point to (`application_key`, `group_key`, `user_keys`), so renaming it replaces the resource. A `Default` of `-` means the attribute is required. See also Security Best Practices for API keys, deletion protection, policies and SSH keys.

#### organization_id and project_id

`organization_id` is the Scaleway Organization ID (UUID, required), found in the Console under Organization Settings; the organization is the top-level entity of the Scaleway hierarchy. `project_id` (UUID, default `null`) matters for two settings only, because IAM resources are organization-scoped: the project of an SSH key (`ssh_keys[*].project_id`) and the default project of an API key (`api_keys[*].default_project_id`). Each falls back to `project_id` when unset on the entry. With `null`, the provider default project applies.

#### tags

List of strings applied to every resource that supports tagging, for example `["env=prod", "team=devops"]` (environment, cost allocation, `managed-by=terraform`). The module does not validate tags; the Scaleway API enforces its own tag rules.

#### enable_deletion_protection

Protects every application, group and policy with a `terraform_data` guard carrying `prevent_destroy`. See Deletion Protection for what fails and how to lift protection. Set it to `false` at creation for development environments.

#### require_api_key_expiration

When `true`, the plan fails (resource precondition on the API key) if any API key has no `expires_at`. Default `false`; a security best practice to ensure credentials are rotated.

#### require_api_key_secret_id

When `true` (default), the plan fails (resource precondition on the API key) if any API key has no `secret_id`, so no API key secret lands in the state. Either set `secret_id` on the key (this replaces an existing key without one: treat it as a rotation) or opt out with `false`, in which case the secret key of such keys is stored in the state and exposed by the sensitive `api_key_secret_keys` output.

#### applications

Applications are non-human identities (service accounts): programmatic access through API keys, fine-grained permissions through policies, and an audit trail separate from human users.

| Attribute | Type | Default | Description |
|-----------|------|---------|-------------|
| `name` | `string` | - | Application name; starts with a letter, then letters, digits, `-` or `_`, 63 characters at most. |
| `description` | `string` | `""` | Application description. |
| `tags` | `list(string)` | `[]` | Tags merged with the global `tags`. |

```hcl
applications = {
  terraform = {
    name        = "terraform-automation"
    description = "Terraform infrastructure management"
    tags        = ["automation", "terraform"]
  }
}
```

#### api_keys

API keys authenticate programmatic access to Scaleway APIs. Each key sets exactly one of `application_key` or `user_id`, never both.

| Attribute | Type | Default | Description |
|-----------|------|---------|-------------|
| `application_key` | `string` | `null` | Key of an entry of `applications`. |
| `user_id` | `string` | `null` | UUID of an existing IAM user. |
| `description` | `string` | `""` | API key description. |
| `expires_at` | `string` | `null` | Expiration date, UTC, `YYYY-MM-DDTHH:MM:SSZ`. Required for every key when `require_api_key_expiration` is `true`. |
| `default_project_id` | `string` | `null` | Default project of the key (UUID); falls back to `project_id`. |
| `secret_id` | `string` | `null` | ID of an existing Secret Manager secret (UUID or `<region>/<uuid>`) that receives the secret key as a new secret version. The secret key is then kept out of the state and the module outputs (absent from `api_key_secret_keys`). The module does not create or manage the secret. Required for every key while `require_api_key_secret_id` is `true`. Changing it on an existing key replaces the key (new access key and secret key): treat it as a rotation. |

```hcl
api_keys = {
  terraform_key = {
    application_key    = "terraform"
    description        = "Terraform automation key"
    expires_at         = "2025-12-31T23:59:59Z"
    default_project_id = "xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx"
    secret_id          = "fr-par/xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx"
  }
  user_automation = {
    user_id     = "xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx"
    description = "Personal automation key for admin user"
  }
}
```

Security notes: set `expires_at` for time-limited access, prefer application keys over user keys, rotate keys regularly, and never expose keys in logs or version control.

#### groups

Groups enable collective permission management: they gather related users and applications, let one policy reach several identities, and simplify permission audits. Organize groups by role or function rather than by team.

| Attribute | Type | Default | Description |
|-----------|------|---------|-------------|
| `name` | `string` | - | Group name; same format as application names. |
| `description` | `string` | `""` | Group description. |
| `tags` | `list(string)` | `[]` | Tags merged with the global `tags`. |
| `application_keys` | `list(string)` | `[]` | Keys of `applications` to add as members. |
| `user_keys` | `list(string)` | `[]` | Keys of `users` (invited by this module, added in the same apply). |
| `user_ids` | `list(string)` | `[]` | UUIDs of existing users. Unique per group, and no two may share their first 8 characters (membership keys derive from them). |

The module declares external membership on every group and manages members only through these lists. A group with empty lists gets no member from the module, so members added elsewhere (console, other configuration) are left alone.

```hcl
groups = {
  developers = {
    name             = "developers"
    description      = "Development team access"
    application_keys = ["cicd"]
    user_keys        = ["alice"]
    user_ids         = ["xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx"]
  }
}
```

#### policies

Policies grant permissions to a user, group or application through rules. A policy can have several rules for different scopes.

| Attribute | Type | Default | Description |
|-----------|------|---------|-------------|
| `name` | `string` | - | Policy name; same format as application names. |
| `description` | `string` | `""` | Policy description. |
| `tags` | `list(string)` | `[]` | Tags merged with the global `tags`. |
| `no_principal` | `bool` | `false` | `true` for a reusable template without principal. |
| `user_id` | `string` | `null` | UUID of an existing user. |
| `group_key` | `string` | `null` | Key of an entry of `groups`. |
| `application_key` | `string` | `null` | Key of an entry of `applications`. |
| `rules` | `list(object)` | - | At least one rule, see below. |

A policy has exactly one principal: `user_id`, `group_key`, `application_key`, or `no_principal = true`.

Each rule:

| Attribute | Type | Default | Description |
|-----------|------|---------|-------------|
| `permission_set_names` | `list(string)` | - | Predefined permission sets to grant (see Common Permission Sets); at least one. All must share a scope (organization or project): the provider (2.89.0 and later) rejects a mixed rule at plan time, so split it into two rules. |
| `organization_wide` | `bool` | `false` | `true` for organization-wide permissions (the module passes `organization_id`); exclusive with `project_ids`. |
| `project_ids` | `list(string)` | `[]` | Project UUIDs for project-scoped permissions. |
| `condition` | `string` | `null` | CEL expression restricting when the rule applies, passed unchanged, for example an IP allow-list `request.ip in ['203.0.113.0/24']`. |

```hcl
policies = {
  admin_policy = {
    name        = "admin-full-access"
    description = "Full administrative access"
    group_key   = "admins"
    rules = [
      {
        permission_set_names = ["AllProductsFullAccess"]
        organization_wide    = true
        condition            = "request.ip in ['203.0.113.0/24']"
      }
    ]
  }
  dev_policy = {
    name      = "developer-access"
    group_key = "developers"
    rules = [
      {
        permission_set_names = ["InstancesFullAccess", "ObjectStorageFullAccess"]
        project_ids          = ["xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx"]
      }
    ]
  }
}
```

#### users

Creating a user sends an invitation email to the given address; the user must accept it to complete account setup. Users can join groups in the same apply through `groups[*].user_keys` and receive policies through their groups. For automated access, prefer applications over users.

| Attribute | Type | Default | Description |
|-----------|------|---------|-------------|
| `email` | `string` | - | Email address receiving the invitation. |
| `username` | `string` | - | Username; same format as application names. |
| `tags` | `list(string)` | `[]` | Tags. |
| `send_password_email` | `bool` | `false` | Send a password email. |
| `send_welcome_email` | `bool` | `true` | Send the welcome email. |

```hcl
users = {
  developer = {
    email               = "dev@example.com"
    username            = "developer"
    tags                = ["developer"]
    send_password_email = true
    send_welcome_email  = true
  }
}
```

#### ssh_keys

SSH keys give access to Instances and other resources that support SSH authentication. A key is created in its own `project_id`, otherwise in the module `project_id`, otherwise in the provider default project.

| Attribute | Type | Default | Description |
|-----------|------|---------|-------------|
| `name` | `string` | - | Key name; same format as application names. |
| `public_key` | `string` | - | Public key (`ssh-rsa`, `ssh-ed25519` or `ecdsa-sha2-nistp256/384/521`), inline or through `file()`. |
| `project_id` | `string` | `null` | Project UUID. |
| `disabled` | `bool` | `false` | Whether the key is disabled. |

The Scaleway API does not support creating a key with `disabled = true`: apply once with `disabled = false` (key created), then apply again with `disabled = true`.

```hcl
ssh_keys = {
  ci_key = {
    name       = "gitlab-ci"
    public_key = file("~/.ssh/gitlab-ci.pub")
    disabled   = false
  }
}
```

Security notes: use Ed25519 or RSA 4096-bit keys, protect private keys with passphrases, rotate keys regularly, and remove unused keys promptly.

#### Output contents

| Output | Entries (keyed like the matching input) |
|--------|-----------------------------------------|
| `applications` | `id`, `name`, `description`, `created_at`, `updated_at`, `editable` |
| `api_keys` | `id`, `access_key`, `description`, `created_at`, `expires_at`; never the secret key |
| `api_key_secret_keys` | Sensitive; secret key of the keys WITHOUT `secret_id` only (stored in state) |
| `groups` | `id`, `name`, `description`, `created_at`, `updated_at` |
| `group_memberships` | `applications` and `users` maps with `group_id` and `application_id` or `user_id` |
| `policies` | `id`, `name`, `description`, `created_at`, `updated_at`, `editable` |
| `users` | `id`, `created_at`, `updated_at`, `status`, `type` (owner, guest, ...), `mfa`, `locked`; no email address |
| `user_details` | Sensitive; adds `email`, `username`, `deletable`, `last_login_at` (PII) |
| `ssh_keys` | `id`, `name`, `fingerprint`, `created_at`, `updated_at`, `project_id`, `disabled`; no public key |
| `security_audit` | Lists of input keys: `api_keys_without_expiration`, `api_keys_with_expiration` (any `expires_at`, not a time window), `api_keys_secret_in_state`, `users_without_mfa`, `disabled_ssh_keys`, `active_ssh_keys` |

## Architecture

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                           Scaleway Organization                              │
├─────────────────────────────────────────────────────────────────────────────┤
│                                                                              │
│  ┌─────────────┐    ┌─────────────┐    ┌─────────────┐    ┌─────────────┐  │
│  │ Application │    │ Application │    │    User     │    │    User     │  │
│  │ (terraform) │    │   (cicd)    │    │  (admin)    │    │ (developer) │  │
│  └──────┬──────┘    └──────┬──────┘    └──────┬──────┘    └──────┬──────┘  │
│         │                  │                  │                  │          │
│         │                  │                  │                  │          │
│         ▼                  ▼                  ▼                  ▼          │
│  ┌─────────────┐    ┌─────────────┐                                         │
│  │   API Key   │    │   API Key   │                                         │
│  │(terraform_k)│    │  (cicd_key) │                                         │
│  └─────────────┘    └─────────────┘                                         │
│                                                                              │
│  ┌───────────────────────────────────────────────────────────────────────┐  │
│  │                              Groups                                    │  │
│  ├───────────────────────────────────────────────────────────────────────┤  │
│  │  ┌─────────────────┐  ┌─────────────────┐  ┌─────────────────┐       │  │
│  │  │  admins         │  │  developers     │  │  readonly       │       │  │
│  │  │  - terraform    │  │  - cicd         │  │  - monitoring   │       │  │
│  │  │  - admin (user) │  │  - dev (user)   │  │                 │       │  │
│  │  └────────┬────────┘  └────────┬────────┘  └────────┬────────┘       │  │
│  └───────────┼────────────────────┼────────────────────┼─────────────────┘  │
│              │                    │                    │                    │
│              ▼                    ▼                    ▼                    │
│  ┌───────────────────────────────────────────────────────────────────────┐  │
│  │                             Policies                                   │  │
│  ├───────────────────────────────────────────────────────────────────────┤  │
│  │  ┌─────────────────┐  ┌─────────────────┐  ┌─────────────────┐       │  │
│  │  │ admin-policy    │  │ dev-policy      │  │ readonly-policy │       │  │
│  │  │ AllProducts     │  │ Instances,      │  │ AllProducts     │       │  │
│  │  │ FullAccess      │  │ Storage         │  │ ReadOnly        │       │  │
│  │  │ (organization)  │  │ (project)       │  │ (organization)  │       │  │
│  │  └─────────────────┘  └─────────────────┘  └─────────────────┘       │  │
│  └───────────────────────────────────────────────────────────────────────┘  │
│                                                                              │
│  ┌───────────────────────────────────────────────────────────────────────┐  │
│  │                        Project: my-project                             │  │
│  ├───────────────────────────────────────────────────────────────────────┤  │
│  │  SSH Keys: admin-key, ci-deploy-key                                   │  │
│  └───────────────────────────────────────────────────────────────────────┘  │
│                                                                              │
└─────────────────────────────────────────────────────────────────────────────┘
```

Group members come only from `application_keys`, `user_keys` and `user_ids` (separate membership resources); every group declares external membership to the provider, so the group resource never reads or writes members. The project (`project_id`) only matters for SSH keys and the default project of API keys.

## Common Permission Sets

| Permission Set | Description |
|---------------|-------------|
| `AllProductsFullAccess` | Full access to all Scaleway products |
| `AllProductsReadOnly` | Read-only access to all products |
| `InstancesFullAccess` | Full access to Instances |
| `InstancesReadOnly` | Read-only access to Instances |
| `ObjectStorageFullAccess` | Full access to Object Storage |
| `ObjectStorageReadOnly` | Read-only access to Object Storage |
| `ContainersFullAccess` | Full access to Containers |
| `DatabasesFullAccess` | Full access to Databases |
| `IAMFullAccess` | Full access to IAM |
| `IAMReadOnly` | Read-only access to IAM |
| `BillingFullAccess` | Full access to Billing |
| `BillingReadOnly` | Read-only access to Billing |

See [Scaleway IAM Documentation](https://www.scaleway.com/en/docs/identity-and-access-management/iam/reference-content/permission-sets/) for the complete list.

## Security Best Practices

### API Key Management

1. **Use Applications**: Create applications for automation instead of user API keys
2. **Set Expiration**: Always set `expires_at` for time-limited access
3. **Minimal Permissions**: Grant only required permission sets
4. **Rotate Regularly**: Implement key rotation policies
5. **Secure Storage**: `secret_id` is required by default (`require_api_key_secret_id = true`) so the secret key goes to Secret Manager instead of the state

#### Keeping secret keys out of state

Set `secret_id` on an API key to the ID of an existing Secret Manager secret (UUID or `<region>/<uuid>`). The provider stores the secret key as a new secret version: the secret key is in neither the state nor any output. The module does not create the secret (for example use the `scaleway-secrets-and-keys` module).

The `api_keys` output is not sensitive and never holds a secret key. The sensitive `api_key_secret_keys` output holds the secret key of the keys WITHOUT `secret_id` only (they are stored in state).

```hcl
api_keys = {
  terraform_key = {
    application_key = "terraform"
    secret_id       = "fr-par/xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx"
  }
}
```

- Read the secret key from the secret, for example with the `scaleway_secret_version` ephemeral resource or data source.
- `require_api_key_secret_id` defaults to `true`: the plan fails for any key without `secret_id`. Set it to `false` to opt out explicitly; `security_audit.api_keys_secret_in_state` then lists the keys that still store their secret key in state.
- Adding or changing `secret_id` on an existing key **replaces the key** (new access key and secret key). Treat it as a rotation and adopt it key by key.
- The identity running Terraform needs `SecretManagerEditor` on the secret's project.

See [SECURITY.md](./SECURITY.md) for what lands in state.

### Policy Design

1. **Group-Based**: Attach policies to groups, not individual identities
2. **Least Privilege**: Start with minimal permissions and add as needed
3. **Project Scope**: Prefer project-scoped rules over organization-wide
4. **Regular Audits**: Review policies and memberships periodically
5. **One Principal**: A policy has exactly one of `user_id`, `group_key`, `application_key` or `no_principal = true`; the plan fails otherwise
6. **Single-Scope Rules**: All `permission_set_names` of one rule must share a scope (organization or project). The provider (2.89.0 and later) rejects a mixed rule at plan time: split it into two rules
7. **Rule Scope**: `organization_wide = true` or `project_ids`, never both. A rule with neither is left to the Scaleway API
8. **Conditions**: a rule may carry a `condition` (CEL expression, for example an IP allow-list `request.ip in ['203.0.113.0/24']`), passed unchanged

### Deletion Protection

With `enable_deletion_protection = true` (default), a `terraform_data` guard with `prevent_destroy` protects each application, group and policy. Any plan that destroys a guard fails: `tofu destroy`, removing an entry from `applications`, `groups` or `policies`, and switching the flag from `true` to `false` on an existing deployment (`prevent_destroy` cannot be switched off by a variable).

To lift protection on an existing deployment, remove the guards from state first (the IAM resources are untouched), then destroy or remove the entry:

```bash
# all guards of a kind (also group_deletion_protection, policy_deletion_protection)
tofu state rm 'module.iam.terraform_data.application_deletion_protection'
# one entry
tofu state rm 'module.iam.terraform_data.application_deletion_protection["ci"]'
```

### SSH Key Security

1. **Ed25519 Preferred**: Use Ed25519 keys for better security (`ssh-rsa`, `ssh-ed25519` and `ecdsa-sha2-nistp256/384/521` are accepted); a key without `project_id` uses the module `project_id`
2. **Disable Unused**: Set `disabled = true` for emergency/backup keys
3. **Remove Promptly**: Delete keys when no longer needed

> **⚠️ Important**: Scaleway API does not support creating SSH keys with `disabled = true` directly. Use a two-step process:
> 1. First apply with `disabled = false` (creates the key)
> 2. Second apply with `disabled = true` (disables the key)

### User Management

1. **Email Invitations**: Creating users sends invitation emails automatically
2. **Password Email**: Setting `send_password_email = true` requires the user to have a password set (use SSO/OAuth instead)
3. **Welcome Email**: `send_welcome_email = true` sends onboarding instructions

## Upgrade Notes

### Upgrading to the 1.11.0 core floor

This is a major release: `required_version` is raised from `>= 1.10.7` to `>= 1.11.0`. Consumers need OpenTofu or Terraform >= 1.11.0; upgrade the CLI, then run `tofu init`. No input, output or resource changes.

### Upgrading from v2 to v3

v3.0.0 is a major release (provider `~> 2.89` and `required_version >= 1.10.7` are unchanged). Pin `?ref=v3.0.0`, apply the edits below, then run `tofu plan`.

| # | Breaking change | Your edit |
|---|-----------------|-----------|
| 1 | `project_name` removed, `project_id` added (UUID, default `null` = provider default project); output `project_id` removed | Replace `project_name = "x"` by `project_id = "<uuid>"` (read it with a `scaleway_account_project` data source in your configuration) |
| 2 | `ssh_keys[*].project_id` and `api_keys[*].default_project_id` fall back to `project_id` | None for SSH keys. API keys without `default_project_id` get `project_id` as default project (in-place update): set `default_project_id` explicitly or leave `project_id` unset to keep the current value |
| 3 | An SSH key no longer needs a `project_id` when no project is set | None (the key goes to the provider default project) |
| 4 | `policies[*].user_ids`, `group_keys`, `application_keys` (lists) become `user_id`, `group_key`, `application_key` (strings); exactly one, or `no_principal = true` | `group_keys = ["a"]` becomes `group_key = "a"` (same for the others); drop surplus entries |
| 5 | `policies[*].rules[*].organization_id` becomes `organization_wide` (bool); exclusive with `project_ids` | `organization_id = var.organization_id` becomes `organization_wide = true` |
| 6 | Check `policy_single_principal` removed (the validation of 4 rejects what it warned about) | None |
| 7 | `groups[*].external_membership` removed; every group declares external membership to the provider | Delete the attribute. A group that had `external_membership = true` with non-empty `application_keys` or `user_ids` now creates those memberships: empty the lists to keep membership managed elsewhere |
| 8 | `api_keys` output is no longer sensitive and has no `secret_key`; secret keys move to the sensitive `api_key_secret_keys` (keys without `secret_id` only) | `module.iam.api_keys["k"].secret_key` becomes `module.iam.api_key_secret_keys["k"]` |
| 9 | Outputs removed: `project_id`, `summary`, `api_key_access_keys`, `api_key_ids`, `ssh_key_ids`, `ssh_key_fingerprints`, `ssh_key_public_keys` | Use `api_keys["k"].access_key` / `.id`, `ssh_keys["k"].id` / `.fingerprint`, `length()` of the maps; the public key is your own input |
| 10 | `security_audit.api_keys_expiring_soon` renamed `api_keys_with_expiration` | Rename the reference |
| 11 | `require_api_key_secret_id` defaults to `true` | Set `secret_id` on every key (this REPLACES the key, treat it as a rotation) or set `require_api_key_secret_id = false` to opt out |
| 12 | `expires_at` must be a real date; `ssh-ecdsa` public keys are rejected (`ecdsa-sha2-nistp256/384/521` are accepted) | None for valid inputs |

New in v3: `groups[*].user_keys` (add users invited by the module in the same apply, membership key `<group>-user-key-<key>`), `policies[*].rules[*].condition`, `mfa` and `locked` in the `users` output and `security_audit.users_without_mfa`.

Expected first plan:

- Without `secret_id` on every key and without the opt-out of 11, the plan **fails** (precondition naming each key) and changes nothing. Choose per key: `secret_id` or `require_api_key_secret_id = false`.
- One in-place update per group (the `external_membership` flag). The state attributes `user_ids` and `application_ids` of the groups go to `null`; no membership is called or destroyed.
- One in-place update per API key without `default_project_id`, only when `project_id` is set.
- No resource address changes (no `moved` block needed); membership keys are unchanged.
- The second plan is empty.

Rollback: pin `v2.0.0` and restore the previous inputs; the groups flip back in place.

### Major release: provider `~> 2.89` (v2.0.0)

- The module requires `scaleway/scaleway` `~> 2.89` (was `~> 2.86`). `secret_id` needs 2.88.0; 2.89.0 is the tested version and adds the policy rule scope check. Run `tofu init -upgrade` where your lock file pins an older version.
- Existing configurations plan no change: API keys without `secret_id` keep their current state.
- Adopting `secret_id` on an existing key replaces it (see [API Key Management](#api-key-management)); do it per key as a rotation and update consumers of the access key.
- Rollback: remove `secret_id` (another replacement) and pin the previous tag with provider `~> 2.86`.

## Examples

- [Minimal](./examples/minimal/) - Basic application with API key
- [Complete](./examples/complete/) - Full-featured IAM setup

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
|------|---------|
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.11.0 |
| <a name="requirement_scaleway"></a> [scaleway](#requirement\_scaleway) | ~> 2.89 |

## Providers

| Name | Version |
|------|---------|
| <a name="provider_scaleway"></a> [scaleway](#provider\_scaleway) | ~> 2.89 |
| <a name="provider_terraform"></a> [terraform](#provider\_terraform) | n/a |

## Modules

No modules.

## Resources

| Name | Type |
|------|------|
| [scaleway_iam_api_key.this](https://registry.terraform.io/providers/scaleway/scaleway/latest/docs/resources/iam_api_key) | resource |
| [scaleway_iam_application.this](https://registry.terraform.io/providers/scaleway/scaleway/latest/docs/resources/iam_application) | resource |
| [scaleway_iam_group.this](https://registry.terraform.io/providers/scaleway/scaleway/latest/docs/resources/iam_group) | resource |
| [scaleway_iam_group_membership.applications](https://registry.terraform.io/providers/scaleway/scaleway/latest/docs/resources/iam_group_membership) | resource |
| [scaleway_iam_group_membership.users](https://registry.terraform.io/providers/scaleway/scaleway/latest/docs/resources/iam_group_membership) | resource |
| [scaleway_iam_policy.this](https://registry.terraform.io/providers/scaleway/scaleway/latest/docs/resources/iam_policy) | resource |
| [scaleway_iam_ssh_key.this](https://registry.terraform.io/providers/scaleway/scaleway/latest/docs/resources/iam_ssh_key) | resource |
| [scaleway_iam_user.this](https://registry.terraform.io/providers/scaleway/scaleway/latest/docs/resources/iam_user) | resource |
| [terraform_data.application_deletion_protection](https://registry.terraform.io/providers/hashicorp/terraform/latest/docs/resources/data) | resource |
| [terraform_data.group_deletion_protection](https://registry.terraform.io/providers/hashicorp/terraform/latest/docs/resources/data) | resource |
| [terraform_data.policy_deletion_protection](https://registry.terraform.io/providers/hashicorp/terraform/latest/docs/resources/data) | resource |

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| <a name="input_api_keys"></a> [api\_keys](#input\_api\_keys) | Map of IAM API keys to create, keyed by a stable reference. Each key sets exactly one of `application_key` or `user_id`; `secret_id` keeps the secret key out of the state and outputs by sending it to Secret Manager. See Input reference in the README for every attribute. | <pre>map(object({<br/>    application_key    = optional(string)<br/>    user_id            = optional(string)<br/>    description        = optional(string, "")<br/>    expires_at         = optional(string)<br/>    default_project_id = optional(string)<br/>    secret_id          = optional(string)<br/>  }))</pre> | `{}` | no |
| <a name="input_applications"></a> [applications](#input\_applications) | Map of IAM applications (service accounts for non-human access) to create, keyed by a stable reference used by `api_keys`, `groups` and `policies`. See Input reference in the README for every attribute. | <pre>map(object({<br/>    name        = string<br/>    description = optional(string, "")<br/>    tags        = optional(list(string), [])<br/>  }))</pre> | `{}` | no |
| <a name="input_enable_deletion_protection"></a> [enable\_deletion\_protection](#input\_enable\_deletion\_protection) | Whether a `terraform_data` guard with `prevent_destroy` protects every application, group and policy, so any plan that destroys one fails. Switching it from `true` to `false` on an existing deployment also fails; see Deletion Protection in the README to lift protection. | `bool` | `true` | no |
| <a name="input_groups"></a> [groups](#input\_groups) | Map of IAM groups to create, keyed by a stable reference used by `policies`. Members are managed only through `application_keys`, `user_keys` and `user_ids`. See Input reference in the README for every attribute. | <pre>map(object({<br/>    name             = string<br/>    description      = optional(string, "")<br/>    tags             = optional(list(string), [])<br/>    application_keys = optional(list(string), [])<br/>    user_keys        = optional(list(string), [])<br/>    user_ids         = optional(list(string), [])<br/>  }))</pre> | `{}` | no |
| <a name="input_organization_id"></a> [organization\_id](#input\_organization\_id) | Scaleway Organization ID (UUID), the top-level entity of the Scaleway hierarchy, found in the Console under Organization Settings. | `string` | n/a | yes |
| <a name="input_policies"></a> [policies](#input\_policies) | Map of IAM policies to create, keyed by a stable reference. Each policy has exactly one principal and one or more rules granting permission sets. See Input reference in the README for every attribute. | <pre>map(object({<br/>    name            = string<br/>    description     = optional(string, "")<br/>    tags            = optional(list(string), [])<br/>    no_principal    = optional(bool, false)<br/>    user_id         = optional(string)<br/>    group_key       = optional(string)<br/>    application_key = optional(string)<br/>    rules = list(object({<br/>      permission_set_names = list(string)<br/>      organization_wide    = optional(bool, false)<br/>      project_ids          = optional(list(string), [])<br/>      condition            = optional(string)<br/>    }))<br/>  }))</pre> | `{}` | no |
| <a name="input_project_id"></a> [project\_id](#input\_project\_id) | Scaleway Project ID (UUID) used as the fallback for `ssh_keys[*].project_id` and `api_keys[*].default_project_id` when they are not set. `null` means the provider default project applies. | `string` | `null` | no |
| <a name="input_require_api_key_expiration"></a> [require\_api\_key\_expiration](#input\_require\_api\_key\_expiration) | Whether the plan fails when an API key is configured without `expires_at`, which enforces credential rotation. | `bool` | `false` | no |
| <a name="input_require_api_key_secret_id"></a> [require\_api\_key\_secret\_id](#input\_require\_api\_key\_secret\_id) | Whether the plan fails when an API key is configured without `secret_id`, so that no API key secret lands in the state. Setting `false` opts out and stores those secret keys in the state, exposed by the sensitive `api_key_secret_keys` output. | `bool` | `true` | no |
| <a name="input_ssh_keys"></a> [ssh\_keys](#input\_ssh\_keys) | Map of IAM SSH keys to create, keyed by a stable reference. A key cannot be created with `disabled = true`; see Input reference in the README for every attribute and the two-step process. | <pre>map(object({<br/>    name       = string<br/>    public_key = string<br/>    project_id = optional(string)<br/>    disabled   = optional(bool, false)<br/>  }))</pre> | `{}` | no |
| <a name="input_tags"></a> [tags](#input\_tags) | Global tags applied to every resource that supports tagging, as a list of strings such as `["env=prod", "team=devops"]`. The module does not validate them; the Scaleway API enforces its own tag rules. | `list(string)` | `[]` | no |
| <a name="input_users"></a> [users](#input\_users) | Map of IAM users to invite to the organization, keyed by a stable reference used by `groups[*].user_keys`. Creating a user sends an invitation email. See Input reference in the README for every attribute. | <pre>map(object({<br/>    email               = string<br/>    username            = string<br/>    tags                = optional(list(string), [])<br/>    send_password_email = optional(bool, false)<br/>    send_welcome_email  = optional(bool, true)<br/>  }))</pre> | `{}` | no |

## Outputs

| Name | Description |
|------|-------------|
| <a name="output_api_key_secret_keys"></a> [api\_key\_secret\_keys](#output\_api\_key\_secret\_keys) | Sensitive map of API key references to their secret key, only for keys WITHOUT `secret_id`, whose secret key is stored in the state. A key that sets `secret_id` is absent: read its secret key from the Secret Manager secret. |
| <a name="output_api_keys"></a> [api\_keys](#output\_api\_keys) | Map of all created IAM API keys without their secret key, keyed like the `api_keys` input, with `id`, `access_key`, `description`, `created_at` and `expires_at`. The secret key comes from `api_key_secret_keys` or, for a key that sets `secret_id`, from the Secret Manager secret. |
| <a name="output_application_ids"></a> [application\_ids](#output\_application\_ids) | Map of application keys to their IDs for easy lookup. |
| <a name="output_applications"></a> [applications](#output\_applications) | Map of all created IAM applications, keyed like the `applications` input, with `id`, `name`, `description`, `created_at`, `updated_at` and `editable`. |
| <a name="output_group_ids"></a> [group\_ids](#output\_group\_ids) | Map of group keys to their IDs for easy lookup. |
| <a name="output_group_memberships"></a> [group\_memberships](#output\_group\_memberships) | Group memberships created by this module, as `applications` and `users` maps whose entries hold the `group_id` and the `application_id` or `user_id`. |
| <a name="output_groups"></a> [groups](#output\_groups) | Map of all created IAM groups, keyed like the `groups` input, with `id`, `name`, `description`, `created_at` and `updated_at`. |
| <a name="output_policies"></a> [policies](#output\_policies) | Map of all created IAM policies, keyed like the `policies` input, with `id`, `name`, `description`, `created_at`, `updated_at` and `editable`. |
| <a name="output_policy_ids"></a> [policy\_ids](#output\_policy\_ids) | Map of policy keys to their IDs for easy lookup. |
| <a name="output_security_audit"></a> [security\_audit](#output\_security\_audit) | Lists of input map keys for auditing: API keys without and with `expires_at`, API keys whose secret key is stored in the state, users without MFA, and disabled and active SSH keys. |
| <a name="output_ssh_keys"></a> [ssh\_keys](#output\_ssh\_keys) | Map of all created IAM SSH keys, keyed like the `ssh_keys` input, with `id`, `name`, `fingerprint`, `created_at`, `updated_at`, `project_id` and `disabled`. Public keys are not included. |
| <a name="output_user_details"></a> [user\_details](#output\_user\_details) | Sensitive map of full user details including the email address (PII), keyed like the `users` input. Handle according to privacy regulations. |
| <a name="output_user_ids"></a> [user\_ids](#output\_user\_ids) | Map of user keys to their IDs for easy lookup. |
| <a name="output_users"></a> [users](#output\_users) | Map of all created IAM users without their email address, keyed like the `users` input, with `id`, `created_at`, `updated_at`, `status`, `type`, `mfa` and `locked`. Use the sensitive `user_details` output for email addresses. |
<!-- END_TF_DOCS -->

## Contributing

### Prerequisites

This module uses [mise](https://mise.jdx.dev/) for tool management. Install the required tools:

```bash
# Install mise (if not already installed)
curl https://mise.run | sh

# Install required tools
mise install

# Install pre-commit hooks
pre-commit install --install-hooks
```

### Development Workflow

Changes are planned with [OpenSpec](https://github.com/Fission-AI/OpenSpec): `openspec/specs/` is the module's current contract and [AGENTS.md](AGENTS.md) routes to the engineering standards. Behaviour changes, new inputs, outputs or resources go through a change proposal (`/openspec-propose`) before any code.

1. Fork the repository
2. Create a feature branch
3. Run `mise run spec-setup` once per machine to register the OpenSpec standards stores
4. Make your changes
5. Run validation:
   ```bash
   tofu fmt -recursive
   tofu validate
   mise run spec-validate
   ```
6. Pre-commit hooks will automatically run on commit:
   - `tofu fmt` - Format Terraform/OpenTofu files
   - `terraform-docs` - Update README.md documentation
   - `git-cliff` - Update CHANGELOG.md
7. Submit a merge request

## License

Licensed under the Apache License, Version 2.0. See [LICENSE](LICENSE) for details.

Copyright 2025 - This module is independently maintained and not affiliated with Scaleway.

## Disclaimer

This module is provided "as is" without warranty of any kind. Always test in non-production environments first.

---

[apache-shield]: https://img.shields.io/badge/License-Apache%202.0-blue
[apache]: https://opensource.org/licenses/Apache-2.0
[terraform-badge]: https://img.shields.io/badge/OpenTofu%20%7C%20Terraform-%E2%89%A5%201.11-7B42BC
[terraform-url]: https://opentofu.org
[scaleway-badge]: https://img.shields.io/badge/Scaleway%20provider-~%3E%202.89-4F0599
[scaleway-url]: https://registry.terraform.io/providers/scaleway/scaleway/latest
[release-badge]: https://img.shields.io/gitlab/v/release/leminnov/terraform/modules/scaleway-iam?sort=semver&logo=gitlab
[release-url]: https://gitlab.com/leminnov/terraform/modules/scaleway-iam/-/releases
[pipeline-badge]: https://gitlab.com/leminnov/terraform/modules/scaleway-iam/badges/main/pipeline.svg
[pipeline-url]: https://gitlab.com/leminnov/terraform/modules/scaleway-iam/-/pipelines?ref=main
[github-badge]: https://img.shields.io/badge/GitHub-mirror-181717?logo=github
[github-url]: https://github.com/tf-scaleway-modules/terraform-scaleway-iam
