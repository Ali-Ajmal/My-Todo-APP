# Values computed once and reused by every file in this folder.
locals {
  # Prefix for resource names, e.g. "todo-app-dev". Shows up in the AWS Console.
  name = "todo-app-${var.environment}"
}

# A "data source" READS something that already exists instead of creating it.
# Here: the list of availability zones (separate data centres) in the region.
data "aws_availability_zones" "available" {
  state = "available"
}
