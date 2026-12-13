
# 1. Latest Ubuntu 24.04 LTS AMI dynamically fetch kara
data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"] # Canonical

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }
}

# 2. Jenkins Security Group (Port 22 & 8080)
resource "aws_security_group" "jenkins_sg" {
  name        = "jenkins-server-sg"
  description = "Allow SSH and Jenkins UI"
  vpc_id      = module.vpc.vpc_id

  ingress {
    description = "SSH"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "Jenkins UI"
    from_port   = 8080
    to_port     = 8080
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

# 3. Dedicated IAM Role for Jenkins EC2
resource "aws_iam_role" "jenkins_role" {
  name = "devops-jenkins-ec2-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action = "sts:AssumeRole"
      Effect = "Allow"
      Principal = {
        Service = "ec2.amazonaws.com"
      }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "jenkins_eks_access" {
  role       = aws_iam_role.jenkins_role.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSClusterPolicy"
}

resource "aws_iam_role_policy_attachment" "jenkins_readonly_eks" {
  role       = aws_iam_role.jenkins_role.name
  policy_arn = "arn:aws:iam::aws:policy/AdministratorAccess"
}

resource "aws_iam_instance_profile" "jenkins_profile" {
  name = "devops-jenkins-profile"
  role = aws_iam_role.jenkins_role.name
}

# 4. EKS Cluster var Jenkins Role la Automatic Admin Access dya
resource "aws_eks_access_entry" "jenkins_eks_entry" {
  cluster_name  = module.eks.cluster_name
  principal_arn = aws_iam_role.jenkins_role.arn
  type          = "STANDARD"
}

resource "aws_eks_access_policy_association" "jenkins_eks_policy" {
  cluster_name  = module.eks.cluster_name
  policy_arn    = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy"
  principal_arn = aws_iam_role.jenkins_role.arn

  access_scope {
    type = "cluster"
  }
}

# 5. Jenkins EC2 Instance with Auto-Install User Data
resource "aws_instance" "jenkins_server" {
  ami                         = data.aws_ami.ubuntu.id
  instance_type               = "t3.medium"
  subnet_id                   = module.vpc.public_subnets[0]
  vpc_security_group_ids      = [aws_security_group.jenkins_sg.id]
  iam_instance_profile        = aws_iam_instance_profile.jenkins_profile.name
  associate_public_ip_address = true

  user_data = <<-USERDATA
    #!/bin/bash
    apt-get update -y
    apt-get install -y fontconfig default-jre docker.io unzip curl

    # Install AWS CLI
    curl "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o "/tmp/awscliv2.zip"
    unzip -q /tmp/awscliv2.zip -d /tmp
    /tmp/aws/install

    # Install kubectl
    curl -o /usr/local/bin/kubectl https://s3.us-west-2.amazonaws.com/amazon-eks/1.30.0/2024-05-12/bin/linux/amd64/kubectl
    chmod +x /usr/local/bin/kubectl

    # Install Jenkins
    wget -O /usr/share/keyrings/jenkins-keyring.asc https://pkg.jenkins.io/debian-stable/jenkins.io-2023.key
    echo "deb [signed-by=/usr/share/keyrings/jenkins-keyring.asc] https://pkg.jenkins.io/debian-stable binary/" | tee /etc/apt/sources.list.d/jenkins.list > /dev/null
    apt-get update -y
    apt-get install -y jenkins

    # Docker + EKS permissions for jenkins user
    usermod -aG docker jenkins
    systemctl enable --now docker jenkins
    su - jenkins -s /bin/bash -c "aws eks update-kubeconfig --region eu-west-1 --name devops-project-eks"
  USERDATA

  tags = {
    Name = "devops-jenkins-server"
  }
}

# Output Jenkins URL
output "jenkins_url" {
  value = "http://${aws_instance.jenkins_server.public_ip}:8080"
}


# Allow Jenkins EC2 to communicate with EKS Control Plane (Port 443)
resource "aws_security_group_rule" "jenkins_to_eks" {
  type                     = "ingress"
  from_port                = 443
  to_port                  = 443
  protocol                 = "tcp"
  security_group_id        = module.eks.cluster_security_group_id
  source_security_group_id = aws_security_group.jenkins_sg.id
  description              = "Allow Jenkins EC2 to access EKS API"
}
