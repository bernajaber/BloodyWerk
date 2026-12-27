variable "project_id" {
  description = "Dedicated, billing-enabled Google Cloud project ID."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{4,28}[a-z0-9]$", var.project_id))
    error_message = "Supply a 6–30 character Google Cloud project ID."
  }
}

variable "region" {
  description = "Region for the private subnet, disk snapshots, registry, secrets and optional managed storage."
  type        = string
  default     = "europe-west1"
  nullable    = false

  validation {
    condition     = can(regex("^[a-z]+-[a-z]+[0-9]+$", var.region))
    error_message = "Use a region such as europe-west1."
  }
}

variable "zone_suffix" {
  description = "Available x86 zone within the region, such as b in europe-west1-b."
  type        = string
  default     = "b"
  nullable    = false

  validation {
    condition     = can(regex("^[a-z]$", var.zone_suffix))
    error_message = "Use one lowercase zone letter."
  }
}

variable "service_name" {
  description = "Unique short prefix for this environment's resources and identities."
  type        = string
  default     = "bloodywerk"
  nullable    = false

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,19}[a-z0-9]$", var.service_name))
    error_message = "Use 3–21 lowercase letters, digits and internal hyphens, starting with a letter."
  }
}

variable "deploy_server" {
  description = "Create one VM after pushing the image and populating the Secret Manager versions."
  type        = bool
  default     = false
  nullable    = false
}

variable "container_image" {
  description = "Immutable linux/amd64 server digest in this deployment's Artifact Registry."
  type        = string
  default     = ""
  nullable    = false

  validation {
    condition = (!var.deploy_server && var.container_image == "") || (
      startswith(var.container_image, "${var.region}-docker.pkg.dev/${var.project_id}/${var.service_name}/server@") &&
      can(regex("^[a-z0-9./-]+/server@sha256:[a-f0-9]{64}$", var.container_image))
    )
    error_message = "Use <artifact_registry_repo>/server@sha256:<64 lowercase hex digits> for deployment."
  }
}

variable "public_url" {
  description = "Canonical HTTPS origin seen through IAP, with a DNS name on port 8443. A trailing slash is optional."
  type        = string
  default     = ""
  nullable    = false

  validation {
    condition = (!var.deploy_server && var.public_url == "") || (
      length(trimsuffix(var.public_url, "/")) <= 266 &&
      can(regex("^https://([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\\.)+[a-z]{2,63}:8443/?$", var.public_url))
    )
    error_message = "Set an HTTPS origin such as https://werk.example.org:8443 with no path, user info, query or fragment."
  }
}

variable "iap_members" {
  description = "Individual users or Google groups allowed to open an IAP TCP tunnel to the HTTPS listener."
  type        = set(string)
  default     = []
  nullable    = false

  validation {
    condition = (!var.deploy_server || length(var.iap_members) > 0) && alltrue([
      for member in var.iap_members : can(regex("^(user|group):[A-Za-z0-9._+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,63}$", member))
    ])
    error_message = "Deployment requires named user: or group: IAP members with email addresses."
  }
}

variable "sign_in" {
  description = "Pairing shares one owner profile. Google sign-in separates account profiles and requires an allowlist."
  type        = string
  default     = "pairing"
  nullable    = false

  validation {
    condition     = contains(["pairing", "google"], var.sign_in)
    error_message = "Choose pairing or google. Local test sign-in is never deployed."
  }

  validation {
    condition     = (var.sign_in == "google") == (length(var.allowed_domains) + length(var.allowed_emails) > 0)
    error_message = "Set allowed_domains or allowed_emails for Google sign-in only. Pairing shares one owner profile."
  }
}

variable "allowed_domains" {
  description = "Exact Google account domains. A match here or in allowed_emails permits login."
  type        = set(string)
  default     = []
  nullable    = false

  validation {
    condition = alltrue([
      for domain in var.allowed_domains : can(regex("^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\\.)+[a-z]{2,63}$", domain)) && length(domain) <= 253
    ])
    error_message = "Use lowercase DNS names without wildcards."
  }
}

variable "allowed_emails" {
  description = "Exact Google account addresses permitted to sign in."
  type        = set(string)
  default     = []
  nullable    = false

  validation {
    condition = alltrue([
      for email in var.allowed_emails : can(regex("^[a-z0-9._+-]+@([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\\.)+[a-z]{2,63}$", email)) && length(email) <= 320
    ])
    error_message = "Use lowercase email addresses without wildcards or display names."
  }
}

variable "enable_mcp_oauth" {
  description = "Load the optional MCP provider configuration from an additional Secret Manager secret."
  type        = bool
  default     = false
  nullable    = false
}

variable "secret_versions" {
  description = "Pinned positive version numbers by logical name from output secret_ids. Never put values or tokens here."
  type        = map(number)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for n in values(var.secret_versions) : try(n >= 1 && floor(n) == n && n <= 2147483647, false)])
    error_message = "Each secret version must be a positive integer."
  }

  validation {
    condition     = (!var.deploy_server && length(var.secret_versions) == 0) || toset(keys(var.secret_versions)) == local.secret_names
    error_message = "Pin exactly one version for each configured secret. See the secret_ids bootstrap output."
  }
}

variable "disk_size_gib" {
  description = "Persistent pd-balanced disk size. Restart the VM after an increase to grow ext4."
  type        = number
  default     = 50
  nullable    = false

  validation {
    condition     = var.disk_size_gib >= 10 && var.disk_size_gib <= 65536 && floor(var.disk_size_gib) == var.disk_size_gib
    error_message = "Use a whole number of GiB between 10 and 65536."
  }
}

variable "state_snapshot" {
  description = "Optional snapshot name in this project. Set only when creating a new recovery disk."
  type        = string
  default     = ""
  nullable    = false

  validation {
    condition     = var.state_snapshot == "" || can(regex("^[a-z]([a-z0-9-]{0,61}[a-z0-9])?$", var.state_snapshot))
    error_message = "Use a local snapshot name, without a URL or project path."
  }
}

variable "machine_type" {
  description = "Non-preemptible x86 VM size."
  type        = string
  default     = "e2-medium"
  nullable    = false

  validation {
    condition     = can(regex("^e2-(medium|standard-(2|4|8|16|32))$", var.machine_type))
    error_message = "Choose e2-medium or an e2-standard size with 2, 4, 8, 16 or 32 vCPUs."
  }
}

variable "storage" {
  description = "Registry and account sync backend. Every mode keeps a durable POSIX state disk for host profiles."
  type        = string
  default     = "disk"
  nullable    = false

  validation {
    condition     = contains(["disk", "postgres", "postgres-gcs", "gcs"], var.storage)
    error_message = "Choose disk, postgres, postgres-gcs or gcs."
  }

  validation {
    condition     = var.storage == "disk" || var.sign_in == "google"
    error_message = "Managed account storage requires Google sign-in. Pairing only supports disk."
  }
}

variable "sql_proxy_image" {
  description = "Pinned Cloud SQL Auth Proxy v2 linux/amd64 image mirrored into the service's Artifact Registry."
  type        = string
  default     = ""
  nullable    = false

  validation {
    condition = (var.sql_proxy_image == "" && !(var.deploy_server && local.use_postgres)) || (
      local.use_postgres &&
      startswith(var.sql_proxy_image, "${var.region}-docker.pkg.dev/${var.project_id}/${var.service_name}/cloud-sql-proxy@") &&
      can(regex("^[a-z0-9./-]+/cloud-sql-proxy@sha256:[a-f0-9]{64}$", var.sql_proxy_image))
    )
    error_message = "Pin <artifact_registry_repo>/cloud-sql-proxy@sha256:<64 lowercase hex digits> for PostgreSQL deployments only."
  }
}

variable "db_tier" {
  description = "Cloud SQL Enterprise dedicated machine tier."
  type        = string
  default     = "db-custom-1-3840"
  nullable    = false

  validation {
    condition     = can(regex("^db-custom-[1-9][0-9]*-[1-9][0-9]*$", var.db_tier))
    error_message = "Choose a Cloud SQL custom machine tier, such as db-custom-1-3840."
  }
}

variable "deletion_protection" {
  description = "Protect Secret Manager shells and Cloud SQL against deletion. The disk has its own permanent Terraform guard."
  type        = bool
  default     = true
  nullable    = false
}

variable "billing_account_id" {
  description = "Optional billing account for a project-scoped USD budget alert."
  type        = string
  default     = ""
  nullable    = false

  validation {
    condition     = var.billing_account_id == "" || can(regex("^[A-Z0-9]{6}-[A-Z0-9]{6}-[A-Z0-9]{6}$", var.billing_account_id))
    error_message = "Use the billing account ID, omitting billingAccounts/."
  }
}

variable "monthly_budget_usd" {
  description = "Monthly notification threshold in whole USD for accounts billed in USD. This does not cap spend."
  type        = number
  default     = 100
  nullable    = false

  validation {
    condition     = var.monthly_budget_usd > 0 && floor(var.monthly_budget_usd) == var.monthly_budget_usd
    error_message = "Use a positive whole number of US dollars."
  }
}
