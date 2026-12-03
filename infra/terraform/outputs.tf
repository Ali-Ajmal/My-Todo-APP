# Printed after apply, and readable by scripts with: terraform output -raw public_ip
# Ansible's inventory will be generated from these.

locals {
  # The Elastic IP if there is one, otherwise the instance's own public IP.
  public_ip = var.use_elastic_ip ? aws_eip.app[0].public_ip : aws_instance.app.public_ip
}

output "environment" {
  value = var.environment
}

output "public_ip" {
  description = "Public IP of the app VM"
  value       = local.public_ip
}

output "security_group_id" {
  description = "Firewall ID; CI uses it to open SSH for its runner during a run"
  value       = aws_security_group.web.id
}

output "instance_id" {
  value = aws_instance.app.id
}

output "ssh_command" {
  description = "Copy-paste to log in"
  value       = "ssh -i ~/.ssh/todo-app ubuntu@${local.public_ip}"
}

output "app_url" {
  value = "http://${local.public_ip}"
}
