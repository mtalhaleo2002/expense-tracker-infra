# Frontend: duniya se HTTP, SSH aur metrics sirf DevOps server se
resource "aws_security_group" "frontend" {
  name   = "${var.name}-frontend-sg"
  vpc_id = var.vpc_id
  tags   = merge(var.tags, { Name = "${var.name}-frontend-sg" })

  ingress {
    description = "HTTP from internet"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }
  ingress {
    description = "SSH from DevOps"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.ssh_cidr]
  }
  # NEW
  ingress {
    description = "node_exporter from DevOps (Prometheus)"
    from_port   = 9100
    to_port     = 9100
    protocol    = "tcp"
    cidr_blocks = [var.ssh_cidr]
  }
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

# Backend: port 5000 sirf frontend SG se, SSH aur metrics sirf DevOps se
resource "aws_security_group" "backend" {
  name   = "${var.name}-backend-sg"
  vpc_id = var.vpc_id
  tags   = merge(var.tags, { Name = "${var.name}-backend-sg" })

  ingress {
    description     = "API from frontend"
    from_port       = 5000
    to_port         = 5000
    protocol        = "tcp"
    security_groups = [aws_security_group.frontend.id]
  }
  ingress {
    description = "SSH from DevOps"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.ssh_cidr]
  }
  # NEW
  ingress {
    description = "node_exporter from DevOps (Prometheus)"
    from_port   = 9100
    to_port     = 9100
    protocol    = "tcp"
    cidr_blocks = [var.ssh_cidr]
  }
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

# RDS: port 5432 sirf backend SG se
resource "aws_security_group" "rds" {
  name   = "${var.name}-rds-sg"
  vpc_id = var.vpc_id
  tags   = merge(var.tags, { Name = "${var.name}-rds-sg" })

  ingress {
    description     = "Postgres from backend"
    from_port       = 5432
    to_port         = 5432
    protocol        = "tcp"
    security_groups = [aws_security_group.backend.id]
  }
}