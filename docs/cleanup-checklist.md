# 리소스 정리 체크리스트

- 정리 일시: 2026-12-31 14:31~14:32 (KST)
- 리전: `ap-northeast-2` (서울)
- 대상 기준: `Project=b3-1` 태그. 삭제 전에 기록해 둔 리소스 ID와 태그 조회 결과가 일치하는지 확인했다.

## 필수 5종

| 완료 | 리소스 | ID | 결과 | 완료 시각 |
|:---:|---|---|---|---|
| [x] | EC2 | `i-0ec5ad83634f8aff4` | `terminated` 확인 | 14:32:26 |
| [x] | EBS 볼륨 | `vol-0c85918376bdd10fd` | EC2와 함께 삭제됨, 조회 시 없음 | EC2 종료 시 |
| [x] | Elastic IP | - | 할당하지 않음, 리전 전체 조회 시 없음 | - |
| [x] | Internet Gateway | `igw-0646bdbc6ab235004` | VPC에서 분리 후 삭제 | 14:32:30 |
| [x] | VPC | `vpc-00f349cf426adb8f9` | 삭제 | 14:32:32 |

## 함께 정리한 리소스

| 완료 | 리소스 | ID | 완료 시각 |
|:---:|---|---|---|
| [x] | Security Group | `sg-0bdd4edd7d4382284` | 14:32:27 |
| [x] | Key Pair | `b3-1-key` (로컬 개인 키 포함) | 14:32:28 |
| [x] | Subnet | `subnet-05bdb1192f7316ebe` | 14:32:31 |
| [x] | Route Table | `rtb-04a22f4e59d8670f4` | 14:32:31 |

NAT Gateway, ELB/ALB, RDS는 생성하지 않았다.

## 정리 순서와 이유

EC2 → Security Group·Key Pair → Internet Gateway → Subnet → Route Table → VPC

다른 리소스가 사용 중이면 삭제가 거부되므로, 의존하는 쪽부터 지우고 VPC를 마지막에 삭제했다. 과금되는 EC2와 EBS를 가장 먼저 정리하는 효과도 있다.

## 잔여 리소스 확인

```bash
./scripts/check-cleanup.sh
```

EC2가 `terminated`이고 나머지가 모두 `없음`이면 정리된 것이다. 종료된 EC2는 일정 시간이 지나면 목록에서 사라져 `없음`으로 표시된다.

![정리 확인 결과](screenshots/10-cleanup-verified.png)
