#!/usr/bin/env bash
# b3-1 태그가 붙은 리소스가 남아 있는지 조회한다. (읽기 전용)
export AWS_REGION=ap-northeast-2 AWS_PAGER=""
tag='Name=tag:Project,Values=b3-1'

check() {
  local name=$1 result
  shift
  result=$(aws ec2 "$@" --output text 2>/dev/null) || result="조회 실패"
  echo "$name: ${result:-없음}"
}

echo "b3-1 리소스 정리 확인 ($(date '+%Y-%m-%d %H:%M:%S %Z'), $AWS_REGION)"
check "EC2             " describe-instances --filters "$tag" --query 'Reservations[].Instances[].[InstanceId,State.Name]'
check "EBS 볼륨        " describe-volumes --filters "$tag" --query 'Volumes[].VolumeId'
check "Elastic IP(전체)" describe-addresses --query 'Addresses[].PublicIp'
check "Internet Gateway" describe-internet-gateways --filters "$tag" --query 'InternetGateways[].InternetGatewayId'
check "VPC             " describe-vpcs --filters "$tag" --query 'Vpcs[].VpcId'
check "Subnet          " describe-subnets --filters "$tag" --query 'Subnets[].SubnetId'
check "Route Table     " describe-route-tables --filters "$tag" --query 'RouteTables[].RouteTableId'
check "Security Group  " describe-security-groups --filters "$tag" --query 'SecurityGroups[].GroupId'
check "Key Pair        " describe-key-pairs --filters "$tag" --query 'KeyPairs[].KeyName'
check "NAT Gateway(전체)" describe-nat-gateways --query 'NatGateways[].[NatGatewayId,State]'
