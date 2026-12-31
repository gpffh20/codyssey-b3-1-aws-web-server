# AWS 웹 서버 배포

AWS 서울 리전에 VPC 네트워크를 직접 구성하고, EC2의 Nginx로 정적 웹사이트를 외부에 공개한 프로젝트입니다. 배포한 사이트는 [반응형 포트폴리오](https://github.com/gpffh20/codyssey-b1-1-about-me-page)입니다.

## 외부 접속 검증

- **선택한 방식:** A (브라우저 접속)
- **접속 URL:** `http://13.125.107.22` (2026-12-31 리소스 정리 후 접속 종료)
- **상태 점검:** `GET /health` → `200`, `OK`

![브라우저 외부 접속 결과](docs/screenshots/07-external-browser.png)

## 아키텍처

![아키텍처 다이어그램](docs/architecture.png)

외부 요청은 Internet Gateway로 VPC에 들어와 Public Subnet의 EC2에 도달합니다. 이때 보안 그룹이 80번 포트를 허용해야 Nginx가 요청을 받습니다. 응답은 Route Table의 `0.0.0.0/0 → Internet Gateway` 경로로 나갑니다.

| 구성 요소 | 설정 |
|---|---|
| VPC / Public Subnet | `10.0.0.0/16` / `10.0.1.0/24` |
| Route Table | `0.0.0.0/0 → Internet Gateway`, 서브넷에 명시적으로 연결 |
| EC2 | `t3.micro`, Ubuntu 24.04 LTS, EBS gp3 8GiB |
| 웹 서버 | Nginx 1.24 |
| 퍼블릭 IP | 생성 시 자동 할당 (Elastic IP 미사용) |

## 설계 기준

### 보안 그룹

| 포트 | 소스 | 이유 |
|---|---|---|
| 80 | `0.0.0.0/0` | 누구나 접속하는 웹 서비스 |
| 22 | 내 IP `/32` | 관리자만 쓰는 접속 경로 |

이외의 인바운드는 열지 않았습니다. 보안 그룹은 연결 상태를 기억하므로 응답용 규칙은 필요 없습니다.

### IAM 최소 권한

보안 그룹이 서버로 오는 **네트워크 트래픽**을 통제한다면, IAM은 누가 어떤 **AWS API**를 호출할 수 있는지 통제합니다.

실습용 사용자 `b3-1-lab-user`에는 [전용 정책](docs/iam-policy.json) 하나만 연결했습니다.

- 서울 리전의 EC2/VPC 작업만 허용하고, `AdministratorAccess`와 S3·RDS 권한은 부여하지 않음
- 변경과 삭제는 `Project=b3-1` 태그가 있는 리소스만 허용
- 기존 리소스에 이 태그를 붙여 제한을 우회하지 못하도록, 태그는 생성할 때만 허용
- 인스턴스는 `t2.micro`, `t3.micro`만 허용

정책은 IAM 시뮬레이터에서 72개 경우(허용 34, 거부 38)로 검증했습니다. 실제 리소스 생성은 이 사용자가 아니라 계정의 기존 관리자 그룹 IAM 사용자로 했으며, 루트 계정은 사용하지 않았습니다.

### 리소스 추적

모든 리소스에 `Project=b3-1` 태그와 `b3-1-` 이름을 붙였습니다. 정리할 때 태그로 조회해 빠진 리소스가 없는지 확인할 수 있습니다.

## 프로젝트 구조

```text
.
├── nginx/b3-1.conf        # Nginx 사이트 설정
├── docs/
│   ├── architecture.png   # 아키텍처 다이어그램
│   ├── cleanup-checklist.md  # 리소스 정리 기록
│   ├── iam-policy.json    # IAM 최소 권한 정책
│   └── screenshots/       # 검증 화면
├── scripts/check-cleanup.sh  # 잔여 리소스 조회
└── README.md
```

## 실행 방법

AWS CLI에 EC2/VPC 권한이 있는 프로필이 설정되어 있어야 합니다. 모든 명령은 같은 터미널에서 순서대로 실행합니다.

### 1. 네트워크

```bash
export AWS_REGION=ap-northeast-2 AWS_PAGER=""
tags() { echo "ResourceType=$1,Tags=[{Key=Name,Value=$2},{Key=Project,Value=b3-1}]"; }

VPC_ID=$(aws ec2 create-vpc --cidr-block 10.0.0.0/16 \
  --tag-specifications "$(tags vpc b3-1-vpc)" --query Vpc.VpcId --output text)
SUBNET_ID=$(aws ec2 create-subnet --vpc-id "$VPC_ID" --cidr-block 10.0.1.0/24 \
  --availability-zone ap-northeast-2a \
  --tag-specifications "$(tags subnet b3-1-public-subnet)" --query Subnet.SubnetId --output text)
IGW_ID=$(aws ec2 create-internet-gateway \
  --tag-specifications "$(tags internet-gateway b3-1-igw)" \
  --query InternetGateway.InternetGatewayId --output text)
aws ec2 attach-internet-gateway --internet-gateway-id "$IGW_ID" --vpc-id "$VPC_ID"
RTB_ID=$(aws ec2 create-route-table --vpc-id "$VPC_ID" \
  --tag-specifications "$(tags route-table b3-1-public-rt)" --query RouteTable.RouteTableId --output text)
aws ec2 create-route --route-table-id "$RTB_ID" --destination-cidr-block 0.0.0.0/0 --gateway-id "$IGW_ID"
aws ec2 associate-route-table --route-table-id "$RTB_ID" --subnet-id "$SUBNET_ID"
```

### 2. 보안 그룹

```bash
SG_ID=$(aws ec2 create-security-group --group-name b3-1-web-sg --description "b3-1 web server" \
  --vpc-id "$VPC_ID" --tag-specifications "$(tags security-group b3-1-web-sg)" --query GroupId --output text)
MY_IP=$(curl -4 -s https://checkip.amazonaws.com)
aws ec2 authorize-security-group-ingress --group-id "$SG_ID" --protocol tcp --port 80 --cidr 0.0.0.0/0
aws ec2 authorize-security-group-ingress --group-id "$SG_ID" --protocol tcp --port 22 --cidr "$MY_IP/32"
```

### 3. EC2

```bash
KEY=~/.ssh/b3-1-key.pem
aws ec2 create-key-pair --key-name b3-1-key --key-type ed25519 \
  --tag-specifications "$(tags key-pair b3-1-key)" --query KeyMaterial --output text > "$KEY"
chmod 400 "$KEY"
AMI_ID=$(aws ec2 describe-images --owners 099720109477 \
  --filters 'Name=name,Values=ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*' \
  --query 'sort_by(Images,&CreationDate)[-1].ImageId' --output text)
INSTANCE_ID=$(aws ec2 run-instances --image-id "$AMI_ID" --instance-type t3.micro \
  --key-name b3-1-key --subnet-id "$SUBNET_ID" --security-group-ids "$SG_ID" --associate-public-ip-address \
  --block-device-mappings '[{"DeviceName":"/dev/sda1","Ebs":{"VolumeSize":8,"VolumeType":"gp3","DeleteOnTermination":true}}]' \
  --tag-specifications "$(tags instance b3-1-web)" "$(tags volume b3-1-web-root)" \
  --query 'Instances[0].InstanceId' --output text)
aws ec2 wait instance-status-ok --instance-ids "$INSTANCE_ID"
PUBLIC_IP=$(aws ec2 describe-instances --instance-ids "$INSTANCE_ID" \
  --query 'Reservations[0].Instances[0].PublicIpAddress' --output text)
```

### 4. 웹사이트 배포

```bash
git clone https://github.com/gpffh20/codyssey-b1-1-about-me-page.git site
scp -i "$KEY" -r site/index.html site/css site/js site/images nginx/b3-1.conf ubuntu@"$PUBLIC_IP":
ssh -i "$KEY" ubuntu@"$PUBLIC_IP" 'bash -s' <<'EOF'
set -e
sudo apt-get update && sudo apt-get install -y nginx
sudo mkdir -p /var/www/b3-1
sudo cp -r index.html css js images /var/www/b3-1/
sudo chmod -R a+rX /var/www/b3-1
sudo cp b3-1.conf /etc/nginx/sites-available/b3-1
sudo ln -sf /etc/nginx/sites-available/b3-1 /etc/nginx/sites-enabled/b3-1
sudo rm -f /etc/nginx/sites-enabled/default
sudo nginx -t
sudo systemctl enable nginx
sudo systemctl restart nginx
EOF
```

## 검증 결과

| 확인 항목 | 명령 또는 화면 | 결과 |
|---|---|---|
| 외부 접속 | 브라우저 `http://<퍼블릭IP>` | 페이지 정상 표시 |
| 상태 점검 | `curl -i http://<퍼블릭IP>/health` | `200`, `OK` |
| 서버 내부 | `curl -I http://localhost` | `200` |
| 아웃바운드 | EC2에서 `curl https://example.com` | `200` |

<details>
<summary>검증 화면 보기</summary>

**VPC 리소스 맵**
![VPC 리소스 맵](docs/screenshots/03-vpc-resource-map.png)

**Route Table**
![Route Table](docs/screenshots/04-route-table.png)

**보안 그룹**
![보안 그룹](docs/screenshots/05-security-group.png)

**EC2**
![EC2 실행 상태](docs/screenshots/06-ec2-running.png)

**SSH 접속과 아웃바운드 통신**
![SSH 접속과 아웃바운드 통신](docs/screenshots/08-ssh-outbound.png)

**Nginx와 localhost 응답**
![Nginx와 localhost 응답](docs/screenshots/09-nginx-localhost.png)

**IAM 사용자와 정책**
![IAM 사용자](docs/screenshots/01-iam-user-policy.png)
![IAM 정책](docs/screenshots/02-iam-policy-json.png)

</details>

## 리소스 정리

의존하는 리소스가 남아 있으면 삭제가 실패하므로 EC2를 먼저, VPC를 마지막에 삭제합니다. 루트 EBS 볼륨은 EC2와 함께 삭제됩니다.

```bash
aws ec2 terminate-instances --instance-ids "$INSTANCE_ID"
aws ec2 wait instance-terminated --instance-ids "$INSTANCE_ID"
aws ec2 delete-security-group --group-id "$SG_ID"
aws ec2 delete-key-pair --key-name b3-1-key
aws ec2 detach-internet-gateway --internet-gateway-id "$IGW_ID" --vpc-id "$VPC_ID"
aws ec2 delete-internet-gateway --internet-gateway-id "$IGW_ID"
aws ec2 delete-subnet --subnet-id "$SUBNET_ID"
aws ec2 delete-route-table --route-table-id "$RTB_ID"
aws ec2 delete-vpc --vpc-id "$VPC_ID"
```

정리 결과는 [리소스 정리 체크리스트](docs/cleanup-checklist.md)에 기록했습니다. 남은 리소스는 `./scripts/check-cleanup.sh`로 조회합니다.
