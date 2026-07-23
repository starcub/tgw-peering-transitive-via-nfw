# "Transitive" Transit Gateway Peerings via Centralized Network Firewall Lab

**I have a blog post explaining this repo in detail, click [here](https://builder.aws.com/content/3GqcRW0hnSkvaR9uEQjkCrTUMR2/crossing-two-non-transitive-aws-transit-gateway-peerings-with-an-inspection-vpc) to read it.**

This Terraform project tests private connectivity across two non-transitive AWS Transit Gateway (TGW) peerings. Traffic travels from a source VPC in `eu-west-1`, through a centralized inspection VPC and AWS Network Firewall in `us-east-1`, to a destination VPC in `ap-southeast-1`.

There is no direct TGW peering between the source and destination Regions. The central inspection VPC returns inspected traffic to the central TGW, where a second route-table lookup sends it over the other peering attachment.

For a detailed explanation of the routing pattern, see [Crossing Two Non-Transitive AWS Transit Gateway Peerings with a Centralized Inspection VPC](../docs/tgw-peering-transit-through-inspection-vpc.md).

> [!WARNING]
> This lab creates billable resources in three AWS Regions, including AWS Network Firewall, three Transit Gateways, two NAT Gateways, two EC2 instances, Elastic IP addresses, CloudWatch Logs, and inter-Region data transfer. Destroy the lab when testing is complete.

## Architecture

```text
Private EC2                     Central inspection                       Private EC2
10.1.10.10                       us-east-1                               10.2.10.10
eu-west-1                                                               ap-southeast-1
    |                                                                         |
Source VPC -> Source TGW == TGW peering ==> Central TGW                       |
                                              |                               |
                                      Pre-inspection table                    |
                                              |                               |
                                      Inspection VPC                          |
                                              |                               |
                                      Network Firewall                        |
                                              |                               |
                                      Post-inspection table                   |
                                              |                               |
                     Central TGW == TGW peering ==> Destination TGW -> Destination VPC
```

Each edge VPC has:

- One private workload subnet containing an EC2 test instance with no public IP
- One public subnet containing a NAT Gateway and Elastic IP
- One dedicated TGW attachment subnet
- A specific route for the remote workload CIDR through the regional TGW
- A default route from the private workload subnet through the local NAT Gateway

The NAT Gateways provide outbound access to Systems Manager and package repositories. Traffic between `10.1.0.0/16` and `10.2.0.0/16` follows the more-specific TGW routes and does not pass through NAT.

## Default configuration

| Role | Region | VPC CIDR | Test instance |
|---|---|---|---|
| Source | `eu-west-1` | `10.1.0.0/16` | `10.1.10.10` |
| Inspection | `us-east-1` | `10.100.0.0/16` | None |
| Destination | `ap-southeast-1` | `10.2.0.0/16` | `10.2.10.10` |

The stack creates:

- Three Transit Gateways
- Exactly two inter-Region TGW peering attachments
- One centralized inspection VPC across two Availability Zones
- One AWS Network Firewall with flow and alert logs
- Separate central pre-inspection and post-inspection TGW route tables
- Two private Amazon Linux 2023 `t3.micro` instances
- One NAT Gateway in each edge VPC
- An IAM role and instance profile for Systems Manager access

The firewall policy allows bidirectional ICMP and TCP port `8080` between the two workload VPC CIDRs. Other traffic through the central firewall is dropped by default.

## Prerequisites

Before deploying the lab, install and configure:

- Terraform `1.14.0` or later
- AWS CLI v2
- The Session Manager plugin for interactive shell access
- AWS credentials for one account with permission to manage VPC, EC2, TGW, Network Firewall, IAM, and CloudWatch Logs resources in all three Regions
- Permission to read EC2 AMIs and Availability Zones

The configuration uses AWS provider version `6.36.0`.

## Inputs

All inputs are optional because the project includes defaults.

| Variable | Default | Description |
|---|---|---|
| `project_name` | `tgw-nfw-transit-test` | Prefix for resource names and tags |
| `aws_profile` | `null` | Shared AWS profile; `null` uses the normal credential chain |
| `source_region` | `eu-west-1` | Source VPC and TGW Region |
| `inspection_region` | `us-east-1` | Central TGW, inspection VPC, and firewall Region |
| `destination_region` | `ap-southeast-1` | Destination VPC and TGW Region |
| `source_vpc_cidr` | `10.1.0.0/16` | Source VPC CIDR |
| `inspection_vpc_cidr` | `10.100.0.0/16` | Inspection VPC CIDR |
| `destination_vpc_cidr` | `10.2.0.0/16` | Destination VPC CIDR |
| `instance_type` | `t3.micro` | Test instance type |
| `log_retention_days` | `7` | Firewall log retention period |
| `tags` | `{}` | Additional tags applied to resources |

To use a named AWS profile, create a local `terraform.tfvars` file:

```hcl
aws_profile = "my-profile"
```

Do not commit credentials or sensitive values. Terraform state can contain sensitive infrastructure metadata and should be stored securely.

## Deploy the lab

From the repository root:

```bash
cd test
terraform init
terraform fmt -check -recursive
terraform validate
terraform plan -out=tfplan
```

Review the plan before applying it. Confirm that it contains three TGWs, two TGW peerings, one Network Firewall, two NAT Gateways, and two EC2 instances without public IP addresses.

Apply the reviewed plan:

```bash
terraform apply tfplan
```

Network Firewall and TGW peering attachments can take several minutes to become ready. Allow additional time for both instances to register with Systems Manager and start the HTTP test service.

## Review the outputs

```bash
terraform output source_instance
terraform output destination_instance
terraform output transit_gateways
terraform output peering_attachments
terraform output network_firewall
```

The instance outputs contain IDs, Regions, and private IP addresses only.

## Test connectivity

### Interactive test from source to destination

Print the source Session Manager command:

```bash
terraform output -raw source_ssm_session_command
```

Copy and run the printed command. From the source instance, test the destination's private IP:

```bash
ping -c 4 10.2.10.10
curl --connect-timeout 10 http://10.2.10.10:8080
```

A successful HTTP response looks similar to:

```text
Connectivity test server is running.
Instance: i-0123456789abcdef0
Private IP: 10.2.10.10
```

### Interactive test from destination to source

Print, copy, and run the destination Session Manager command:

```bash
terraform output -raw destination_ssm_session_command
```

From the destination instance, run:

```bash
ping -c 4 10.1.10.10
curl --connect-timeout 10 http://10.1.10.10:8080
```

Testing both directions verifies the return routes and stateful firewall path.

### Test with Systems Manager Run Command

Terraform also generates complete one-shot test commands:

```bash
terraform output -raw test_from_source_command
terraform output -raw test_from_destination_command
```

Copy and run either printed command. View recent results with:

```bash
aws ssm list-command-invocations \
  --region eu-west-1 \
  --details \
  --max-results 5
```

Use `ap-southeast-1` when checking the destination-to-source command.

## Check Network Firewall logs

The default flow log group is:

```text
/aws/network-firewall/tgw-nfw-transit-test/flow
```

Repeat a ping or HTTP test while following the logs:

```bash
aws logs tail /aws/network-firewall/tgw-nfw-transit-test/flow \
  --region us-east-1 \
  --since 10m \
  --follow
```

The records should include the original private addresses `10.1.10.10` and `10.2.10.10`. This confirms that the traffic passed through the centralized firewall without NAT between the instances.

If `project_name` was changed, use `terraform output network_firewall` to find the configured log group name.

## Troubleshooting

### Instances do not appear in Systems Manager

- Confirm that both NAT Gateways are available.
- Check that each private workload route table has `0.0.0.0/0` pointing to its local NAT Gateway.
- Check the instance profile and `AmazonSSMManagedInstanceCore` attachment.
- Confirm that the instance security groups allow outbound HTTPS traffic.
- Review the instance system log and SSM Agent status.

### Terraform cannot read AMIs or Availability Zones

The planning identity needs `ec2:DescribeImages` and `ec2:DescribeAvailabilityZones` in the source and destination Regions.

### Private connectivity fails

- Confirm that the source workload route for `10.2.0.0/16` points to the source TGW.
- Confirm that the destination workload route for `10.1.0.0/16` points to the destination TGW.
- Check TGW route-table associations and static peering routes in all three Regions.
- Check the inspection VPC routes to and from the zonal firewall endpoints.
- Confirm that Network Firewall and both instance security groups allow ICMP and TCP port `8080`.
- Check both directions; a missing return route breaks stateful sessions.

## Clean up

Review the destroy plan:

```bash
terraform plan -destroy
```

Remove the lab when testing is complete:

```bash
terraform destroy
```

Confirm that the Network Firewall, three TGWs, two TGW peerings, two NAT Gateways and Elastic IPs, both EC2 instances, and CloudWatch log groups have been removed. No infrastructure is removed unless you approve the Terraform destroy operation.
