# Everything that differs between dev and prod is a variable.
# Values come from envs/dev.tfvars or envs/prod.tfvars:
#   terraform plan -var-file=envs/dev.tfvars

variable "environment" {
  description = "Environment name, used in resource names and tags"
  type        = string

  # Validation stops typos like "prd" before anything is created.
  validation {
    condition     = contains(["dev", "prod"], var.environment)
    error_message = "environment must be \"dev\" or \"prod\"."
  }
}

variable "region" {
  description = "AWS region"
  type        = string
  default     = "eu-north-1"
}

variable "vpc_cidr" {
  description = "IP range of the VPC. Dev and prod use different ranges so they never overlap."
  type        = string
}

variable "public_subnet_cidr" {
  description = "IP range of the public subnet; must sit inside vpc_cidr"
  type        = string
}

variable "instance_type" {
  description = "EC2 size. t3.micro is free-tier eligible in eu-north-1."
  type        = string
  default     = "t3.micro"
}

variable "root_volume_size" {
  description = "Disk size in GB (free tier covers 30 GB in total across all volumes)"
  type        = number
  default     = 15
}

variable "use_elastic_ip" {
  description = "Give the VM a fixed public IP. Prod needs it so MongoDB Atlas can allowlist one address."
  type        = bool
  default     = false
}

variable "ssh_allowed_cidrs" {
  description = "Who may SSH in, e.g. [\"203.0.113.7/32\"]. Not kept in tfvars: your IP changes and shouldn't sit in git. Set it with TF_VAR_ssh_allowed_cidrs."
  type        = list(string)

  validation {
    condition     = length(var.ssh_allowed_cidrs) > 0 && !contains(var.ssh_allowed_cidrs, "0.0.0.0/0")
    error_message = "Give at least one CIDR, and never 0.0.0.0/0 (SSH open to the whole internet)."
  }
}

variable "ssh_public_key_path" {
  description = "Public half of the SSH key Ansible uses to log in to the VM"
  type        = string
  default     = "~/.ssh/todo-app.pub"
}
