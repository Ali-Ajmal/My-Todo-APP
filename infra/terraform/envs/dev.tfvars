# Settings for the DEV environment.
#   terraform plan -var-file=envs/dev.tfvars
environment        = "dev"
vpc_cidr           = "10.10.0.0/16"
public_subnet_cidr = "10.10.1.0/24"
instance_type      = "t3.micro"
root_volume_size   = 15
use_elastic_ip     = false # dev's IP may change on rebuild; that's fine
