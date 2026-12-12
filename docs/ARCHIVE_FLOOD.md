# 보관: v1 홍수 시나리오

> **구현 대상이 아니다.** v2에서 산불 + 추가 재난 1종(미정)으로 바꾸며 보관했다. 다시 쓰려면 v2 데이터 모델(위험 구역, 피난처, 경로 없음)에 맞춰 고쳐야 한다.

| 단계 | Stage id | 라벨 | push | 발신 | 긴급단계 |
|---|---|---|---|---|---|
| 1 | `F1` | 안동 호우경보 (전체 참고) | true | 기상청 | 안전안내 |
| 2 | `F2` | 토계리 대피 (행사장 비대상) | true | 안동시 | 긴급재난 |
| 3 | `F3` | 동부리 대피명령 + 월천길 통제 | true | 안동시 | 긴급재난 |
| 4 | `F4` | 동부리 대피장소 변경 (본관 수직 대피) | true | 안동시 | 긴급재난 |

`F1` 원문:
> [시연] 경북 안동에 호우경보가 발효되었습니다. 하천·계곡 접근을 삼가고 저지대 주민은 대피를 준비하시기 바랍니다. [기상청]

| 지시 | targets | action | mode | destination | vague |
|---|---|---|---|---|---|
| `F1-1` | 안동시/전체 | INFO | 안내 | null | false |

`F2` 원문:
> [시연] 안동호 수위 상승으로 도산면 토계리 저지대 침수가 우려됩니다. 토계리 주민과 관광객은 도산면 행정복지센터로 대피하시기 바랍니다. [안동시]

| 지시 | targets | targetGroups | action | mode | destination | routes |
|---|---|---|---|---|---|---|
| `F2-1` | 안동시/도산면/토계리 | 주민, 관광객 | EVACUATE | 권고 | S1 | `R2`(seowon→S1) |

`F3` 원문:
> [시연] (대피명령 발령) 도산면 동부리 일대 도로 침수가 시작되었습니다. 동부리 주민과 방문객은 한국문화테마파크로 대피하시기 바랍니다. 월천길 일부 구간은 통행이 전면 통제됩니다. [안동시]

| 지시 | targets | targetGroups | action | mode | destination | routes | roadControl |
|---|---|---|---|---|---|---|---|
| `F3-1` | 안동시/도산면/동부리 | 주민, 방문객 | EVACUATE | 명령 | S3 | `R4`(venue→S3) | null |
| `F3-2` | 안동시/도산면/동부리 | 운전자 | AVOID_ROAD | 명령 | null | - | `RC1`(월천길 일부, 전면) |

`F4` 원문:
> [시연] (대피장소 변경) 한국문화테마파크 진입로가 침수되어 동부리 대피장소를 안동국제컨벤션센터 본관 2층 이상으로 변경합니다. 이동 중인 분은 본관으로 이동하시기 바랍니다. [안동시]

| 지시 | targets | targetGroups | action | mode | destination | routes |
|---|---|---|---|---|---|---|
| `F4-1` | 안동시/도산면/동부리 | 주민, 방문객 | EVACUATE | 명령 | S4 | [] (수직 대피, note 표시) |

`F4.isCorrection = true`, `F4.supersedes = ["F3-1"]`

## 예상 배지 표 (v1)

| 단계 후 | venue (동부리) | seowon (토계리) |
|---|---|---|
| F1 | F1 `INFO` | F1 `INFO` |
| F2 | F1 `INFO`, F2 `NOT_MINE` | F2 `NOW`(S1, R2), F1 `INFO` |
| F3 | F3 `NOW`(S3, R4, RC1), F1 `INFO`, F2 `NOT_MINE` | F2 `NOW`, F1 `INFO`, F3 `NOT_MINE` |
| F4 | F4 `NOW`(S4, note), F3 `NOW`(F3-2 통제, PARTIAL), F1 `INFO`, F2 `NOT_MINE` | F2 `NOW`, F1 `INFO`, F4 `NOT_MINE`, F3 `NOT_MINE`(PARTIAL) |
