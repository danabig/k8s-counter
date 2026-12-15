# The network: a VPC (your private slice of AWS's network) with two public
# subnets in two availability zones (separate data centers).
#
# Cost-saving choice: a production network would put nodes in *private*
# subnets and reach the internet through a NAT gateway (about $33 a month
# each). We skip the NAT gateway and put nodes in public subnets instead.
# They get public IPs, but their security group lets nothing in from the
# internet: only the load balancer and the control plane can reach them.

data "aws_availability_zones" "available" {
  state = "available"
  # use1-az3 in us-east-1 cannot host an EKS control plane.
  exclude_zone_ids = ["use1-az3"]
}

locals {
  azs = slice(data.aws_availability_zones.available.names, 0, 2)
}

module "vpc" {
  # A community module: well-tested Terraform someone else wrote, pinned to a
  # major version. It creates the VPC, subnets, route tables and internet
  # gateway; "terraform plan" lists every one.
  source  = "terraform-aws-modules/vpc/aws"
  version = "~> 6.9"

  name = var.cluster_name
  cidr = "10.0.0.0/16" # 65,536 addresses; every pod gets one (AWS VPC CNI)

  azs            = local.azs
  public_subnets = ["10.0.0.0/20", "10.0.16.0/20"] # 4,096 addresses each

  # Instances launched here get a public IP, so nodes can pull images
  # and reach AWS APIs without a NAT gateway.
  map_public_ip_on_launch = true
  enable_nat_gateway      = false

  # This tag tells the AWS Load Balancer Controller which subnets may hold
  # an internet-facing load balancer.
  public_subnet_tags = {
    "kubernetes.io/role/elb" = 1
  }
}
