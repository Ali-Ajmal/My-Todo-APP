# Settings for the PROD environment.
#   terraform plan -var-file=envs/prod.tfvars
environment        = "prod"
vpc_cidr           = "10.20.0.0/16"
public_subnet_cidr = "10.20.1.0/24"
instance_type      = "t3.micro"
root_volume_size   = 15
use_elastic_ip     = true # fixed IP so MongoDB Atlas can allowlist it
