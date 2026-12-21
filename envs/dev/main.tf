locals {
  name = "expense-tracker-dev"
  tags = {
    Project = "expense-tracker"
    Env     = "dev"
    Owner   = "talha"
  }
}

module "vpc" {
  source          = "../../modules/vpc"
  name            = local.name
  cidr            = "10.0.0.0/16"
  azs             = ["ap-south-1a", "ap-south-1b"]
  public_subnets  = ["10.0.1.0/24", "10.0.2.0/24"]
  private_subnets = ["10.0.11.0/24", "10.0.12.0/24"]
  tags            = local.tags
}

module "sg" {
  source   = "../../modules/security-groups"
  name     = local.name
  vpc_id   = module.vpc.vpc_id
  ssh_cidr = var.ssh_cidr
  tags     = local.tags
}

module "frontend" {
  source        = "../../modules/ec2"
  name          = "${local.name}-frontend"
  instance_type = "t3.micro"
  subnet_id     = module.vpc.public_subnet_ids[0]
  sg_ids        = [module.sg.frontend_sg_id]
  key_name      = var.key_name
  tags          = merge(local.tags, { Role = "frontend" })
}

module "backend" {
  source        = "../../modules/ec2"
  name          = "${local.name}-backend"
  instance_type = "t3.micro"
  subnet_id     = module.vpc.public_subnet_ids[1]
  sg_ids        = [module.sg.backend_sg_id]
  key_name      = var.key_name
  tags          = merge(local.tags, { Role = "backend" })
}

module "rds" {
  source      = "../../modules/rds"
  name        = local.name
  subnet_ids  = module.vpc.private_subnet_ids
  sg_ids      = [module.sg.rds_sg_id]
  db_name     = "expense_tracker"
  db_username = "expense_admin"
  db_password = var.db_password
  tags        = local.tags
}

output "frontend_public_ip" { value = module.frontend.public_ip }
output "backend_public_ip" { value = module.backend.public_ip }
output "backend_private_ip" { value = module.backend.private_ip }
output "rds_endpoint" { value = module.rds.endpoint }