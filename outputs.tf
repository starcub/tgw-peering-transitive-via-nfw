output "aws_account_id" {
  description = "AWS account used for the test deployment."
  value       = data.aws_caller_identity.current.account_id
}

output "source_instance" {
  description = "Source test instance details."
  value = {
    region     = var.source_region
    id         = aws_instance.source.id
    private_ip = aws_instance.source.private_ip
  }
}

output "destination_instance" {
  description = "Destination test instance details."
  value = {
    region     = var.destination_region
    id         = aws_instance.destination.id
    private_ip = aws_instance.destination.private_ip
  }
}

output "transit_gateways" {
  description = "Regional Transit Gateway IDs."
  value = {
    source      = aws_ec2_transit_gateway.source.id
    inspection  = aws_ec2_transit_gateway.central.id
    destination = aws_ec2_transit_gateway.destination.id
  }
}

output "peering_attachments" {
  description = "The only two TGW peerings in the topology."
  value = {
    central_to_source      = aws_ec2_transit_gateway_peering_attachment.central_source.id
    central_to_destination = aws_ec2_transit_gateway_peering_attachment.central_destination.id
  }
}

output "network_firewall" {
  description = "Central Network Firewall details."
  value = {
    region          = var.inspection_region
    arn             = aws_networkfirewall_firewall.central.arn
    flow_log_group  = aws_cloudwatch_log_group.nfw_flow.name
    alert_log_group = aws_cloudwatch_log_group.nfw_alert.name
  }
}

output "source_ssm_session_command" {
  description = "Start an interactive SSM session on the source instance."
  value       = "aws ssm start-session --region ${var.source_region} --target ${aws_instance.source.id}"
}

output "destination_ssm_session_command" {
  description = "Start an interactive SSM session on the destination instance."
  value       = "aws ssm start-session --region ${var.destination_region} --target ${aws_instance.destination.id}"
}

output "test_from_source_command" {
  description = "Run private-IP ping and HTTP tests from source to destination with SSM Run Command."
  value       = "aws ssm send-command --region ${var.source_region} --instance-ids ${aws_instance.source.id} --document-name AWS-RunShellScript --parameters '{\"commands\":[\"ping -c 4 ${aws_instance.destination.private_ip}\",\"curl -v --connect-timeout 10 http://${aws_instance.destination.private_ip}:8080\"]}'"
}

output "test_from_destination_command" {
  description = "Run private-IP ping and HTTP tests from destination to source with SSM Run Command."
  value       = "aws ssm send-command --region ${var.destination_region} --instance-ids ${aws_instance.destination.id} --document-name AWS-RunShellScript --parameters '{\"commands\":[\"ping -c 4 ${aws_instance.source.private_ip}\",\"curl -v --connect-timeout 10 http://${aws_instance.source.private_ip}:8080\"]}'"
}

output "destroy_warning" {
  description = "Reminder that the test creates billable resources."
  value       = "Run 'terraform destroy' when testing is complete. Network Firewall, TGWs, inter-Region data transfer, NAT Gateways, NAT data processing, Elastic IPs, EC2, EBS, and CloudWatch logs can incur charges."
}
